import { signedInUser } from './auth.js';
import { failure, readJson, secured } from './http.js';
import { claimPurchase, forgetPlan, planOf } from './plan.js';
export { Plan } from './plan.js';
export { Usage } from './usage.js';
export { Vault } from './vault.js';

const DAHL_URL = 'https://inference.dahl.global/v1/chat/completions';
const MODELS = [
  'MiniMaxAI/MiniMax-M2.7',
  'deepseek-ai/DeepSeek-V4-Flash-0731',
  'zai-org/GLM-5.3-Flash',
];
const METHODS = {
  chat: ['POST'],
  plan: ['GET', 'POST', 'DELETE'],
  vault: ['GET', 'POST', 'PUT', 'DELETE'],
};
const PAID_METHODS = ['POST', 'PUT'];
const TURNS = ['user', 'assistant'];
const MAX_MESSAGES = 12;
const MAX_CHARACTERS = 80000;
const MAX_BYTES = 400_000;
const MAX_PURCHASE_BYTES = 2000;
const MAX_REPLY_TOKENS = 4096;
const HEAD_START = 4000;
const PATIENCE = 50000;
const TRIES = 5;

function readMessages(body) {
  const messages = body?.messages;
  if (!Array.isArray(messages) || !messages.length) return null;
  if (messages.length > MAX_MESSAGES) return null;
  let characters = 0;
  for (const [index, message] of messages.entries()) {
    if (!(index ? TURNS : ['system']).includes(message?.role)) return null;
    if (typeof message.content !== 'string') return null;
    characters += message.content.length;
  }
  if (messages.at(-1).role !== 'user') return null;
  if (characters > MAX_CHARACTERS) return null;
  return messages.map(({ role, content }) => ({ role, content }));
}

const pause = (time) => new Promise((done) => setTimeout(done, time));

async function ask(model, messages, env, signal, onRefused) {
  for (let i = 0; i < TRIES && !signal.aborted; i++) {
    if (i) await pause(Number(env.RETRY_DELAY));
    const response = await fetch(DAHL_URL, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${env.DAHL_KEY}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        model,
        messages,
        max_tokens: MAX_REPLY_TOKENS,
        temperature: 0.2,
        stream: true,
      }),
      signal,
    }).catch(() => null);
    if (response?.ok) return response;
    onRefused();
    await response?.body?.cancel();
    if (response && response.status !== 429 && response.status < 500) break;
  }
  throw new Error('No answer');
}

async function firstReply(messages, env) {
  const stops = MODELS.map(() => new AbortController());
  const timers = [];
  const stopAll = (winner) =>
    stops.forEach((stop, index) => index !== winner && stop.abort());
  const start = (index) => {
    const refused = new Promise((done) => {
      timers.push(setTimeout(done, HEAD_START));
      ask(MODELS[index], messages, env, stops[index].signal, done).then(
        (reply) => {
          stopAll(index);
          answered(reply);
        },
        () => {
          left -= 1;
          if (!left) answered(null);
        },
      );
    });
    if (index + 1 < MODELS.length) {
      refused.then(() => stops[index + 1].signal.aborted || start(index + 1));
    }
  };
  let left = MODELS.length;
  let answered;
  const reply = new Promise((done) => (answered = done));
  timers.push(
    setTimeout(() => {
      stopAll();
      answered(null);
    }, PATIENCE),
  );
  start(0);
  try {
    return await reply;
  } finally {
    timers.forEach(clearTimeout);
  }
}

async function chat(request, env, user) {
  const messages = readMessages(await readJson(request, MAX_BYTES));
  if (!messages) return failure(400, 'request');

  const usage = env.USAGE.get(env.USAGE.idFromName(user.id));
  const count = async (change) => {
    const response = await usage.fetch('https://usage/', {
      method: 'POST',
      body: JSON.stringify({ change, limit: Number(env.DAILY_LIMIT) }),
    });
    return (await response.json()).allowed;
  };
  if (!(await count(1))) return failure(429, 'limit');

  const reply = await firstReply(messages, env);
  if (reply) {
    return new Response(reply.body, {
      headers: { 'Content-Type': 'text/event-stream; charset=utf-8' },
    });
  }
  await count(-1);
  return failure(503, 'unavailable');
}

async function claim(request, env, user) {
  if (!(await allowed(env.CLAIM_RATE, user.id))) return failure(429, 'rate');
  return claimPurchase(env, user, await readJson(request, MAX_PURCHASE_BYTES));
}

async function plan(request, env, user) {
  switch (request.method) {
    case 'GET':
      return Response.json(await planOf(env, user));
    case 'DELETE':
      return forgetPlan(env, user);
    default:
      return claim(request, env, user);
  }
}

const allowed = async (limiter, key) => (await limiter.limit({ key })).success;

async function answer(request, env) {
  const url = new URL(request.url);
  if (url.protocol !== 'https:') return failure(403, 'https');
  const [, area] = url.pathname.split('/');
  const methods = METHODS[area];
  if (!methods) return failure(404, 'path');
  if (!methods.includes(request.method)) return failure(405, 'method');
  const address = request.headers.get('CF-Connecting-IP') ?? '';
  if (!(await allowed(env.ADDRESS_RATE, address))) return failure(429, 'rate');

  const user = await signedInUser(
    request.headers.get('Authorization'),
    env.FIREBASE_PROJECT,
  ).catch(() => undefined);
  if (user === undefined) return failure(503, 'unavailable');
  if (user === null) return failure(401, 'sign-in');
  if (!user.verified) return failure(403, 'email');

  const rate = area === 'chat' ? env.CHAT_RATE : env.VAULT_RATE;
  if (!(await allowed(rate, user.id))) return failure(429, 'rate');
  if (area === 'plan') return plan(request, env, user);
  if (
    PAID_METHODS.includes(request.method) &&
    (await planOf(env, user)).plan === 'none'
  ) {
    return failure(402, 'plan');
  }
  return area === 'chat'
    ? chat(request, env, user)
    : env.VAULT.get(env.VAULT.idFromName(user.id)).fetch(request);
}

export default {
  async fetch(request, env) {
    return secured(
      await answer(request, env).catch(() => failure(500, 'server')),
    );
  },
};
