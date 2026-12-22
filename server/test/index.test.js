import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import worker, { Usage, Vault } from '../src/index.js';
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

let env, sent, answer, asked, busy;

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
  busy = null;
  answer = () => new Response('data: [DONE]\n\n');
  globalThis.fetch = async (url, options) => {
    if (String(url).includes('securetoken')) return Response.json({ keys: [jwk] });
    sent.push({ ...JSON.parse(options.body), key: options.headers.Authorization });
    return answer(sent.length);
  };
  env = {
    FIREBASE_PROJECT: 'auvia-b8fbe',
    DAILY_LIMIT: '2',
    RETRY_DELAY: '0',
    DAHL_KEY: 'secret',
    ADDRESS_RATE: rate('address'),
    CHAT_RATE: rate('chat'),
    VAULT_RATE: rate('vault'),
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
  assert.equal(sent[3].model, sent[0].model);

  answer = () => new Response('', { status: 402 });
  for (let i = 0; i < 3; i++) {
    assert.equal((await chat(await token())).status, 503);
  }
  answer = () => new Response('ok');
  assert.equal((await chat(await token())).status, 200);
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
