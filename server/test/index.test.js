import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { beforeEach, test } from 'node:test';

import worker, { Plan, Usage, Vault } from '../src/index.js';
import { storage } from './storage.js';

const algorithm = { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' };
const pair = await crypto.subtle.generateKey(
  { ...algorithm, modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]) },
  true,
  ['sign', 'verify'],
);
const jwk = {
  ...(await crypto.subtle.exportKey('jwk', pair.publicKey)),
  kid: 'k1',
};
const encode = (value) => Buffer.from(value).toString('base64url');

async function token(changes = {}, head = { alg: 'RS256', kid: 'k1' }) {
  const now = Math.floor(Date.now() / 1000);
  const claims = {
    aud: 'auvia-b8fbe',
    iss: 'https://securetoken.google.com/auvia-b8fbe',
    sub: 'user',
    iat: now,
    exp: now + 3600,
    email: 'Sam@mail.com',
    email_verified: true,
    ...changes,
  };
  const data = `${encode(JSON.stringify(head))}.${encode(JSON.stringify(claims))}`;
  const signature = await crypto.subtle.sign(
    algorithm,
    pair.privateKey,
    new TextEncoder().encode(data),
  );
  return `${data}.${encode(new Uint8Array(signature))}`;
}

let env, sent, answer, asked, busy, play, playCalls;

const playKey = JSON.stringify({
  client_email: 'play@auvia',
  private_key: `-----BEGIN PRIVATE KEY-----\n${Buffer.from(
    await crypto.subtle.exportKey('pkcs8', pair.privateKey),
  ).toString('base64')}\n-----END PRIVATE KEY-----\n`,
});

const rate = (name) => ({
  limit: async ({ key }) => {
    asked.push(`${name} ${key}`);
    return { success: busy !== name };
  },
});

const backupKey = {
  id: 'abcdefghijkl',
  salt: 'c2FsdHNhbHRzYWx0c2FsdA==',
  rounds: 600000,
  locked: 'bG9ja2VkbG9ja2VkbG9ja2Vk',
};

beforeEach(() => {
  const objects = new Map();
  sent = [];
  asked = [];
  playCalls = [];
  play = () => new Response('', { status: 404 });
  busy = null;
  answer = () => new Response('data: [DONE]\n\n');
  globalThis.fetch = async (url, options) => {
    if (String(url).includes('securetoken')) return Response.json({ keys: [jwk] });
    if (String(url).includes('oauth2')) {
      return Response.json({ access_token: 'play', expires_in: 3600 });
    }
    if (String(url).includes('androidpublisher')) {
      playCalls.push(`${options.method} ${String(url).split('/purchases/')[1]}`);
      return play(String(url), options);
    }
    sent.push({ ...JSON.parse(options.body), key: options.headers.Authorization });
    return answer(sent.length, options);
  };
  env = {
    FIREBASE_PROJECT: 'auvia-b8fbe',
    DAILY_LIMIT: '2',
    RETRY_DELAY: '0',
    DAHL_KEY: 'secret',
    PLAY_KEY: playKey,
    PLAN: {
      idFromName: (name) => name,
      get(id) {
        if (!objects.has(id)) {
          const values = new Map();
          objects.set(
            id,
            new Plan({
              storage: {
                get: async (key) => values.get(key),
                put: async (key, value) => values.set(key, value),
                delete: async (key) => values.delete(key),
              },
            }),
          );
        }
        return {
          fetch: (url, options) => objects.get(id).fetch(new Request(url, options)),
        };
      },
    },
    ADDRESS_RATE: rate('address'),
    CHAT_RATE: rate('chat'),
    VAULT_RATE: rate('vault'),
    CLAIM_RATE: rate('claim'),
    VAULT: {
      idFromName: (name) => name,
      get(id) {
        const name = `vault ${id}`;
        if (!objects.has(name)) {
          objects.set(
            name,
            new Vault({ storage: storage() }, { VAULT_LIMIT: '1000' }),
          );
        }
        return objects.get(name);
      },
    },
    USAGE: {
      idFromName: (name) => name,
      get(id) {
        if (!objects.has(id)) {
          const values = new Map();
          objects.set(
            id,
            new Usage({
              storage: {
                get: async (key) => values.get(key),
                put: async (key, value) => values.set(key, value),
              },
            }),
          );
        }
        return {
          fetch: (url, options) => objects.get(id).fetch(new Request(url, options)),
        };
      },
    },
  };
});

const system = { role: 'system', content: 'Be kind' };
const user = { role: 'user', content: 'Hello' };
const reply = { role: 'assistant', content: 'Hi' };
const hello = { messages: [system, user] };

