import { failure } from './http.js';
import { findPurchase, LIFETIME } from './play.js';

const HOUR = 60 * 60 * 1000;
const DAY = 24 * HOUR;
const TRIAL = 7 * DAY;
const PATIENCE = 3 * DAY;
const TOKEN = /^[\w.-]{20,1000}$/;
const PLANS = {
  auvia_monthly: 'monthly',
  auvia_yearly: 'yearly',
  [LIFETIME]: 'lifetime',
};

export class Plan {
  constructor(state) {
    this.storage = state.storage;
  }

  async fetch(request) {
    const { value, keep } = await request.json();
    const saved = (await this.storage.get('value')) ?? null;
    if (value === undefined || (keep && saved !== null)) {
      return Response.json(saved);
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

async function trialOf(email) {
  const bytes = new TextEncoder().encode(email.toLowerCase());
  const hash = await crypto.subtle.digest('SHA-256', bytes);
  return `trial:${[...new Uint8Array(hash)].join('.')}`;
}

const isLive = ({ until }, extra = 0) =>
  until === null || Date.now() < until + extra;
const view = ({ product, until, renews }) => ({
  plan: PLANS[product],
  until,
  renews,
});

async function paidPlan(env, user) {
  const record = await slot(env, paidBy(user.id));
  if (!record) return null;
  const rest = isLive(record) ? DAY : HOUR;
  const justEnded = !isLive(record) && record.checked < record.until;
  if (!justEnded && Date.now() - record.checked < rest) {
    return isLive(record) ? view(record) : null;
  }
  let found;
  try {
    found = await findPurchase(env.PLAY_KEY, record.product, record.token);
  } catch {
    return isLive(record, PATIENCE) ? view(record) : null;
  }
  const fresh = { ...record, ...(found ?? { until: 0 }), checked: Date.now() };
  await slot(env, paidBy(user.id), { value: fresh });
  return isLive(fresh) ? view(fresh) : null;
}

const trialStart = async (env, user) =>
  slot(env, await trialOf(user.email), { value: Date.now(), keep: true });

export async function planOf(env, user) {
  if (env.PLANS !== 'on') return { plan: 'open' };
  const paid = await paidPlan(env, user);
  if (paid) return paid;
  const until = (await trialStart(env, user)) + TRIAL;
  return { plan: Date.now() < until ? 'trial' : 'none', until, renews: false };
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
  if (!found || !isLive(found)) return failure(404, 'purchase');

  const owner = await slot(env, ownerOf(token));
  if (owner && owner !== user.id) {
    const theirs = await slot(env, paidBy(owner));
    if (theirs?.token === token) {
      await slot(env, paidBy(owner), { value: null });
    }
  }
  await slot(env, ownerOf(token), { value: user.id });
  await trialStart(env, user);

  const mine = await slot(env, paidBy(user.id));
  if (!mine || !isLive(mine) || mine.product !== LIFETIME) {
    await slot(env, paidBy(user.id), {
      value: { product, token, ...found, checked: Date.now() },
    });
  }
  return Response.json(await planOf(env, user));
}

export async function forgetPlan(env, user) {
  await slot(env, paidBy(user.id), { value: null });
  return Response.json({});
}
