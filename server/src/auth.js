const KEYS_URL =
  'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';
const KEYS_TTL = 60 * 60 * 1000;
const KEYS_RETRY = 60 * 1000;

let cache = { keys: [], at: 0 };

async function publicKey(kid) {
  const age = Date.now() - cache.at;
  const known = cache.keys.find((key) => key.kid === kid);
  if (known && age < KEYS_TTL) return known;
  if (age > KEYS_RETRY) {
    const response = await fetch(KEYS_URL);
    if (!response.ok) throw new Error('Google keys are not available');
    cache = { keys: (await response.json()).keys, at: Date.now() };
  }
  return cache.keys.find((key) => key.kid === kid);
}

const bytes = (part) =>
  Uint8Array.from(
    atob(part.replaceAll('-', '+').replaceAll('_', '/')),
    (char) => char.charCodeAt(0),
  );
const json = (part) => JSON.parse(new TextDecoder().decode(bytes(part)));

export async function signedInUser(header, project) {
  const parts = header?.match(/^Bearer ([\w-]+)\.([\w-]+)\.([\w-]+)$/);
  if (!parts) return null;
  const [, head, body, signature] = parts;
  let info, claims;
  try {
    info = json(head);
    claims = json(body);
  } catch {
    return null;
  }
  const now = Date.now() / 1000;
  if (
    info.alg !== 'RS256' ||
    claims.aud !== project ||
    claims.iss !== `https://securetoken.google.com/${project}` ||
    typeof claims.sub !== 'string' ||
    !claims.sub ||
    claims.sub.length > 128 ||
    !(claims.exp > now) ||
    !(claims.iat <= now + 60)
  ) {
    return null;
  }
  const jwk = await publicKey(info.kid);
  if (!jwk) return null;
  const algorithm = { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' };
  const key = await crypto.subtle.importKey('jwk', jwk, algorithm, false, [
    'verify',
  ]);
  const valid = await crypto.subtle.verify(
    algorithm,
    key,
    bytes(signature),
    new TextEncoder().encode(`${head}.${body}`),
  );
  return valid
    ? {
        id: claims.sub,
        email: String(claims.email),
        verified: claims.email_verified === true,
      }
    : null;
}