async function chat(authorization, body = hello) {
  return worker.fetch(
    new Request('https://auvia/chat', {
      method: 'POST',
      headers: authorization ? { Authorization: `Bearer ${authorization}` } : {},
      body: JSON.stringify(body),
    }),
    env,
  );
}

test('answers a signed-in user and hides the key', async () => {
  const response = await chat(await token());
  assert.equal(response.status, 200);
  assert.equal(await response.text(), 'data: [DONE]\n\n');
  assert.equal(sent[0].key, 'Bearer secret');
  assert.deepEqual(sent[0].messages, hello.messages);
});

test('accepts a question asked again after a failed answer', async () => {
  const messages = [system, user, user, reply, user];
  assert.equal((await chat(await token(), { messages })).status, 200);
  assert.deepEqual(sent[0].messages, messages);
});

test('refuses everyone else', async () => {
  const now = Math.floor(Date.now() / 1000);
  const good = await token();
  const [head, , signature] = good.split('.');
  const forged = encode(
    JSON.stringify({
      aud: 'auvia-b8fbe',
      iss: 'https://securetoken.google.com/auvia-b8fbe',
      sub: 'other',
      iat: now,
      exp: now + 3600,
      email_verified: true,
    }),
  );
  for (const bad of [
    null,
    'nonsense',
    'a.b.c',
    `${encode('null')}.${encode('null')}.AAAA`,
    `${good.slice(0, good.lastIndexOf('.'))}.A`,
    `${head}.${forged}.${signature}`,
    await token({ exp: now - 1 }),
    await token({ aud: 'other' }),
    await token({ iss: 'https://securetoken.google.com/other' }),
    await token({ sub: '' }),
    await token({}, { alg: 'none', kid: 'k1' }),
    await token({}, { alg: 'RS256', kid: 'unknown' }),
  ]) {
    assert.equal((await chat(bad)).status, 401);
  }
  assert.equal((await chat(await token({ email_verified: false }))).status, 403);
  assert.equal(sent.length, 0);
});

test('limits each user per day', async () => {
  assert.equal((await chat(await token())).status, 200);
  assert.equal((await chat(await token())).status, 200);
  assert.equal((await chat(await token())).status, 429);
  assert.equal((await chat(await token({ sub: 'other' }))).status, 200);
});

test('tries the next model, and failed answers are not counted', async () => {
  answer = (number) =>
    number === 1 ? new Response('', { status: 502 }) : new Response('ok');
  assert.equal(await (await chat(await token())).text(), 'ok');
  assert.notEqual(sent[0].model, sent[1].model);

  sent = [];
  answer = (number) =>
    number < 4 ? new Response('', { status: 429 }) : new Response('ok');
  assert.equal((await chat(await token({ sub: 'other' }))).status, 200);
  assert.equal(new Set(sent.slice(0, 4).map(({ model }) => model)).size, 3);

  answer = () => new Response('', { status: 402 });
  for (let i = 0; i < 3; i++) {
    assert.equal((await chat(await token())).status, 503);
  }
  answer = () => new Response('ok');
  assert.equal((await chat(await token())).status, 200);
});

test('a slow model does not hold up the others', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const stopped = [];
  answer = (number, { signal }) =>
    number === 1
      ? new Promise((_, refuse) =>
          signal.addEventListener('abort', () => {
            stopped.push(number);
            refuse(new Error('stopped'));
          }),
        )
      : new Response('ok');
  const reply = chat(await token());
  while (!sent.length) await new Promise(setImmediate);
  t.mock.timers.tick(4000);
  assert.equal(await (await reply).text(), 'ok');
  assert.deepEqual(stopped, [1]);
});

test('gives up before the phone does', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  answer = (_, { signal }) =>
    new Promise((_, refuse) =>
      signal.addEventListener('abort', () => refuse(new Error('stopped'))),
    );
  const reply = chat(await token());
  while (!sent.length) await new Promise(setImmediate);
  t.mock.timers.tick(50000);
  assert.equal((await reply).status, 503);
});

test('refuses requests that are too large or malformed', async () => {
  for (const body of [
    {},
    { messages: [] },
    { messages: [null] },
    { messages: [user] },
    { messages: [system, { role: 'tool', content: 'x' }] },
    { messages: [system, system, user] },
    { messages: [system, user, reply] },
    { messages: [system, { role: 'user', content: ['x'] }] },
    { messages: [system, { role: 'user', content: 'x'.repeat(80001) }] },
    { messages: [system, { role: 'user', content: '€'.repeat(150000) }] },
    { messages: [system, ...Array(6).fill([user, reply]).flat(), user] },
  ]) {
    assert.equal((await chat(await token(), body)).status, 400);
  }
  assert.equal(sent.length, 0);
});

