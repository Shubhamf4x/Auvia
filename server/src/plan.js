import { failure } from './http.js';
import { acknowledge, findPurchase, LIFETIME } from './play.js';

const HOUR = 60 * 60 * 1000;
const DAY = 24 * HOUR;
const PATIENCE = 3 * DAY;
const TOKEN = /^[\w.-]{20,1000}$/;
const RELEASED = '';
const PLANS = {
  auvia_monthly: 'monthly',
  auvia_yearly: 'yearly',
  [LIFETIME]: 'lifetime',
};
const REVIEWER_PLAN = { product: LIFETIME, until: null, renews: false };

export class Plan {
  constructor(state) {
    this.storage = state.storage;
  }

  async fetch(request) {
    const { value } = await request.json();
    if (value === undefined) {
      return Response.json((await this.storage.get('value')) ?? null);
    }
    if (value === null) await this.storage.delete('value');
    else await this.storage.put('value', value);
    return Response.json(value);
  }
}

async function slot(env, name, change = {}) {
  const response = await env.PLAN.get(env.PLAN.idFromName(name)).fetch(
    'https://plan/',
    { method: 'POST', body: JSON.stringify(change) },
  );
  return response.json();
}

const paidBy = (user) => `user:${user}`;
const ownerOf = (token) => `purchase:${token}`;

const isLive = ({ until }, extra = 0) =>
  until === null || Date.now() < until + extra;
const view = ({ product, until, renews, trial = false }) => ({
  plan: PLANS[product],
  until,
  renews,
  trial,
});

async function paidPlan(env, user) {
  const record = await slot(env, paidBy(user.id));
  if (!record) return null;
  const justEnded = !isLive(record) && record.checked < record.until;
  if (!justEnded && Date.now() - record.checked < HOUR) {
    return isLive(record) ? view(record) : null;
  }
  const owner = await slot(env, ownerOf(record.token));
  if (owner !== null && owner !== user.id) {
    await slot(env, paidBy(user.id), { value: null });
    return null;
  }
  let found;
  try {
    found = await findPurchase(env.PLAY_KEY, record.product, record.token);
  } catch {
    return isLive(record, PATIENCE) ? view(record) : null;
  }
  const fresh = { ...record, ...(found?.terms ?? { until: 0 }), checked: Date.now() };
  await slot(env, paidBy(user.id), { value: fresh });
  return isLive(fresh) ? view(fresh) : null;
}

export async function planOf(env, user) {
  if (env.PLANS !== 'on') return { plan: 'open' };
  if (user.id === env.REVIEWER) return view(REVIEWER_PLAN);
  return (await paidPlan(env, user)) ?? { plan: 'none' };
}

async function fingerprint(id) {
  const hash = await crypto.subtle.digest(
    'SHA-256',
    new TextEncoder().encode(id),
  );
  return [...new Uint8Array(hash)]
    .map((byte) => byte.toString(16).padStart(2, '0'))
    .join('');
}

async function mayUse(user, owner, buyer) {
  if (buyer && buyer === (await fingerprint(user.id))) return true;
  if (owner === null) return !buyer;
  return owner === user.id || owner === RELEASED;
}

export async function claimPurchase(env, user, body) {
  const { product, token } = body ?? {};
  if (!Object.hasOwn(PLANS, product ?? '') || !TOKEN.test(token ?? '')) {
    return failure(400, 'request');
  }
  let found;
  try {
    found = await findPurchase(env.PLAY_KEY, product, token);
  } catch {
    return failure(503, 'unavailable');
  }
  if (!found || !isLive(found.terms)) return failure(404, 'purchase');

  const owner = await slot(env, ownerOf(token));
  if (!(await mayUse(user, owner, found.buyer))) return failure(409, 'owner');
  if (found.isNew) {
    try {
      await acknowledge(env.PLAY_KEY, product, token);
    } catch {
      return failure(503, 'unavailable');
    }
  }
  if (owner && owner !== user.id) {
    const theirs = await slot(env, paidBy(owner));
    if (theirs?.token === token) {
      await slot(env, paidBy(owner), { value: null });
    }
  }
  await slot(env, ownerOf(token), { value: user.id });

  const mine = await slot(env, paidBy(user.id));
  if (!mine || !isLive(mine) || mine.product !== LIFETIME) {
    await slot(env, paidBy(user.id), {
      value: { product, token, ...found.terms, checked: Date.now() },
    });
  }
  return Response.json(await planOf(env, user));
}

export async function forgetPlan(env, user) {
  const record = await slot(env, paidBy(user.id));
  if (record && (await slot(env, ownerOf(record.token))) === user.id) {
    await slot(env, ownerOf(record.token), { value: RELEASED });
  }
  await slot(env, paidBy(user.id), { value: null });
  return Response.json({});
}
