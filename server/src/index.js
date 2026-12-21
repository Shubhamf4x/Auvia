import { signedInUser } from './auth.js';
export { Usage } from './usage.js';

const DAHL_URL = 'https://inference.dahl.global/v1/chat/completions';
const MODELS = [
  'deepseek-ai/DeepSeek-V4-Flash-0731',
  'zai-org/GLM-5.3-Flash',
  'MiniMaxAI/MiniMax-M2.7',
];
const ROLES = ['system', 'user', 'assistant'];
const MAX_MESSAGES = 12;
const MAX_CHARACTERS = 80000;
const MAX_REPLY_TOKENS = 4096;
const PATIENCE = 25000;

const failure = (status, code) => Response.json({ error: code }, { status });

function readMessages(body) {
  const messages = body?.messages;
  if (!Array.isArray(messages) || !messages.length) return null;
  if (messages.length > MAX_MESSAGES) return null;
  let characters = 0;
  for (const message of messages) {
    if (!ROLES.includes(message?.role)) return null;
    if (typeof message.content !== 'string') return null;
    characters += message.content.length;
  }
  if (characters > MAX_CHARACTERS) return null;
  return messages.map(({ role, content }) => ({ role, content }));
}

async function ask(model, messages, key) {
  const patience = new AbortController();
  const timer = setTimeout(() => patience.abort(), PATIENCE);
  try {
    const response = await fetch(DAHL_URL, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${key}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        model,
        messages,
        max_tokens: MAX_REPLY_TOKENS,
        temperature: 0.2,
        stream: true,
      }),
      signal: patience.signal,
    });
    if (response.ok) return response;
    await response.body?.cancel();
    return null;
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

export default {
  async fetch(request, env) {
    if (new URL(request.url).pathname !== '/chat') return failure(404, 'path');
    if (request.method !== 'POST') return failure(405, 'method');

    const user = await signedInUser(
      request.headers.get('Authorization'),
      env.FIREBASE_PROJECT,
    ).catch(() => undefined);
    if (user === undefined) return failure(503, 'unavailable');
    if (user === null) return failure(401, 'sign-in');
    if (!user.verified) return failure(403, 'email');

    const messages = readMessages(await request.json().catch(() => null));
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

    for (const model of MODELS) {
      const reply = await ask(model, messages, env.DAHL_KEY);
      if (reply) {
        return new Response(reply.body, {
          headers: {
            'Content-Type': 'text/event-stream; charset=utf-8',
            'Cache-Control': 'no-store',
          },
        });
      }
    }
    await count(-1);
    return failure(503, 'unavailable');
  },
};