test('gives every signed-in user a separate vault', async () => {
  const vault = async (user, method = 'GET', path = '', body) =>
    worker.fetch(
      new Request(`https://auvia/vault${path}`, {
        method,
        headers: user ? { Authorization: `Bearer ${user}` } : {},
        body,
      }),
      env,
    );
  assert.equal((await vault(null)).status, 401);
  const key = JSON.stringify(backupKey);
  assert.equal((await vault(await token(), 'PUT', '/key', key)).status, 200);
  assert.equal((await (await vault(await token())).json()).key.id, backupKey.id);
  const other = await vault(await token({ sub: 'other' }));
  assert.equal((await other.json()).key, null);
});

test('limits addresses before the login check and users after it', async () => {
  busy = 'address';
  assert.equal((await chat('nonsense')).status, 429);
  busy = 'chat';
  assert.equal((await chat('nonsense')).status, 401);
  assert.equal((await chat(await token())).status, 429);
  assert.equal(asked.at(-1), 'chat user');
  assert.equal(sent.length, 0);
});

test('refuses plain HTTP and protects every response', async () => {
  const plain = await worker.fetch(new Request('http://auvia/vault'), env);
  assert.equal(plain.status, 403);
  env.VAULT_RATE = null;
  const broken = await worker.fetch(
    new Request('https://auvia/vault', {
      headers: { Authorization: `Bearer ${await token()}` },
    }),
    env,
  );
  assert.equal(broken.status, 500);
  assert.deepEqual(await broken.json(), { error: 'server' });
  for (const response of [plain, broken, await chat(null), await chat(await token())]) {
    assert.equal(response.headers.get('X-Content-Type-Options'), 'nosniff');
    assert.equal(response.headers.get('Cache-Control'), 'no-store');
    assert.match(response.headers.get('Strict-Transport-Security'), /max-age/);
    assert.equal(response.headers.get('Access-Control-Allow-Origin'), null);
  }
});

const DAY = 24 * 60 * 60 * 1000;
const purchaseToken = 'a'.repeat(40);

async function plan(user = {}, method = 'GET', body) {
  const response = await worker.fetch(
    new Request('https://auvia/plan', {
      method,
      headers: { Authorization: `Bearer ${await token(user)}` },
      body: body && JSON.stringify(body),
    }),
    env,
  );
  return { status: response.status, ...(await response.json()) };
}

const subscription = (days, changes = {}) => ({
  subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE',
  acknowledgementState: 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
  lineItems: [
    {
      productId: 'auvia_monthly',
      expiryTime: new Date(Date.now() + days * DAY).toISOString(),
      autoRenewingPlan: { autoRenewEnabled: true },
    },
  ],
  ...changes,
});
const lifetime = (state = 'PURCHASED') => ({
  purchaseStateContext: { purchaseState: state },
  acknowledgementState: 'ACKNOWLEDGEMENT_STATE_PENDING',
  productLineItem: [{ productId: 'auvia_lifetime' }],
});
const monthly = { product: 'auvia_monthly', token: purchaseToken };

test('everything is open until plans are switched on', async () => {
  assert.equal((await plan()).plan, 'open');
  assert.equal((await chat(await token())).status, 200);
});

test('opens nothing without a plan', async () => {
  env.PLANS = 'on';
  assert.equal((await plan()).plan, 'none');
  assert.equal((await chat(await token())).status, 402);

  const vault = async (method, path, body) =>
    (
      await worker.fetch(
        new Request(`https://auvia/vault${path}`, {
          method,
          headers: { Authorization: `Bearer ${await token()}` },
          body,
        }),
        env,
      )
    ).status;
  assert.equal(await vault('GET', ''), 200);
  assert.equal(await vault('PUT', '/key', JSON.stringify(backupKey)), 402);
  assert.equal(await vault('DELETE', ''), 200);
});

test('only the reviewer account has a plan without paying', async () => {
  env.PLANS = 'on';
  assert.equal((await plan({ sub: 'undefined' })).plan, 'none');
  env.REVIEWER = 'reviewer';
  const reviewer = await plan({ sub: 'reviewer' });
  assert.deepEqual(reviewer, {
    status: 200,
    plan: 'lifetime',
    until: null,
    renews: false,
    trial: false,
  });
  assert.equal((await chat(await token({ sub: 'reviewer' }))).status, 200);
  assert.equal((await plan()).plan, 'none');
  assert.equal((await chat(await token())).status, 402);
});

