const SCOPE = 'https://www.googleapis.com/auth/androidpublisher';
const TOKENS = 'https://oauth2.googleapis.com/token';
const PURCHASES =
  'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.auvia.app/purchases';
const ACTIVE = [
  'SUBSCRIPTION_STATE_ACTIVE',
  'SUBSCRIPTION_STATE_IN_GRACE_PERIOD',
  'SUBSCRIPTION_STATE_CANCELED',
];
const UNKNOWN = [400, 404, 410];

export const LIFETIME = 'auvia_lifetime';

let access = { token: '', until: 0 };

const encode = (bytes) =>
  btoa(String.fromCharCode(...new Uint8Array(bytes)))
    .replaceAll('+', '-')
    .replaceAll('/', '_')
    .replaceAll('=', '');
const encodeJson = (value) =>
  encode(new TextEncoder().encode(JSON.stringify(value)));

async function signIn(secret) {
  const now = Math.floor(Date.now() / 1000);
  if (access.until > now + 60) return access.token;
  const { client_email: email, private_key: pem } = JSON.parse(secret);
  const key = await crypto.subtle.importKey(
    'pkcs8',
    Uint8Array.from(atob(pem.replace(/-----[^-]+-----|\s/g, '')), (char) =>
      char.charCodeAt(0),
    ),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const claims = {
    iss: email,
    scope: SCOPE,
    aud: TOKENS,
    iat: now,
    exp: now + 3600,
  };
  const data = `${encodeJson({ alg: 'RS256', typ: 'JWT' })}.${encodeJson(claims)}`;
  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    key,
    new TextEncoder().encode(data),
  );
  const response = await fetch(TOKENS, {
    method: 'POST',
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${data}.${encode(signature)}`,
    }),
  });
  if (!response.ok) throw new Error('Google Play sign-in failed');
  const body = await response.json();
  access = { token: body.access_token, until: now + body.expires_in };
  return access.token;
}

async function call(secret, path, method = 'GET') {
  const response = await fetch(`${PURCHASES}/${path}`, {
    method,
    headers: { Authorization: `Bearer ${await signIn(secret)}` },
  });
  if (UNKNOWN.includes(response.status)) return null;
  if (!response.ok) throw new Error('Google Play is not available');
  return method === 'GET' ? response.json() : {};
}

const isNew = (purchase) =>
  purchase.acknowledgementState === 'ACKNOWLEDGEMENT_STATE_PENDING';

export async function findPurchase(secret, product, token) {
  if (product === LIFETIME) {
    const found = await call(secret, `productsv2/tokens/${token}`);
    if (
      found?.purchaseStateContext?.purchaseState !== 'PURCHASED' ||
      !found.productLineItem?.some((item) => item.productId === product)
    ) {
      return null;
    }
    return {
      terms: { until: null, renews: false },
      buyer: found.obfuscatedExternalAccountId,
      isNew: isNew(found),
    };
  }
  const found = await call(secret, `subscriptionsv2/tokens/${token}`);
  const item = found?.lineItems?.find((line) => line.productId === product);
  if (!item || !ACTIVE.includes(found.subscriptionState)) return null;
  return {
    terms: {
      until: Date.parse(item.expiryTime),
      renews: item.autoRenewingPlan?.autoRenewEnabled === true,
      trial: item.offerPhase?.freeTrial !== undefined,
    },
    buyer: found.externalAccountIdentifiers?.obfuscatedExternalAccountId,
    isNew: isNew(found),
  };
}

export async function acknowledge(secret, product, token) {
  const kind = product === LIFETIME ? 'products' : 'subscriptions';
  await call(secret, `${kind}/${product}/tokens/${token}:acknowledge`, 'POST');
}