test('a subscription follows Google Play', async (t) => {
  env.PLANS = 'on';
  t.mock.timers.enable({ apis: ['Date'], now: Date.now() });
  play = (url, { method }) =>
    Response.json(
      method === 'POST'
        ? {}
        : subscription(30, { acknowledgementState: 'ACKNOWLEDGEMENT_STATE_PENDING' }),
    );
  const bought = await plan({}, 'POST', monthly);
  assert.deepEqual([bought.status, bought.plan, bought.renews], [200, 'monthly', true]);
  assert.deepEqual(playCalls, [
    `GET subscriptionsv2/tokens/${purchaseToken}`,
    `POST subscriptions/auvia_monthly/tokens/${purchaseToken}:acknowledge`,
  ]);
  await plan();
  assert.equal(playCalls.length, 2);

  play = () => Response.json(subscription(30));
  t.mock.timers.tick(31 * DAY);
  assert.equal((await plan()).plan, 'monthly');

  play = () => new Response('', { status: 500 });
  t.mock.timers.tick(31 * DAY);
  assert.equal((await plan()).plan, 'monthly');
  t.mock.timers.tick(3 * DAY);
  assert.equal((await plan()).plan, 'none');

  play = () =>
    Response.json(subscription(5, { subscriptionState: 'SUBSCRIPTION_STATE_ON_HOLD' }));
  assert.equal((await plan()).plan, 'none');
  play = () => Response.json(subscription(30));
  t.mock.timers.tick(DAY);
  assert.equal((await plan()).plan, 'monthly');
});

test('a free trial comes from Google Play and becomes a paid plan', async (t) => {
  env.PLANS = 'on';
  t.mock.timers.enable({ apis: ['Date'], now: Date.now() });
  const during = (days, offerPhase) => {
    const found = subscription(days);
    found.lineItems[0].offerPhase = offerPhase;
    return found;
  };
  play = () => Response.json(during(7, { freeTrial: {} }));
  const started = await plan({}, 'POST', monthly);
  assert.deepEqual([started.plan, started.trial], ['monthly', true]);
  assert.equal((await chat(await token())).status, 200);

  play = () => Response.json(during(30, { basePrice: {} }));
  t.mock.timers.tick(7 * DAY + 1);
  const paid = await plan();
  assert.deepEqual([paid.plan, paid.trial], ['monthly', false]);
});

test('a canceled free trial ends when its days are over', async (t) => {
  env.PLANS = 'on';
  t.mock.timers.enable({ apis: ['Date'], now: Date.now() });
  play = () => Response.json(subscription(7));
  await plan({}, 'POST', monthly);
  play = () =>
    Response.json(subscription(-1, { subscriptionState: 'SUBSCRIPTION_STATE_EXPIRED' }));
  t.mock.timers.tick(7 * DAY + 1);
  assert.equal((await plan()).plan, 'none');
});

test('checks a renewal the moment the old period ends', async (t) => {
  env.PLANS = 'on';
  t.mock.timers.enable({ apis: ['Date'], now: Date.now() });
  play = () => Response.json(subscription(0.01));
  await plan({}, 'POST', monthly);
  play = () => Response.json(subscription(30));
  t.mock.timers.tick(0.02 * DAY);
  assert.equal((await plan()).plan, 'monthly');
});

test('a lifetime purchase stays unless it is refunded', async (t) => {
  env.PLANS = 'on';
  t.mock.timers.enable({ apis: ['Date'], now: Date.now() });
  play = () => Response.json(lifetime());
  const body = { product: 'auvia_lifetime', token: 'b'.repeat(40) };
  assert.equal((await plan({}, 'POST', body)).plan, 'lifetime');
  play = () => Response.json(subscription(30));
  assert.equal((await plan({}, 'POST', monthly)).plan, 'lifetime');
  play = () => Response.json(lifetime());
  t.mock.timers.tick(900 * DAY);
  assert.equal((await plan()).plan, 'lifetime');
  play = () => Response.json(lifetime('CANCELLED'));
  t.mock.timers.tick(DAY);
  assert.equal((await plan()).plan, 'none');
});

const kim = { sub: 'kim', email: 'kim@mail.com' };
const buyerOf = (id) => createHash('sha256').update(id).digest('hex');

test('a purchase stays with the account that bought it', async () => {
  env.PLANS = 'on';
  play = () => Response.json(subscription(30));
  assert.equal((await plan({}, 'POST', monthly)).plan, 'monthly');
  assert.equal((await plan(kim, 'POST', monthly)).status, 409);
  assert.equal((await plan(kim)).plan, 'none');
  assert.equal((await plan()).plan, 'monthly');
});

test('only the buyer can claim a new purchase or take it back', async () => {
  env.PLANS = 'on';
  const lifelong = { product: 'auvia_lifetime', token: 'c'.repeat(40) };
  const buyer = buyerOf('kim');
  for (const [body, found] of [
    [
      monthly,
      subscription(30, {
        externalAccountIdentifiers: { obfuscatedExternalAccountId: buyer },
      }),
    ],
    [lifelong, { ...lifetime(), obfuscatedExternalAccountId: buyer }],
  ]) {
    play = () =>
      Response.json({
        ...found,
        acknowledgementState: 'ACKNOWLEDGEMENT_STATE_PENDING',
      });
    assert.equal((await plan({}, 'POST', body)).status, 409);
    assert.ok(playCalls.every((call) => call.startsWith('GET')));
    assert.equal((await plan(kim, 'POST', body)).status, 200);
    assert.match(playCalls.pop(), /^POST .+:acknowledge$/);
  }

  const moved = { product: 'auvia_monthly', token: 'd'.repeat(40) };
  play = () => Response.json(subscription(30));
  assert.equal((await plan({}, 'POST', moved)).plan, 'monthly');
  play = () =>
    Response.json(
      subscription(30, {
        externalAccountIdentifiers: { obfuscatedExternalAccountId: buyer },
      }),
    );
  assert.equal((await plan(kim, 'POST', moved)).status, 200);
  assert.equal((await plan()).plan, 'none');
});

test('a deleted account releases its purchase', async () => {
  env.PLANS = 'on';
  play = () =>
    Response.json(
      subscription(30, {
        externalAccountIdentifiers: { obfuscatedExternalAccountId: buyerOf('kim') },
      }),
    );
  assert.equal((await plan(kim, 'POST', monthly)).plan, 'monthly');
  assert.equal((await plan(kim, 'DELETE')).status, 200);
  assert.equal((await plan(kim)).plan, 'none');
  assert.equal((await plan({}, 'POST', monthly)).plan, 'monthly');
  assert.equal((await plan({ sub: 'lee', email: 'lee@mail.com' }, 'POST', monthly)).status, 409);
});

test('a released purchase claimed twice at once stays with one account', async (t) => {
  env.PLANS = 'on';
  t.mock.timers.enable({ apis: ['Date'], now: Date.now() });
  play = () => Response.json(lifetime());
  const body = { product: 'auvia_lifetime', token: 'e'.repeat(40) };
  await plan({}, 'POST', body);
  await plan({}, 'DELETE');
  const users = ['ann', 'bob', 'cat'].map((sub) => ({ sub }));
  await Promise.all(users.map((user) => plan(user, 'POST', body)));
  t.mock.timers.tick(DAY);
  const plans = [];
  for (const user of users) plans.push((await plan(user)).plan);
  assert.equal(plans.filter((name) => name === 'lifetime').length, 1);
});

test('limits purchase checks and waits for Google Play to confirm', async () => {
  env.PLANS = 'on';
  busy = 'claim';
  assert.equal((await plan({}, 'POST', monthly)).status, 429);
  assert.equal(playCalls.length, 0);
  busy = null;
  play = (url, { method }) =>
    method === 'POST'
      ? new Response('', { status: 500 })
      : Response.json(
          subscription(30, { acknowledgementState: 'ACKNOWLEDGEMENT_STATE_PENDING' }),
        );
  assert.equal((await plan({}, 'POST', monthly)).status, 503);
  assert.equal((await plan()).plan, 'none');
});

test('refuses made-up purchases', async () => {
  env.PLANS = 'on';
  for (const body of [
    null,
    {},
    { product: 'constructor', token: purchaseToken },
    { product: 'auvia_monthly', token: '../products/x' },
    { product: 'auvia_monthly', token: 5 },
  ]) {
    assert.equal((await plan({}, 'POST', body)).status, 400);
  }
  assert.equal(playCalls.length, 0);
  assert.equal((await plan({}, 'POST', monthly)).status, 404);
  play = () => Response.json(subscription(-1));
  assert.equal((await plan({}, 'POST', monthly)).status, 404);
  play = () => Response.json(subscription(30));
  const other = { product: 'auvia_yearly', token: purchaseToken };
  assert.equal((await plan({}, 'POST', other)).status, 404);
  play = () => Response.json(lifetime('PENDING'));
  const pending = { product: 'auvia_lifetime', token: purchaseToken };
  assert.equal((await plan({}, 'POST', pending)).status, 404);
  play = () => new Response('', { status: 500 });
  assert.equal((await plan({}, 'POST', monthly)).status, 503);
  assert.equal((await plan()).plan, 'none');
});
