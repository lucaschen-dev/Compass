const identityOrigin = 'https://identitytoolkit.googleapis.com';
const googleTokenUrl = 'https://oauth2.googleapis.com/token';
const resendUrl = 'https://api.resend.com/emails';
const requestTimeoutMs = 6000;
const logoContentId = 'compass-logo';
const maxResetRequestBytes = 2048;
const emailPattern = /^[^\s@<>\x00-\x1f\x7f]+@[^\s@<>\x00-\x1f\x7f]+\.[^\s@<>\x00-\x1f\x7f]+$/;
const verifyAction = { requestType: 'VERIFY_EMAIL', mode: 'verifyEmail' };
const resetAction = { requestType: 'PASSWORD_RESET', mode: 'resetPassword' };

function base64Url(value) {
  const bytes = typeof value === 'string' ? new TextEncoder().encode(value) : new Uint8Array(value);
  return btoa(String.fromCharCode(...bytes))
    .replaceAll('+', '-').replaceAll('/', '_').replace(/=+$/, '');
}

function escapeHtml(value) {
  return String(value).replace(/[&<>"']/g, (character) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  })[character]);
}

async function readResetAddress(request) {
  const type = request.headers.get('Content-Type')?.split(';', 1)[0].trim().toLowerCase();
  if (type !== 'application/json') return null;
  const reader = request.body?.getReader();
  if (!reader) return null;
  const bytes = new Uint8Array(maxResetRequestBytes);
  let size = 0;
  try {
    while (true) {
      const part = await reader.read();
      if (part.done) break;
      if (size + part.value.byteLength > maxResetRequestBytes) {
        void reader.cancel().catch(() => {});
        return null;
      }
      bytes.set(part.value, size);
      size += part.value.byteLength;
    }
    const data = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(bytes.subarray(0, size)));
    if (typeof data?.email !== 'string') return null;
    const email = data.email.trim().toLowerCase();
    return email.length <= 254 && emailPattern.test(email) ? email : null;
  } catch {
    return null;
  } finally {
    reader.releaseLock();
  }
}

export function createAccountEmailHandler(template, copy, fetcher = fetch) {
  let googleToken;

  async function request(url, headers, body, form = false) {
    return fetcher(url, {
      method: 'POST',
      headers: { 'Content-Type': form ? 'application/x-www-form-urlencoded' : 'application/json', ...headers },
      body: form ? body : JSON.stringify(body),
      redirect: 'manual',
      signal: AbortSignal.timeout(requestTimeoutMs),
    });
  }

  async function accessToken(serviceAccountJson) {
    const now = Math.floor(Date.now() / 1000);
    if (googleToken?.expiresAt > now + 60) return googleToken.value;

    const { client_email, private_key, private_key_id } = JSON.parse(serviceAccountJson);
    const keyBytes = Uint8Array.from(atob(private_key
      .replace(/-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s/g, '')),
    (character) => character.charCodeAt(0));
    const algorithm = { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' };
    const privateKey = await crypto.subtle.importKey('pkcs8', keyBytes, algorithm, false, ['sign']);
    const header = base64Url(JSON.stringify({ alg: 'RS256', typ: 'JWT', kid: private_key_id }));
    const claims = base64Url(JSON.stringify({
      iss: client_email,
      scope: 'https://www.googleapis.com/auth/identitytoolkit',
      aud: googleTokenUrl,
      iat: now,
      exp: now + 3600,
    }));
    const assertion = `${header}.${claims}`;
    const signature = await crypto.subtle.sign(
      algorithm, privateKey, new TextEncoder().encode(assertion),
    );
    const response = await request(googleTokenUrl, {}, new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${assertion}.${base64Url(signature)}`,
    }), true);
    if (!response.ok) throw new Error('Firebase authorization failed.');
    const token = await response.json();
    if (!token.access_token || !Number.isFinite(token.expires_in)) {
      throw new Error('Firebase did not return a valid access token.');
    }
    googleToken = { value: token.access_token, expiresAt: now + token.expires_in };
    return googleToken.value;
  }

  async function actionLink(env, email, action) {
    const token = await accessToken(env.FIREBASE_LINK_SIGNER);
    const response = await request(
      `${identityOrigin}/v1/projects/${env.FIREBASE_PROJECT_ID}/accounts:sendOobCode`,
      { Authorization: `Bearer ${token}` },
      { requestType: action.requestType, email, returnOobLink: true },
    );
    const result = await response.json();
    if (action === resetAction) {
      const reason = result.error?.message?.split(' ', 1)[0];
      if ((response.status === 400 &&
           ['EMAIL_NOT_FOUND', 'USER_NOT_FOUND', 'USER_DISABLED'].includes(reason)) ||
          (response.ok && !result.oobLink)) return null;
    }
    if (!response.ok) throw new Error('Firebase could not generate the account link.');
    const { oobLink } = result;
    const link = new URL(oobLink);
    if (link.origin !== `https://${env.FIREBASE_PROJECT_ID}.firebaseapp.com` ||
        link.pathname !== '/__/auth/action' ||
        link.username || link.password ||
        link.searchParams.get('mode') !== action.mode || !link.searchParams.get('oobCode')) {
      throw new Error('Firebase returned an unexpected account link.');
    }
    link.searchParams.delete('continueUrl');
    return link.href;
  }

  async function sendAccountEmail(env, email, actionUrl, message) {
    const values = {
      ...message,
      actionUrl,
      logoSrc: `cid:${logoContentId}`,
      fontSrc: `${env.EMAIL_ASSET_ORIGIN}/assets/Inter.ttf`,
    };
    const html = template.replace(/\{\{(\w+)\}\}/g, (_, name) => escapeHtml(values[name]));
    const sent = await request(resendUrl, { Authorization: `Bearer ${env.RESEND_API_KEY}` }, {
      from: env.EMAIL_FROM,
      to: [email],
      subject: message.subject,
      html,
      text: `${message.lead}\n\n${message.detail}\n${actionUrl}`,
      attachments: [{
        path: `${env.EMAIL_ASSET_ORIGIN}/assets/compass-icon.png`,
        filename: 'compass-icon.png',
        content_type: 'image/png',
        content_id: logoContentId,
      }],
    });
    if (!sent.ok || typeof (await sent.json()).id !== 'string') {
      throw new Error('Resend did not accept the account email.');
    }
  }

  async function deliverReset(env, email) {
    try {
      const hash = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(email));
      if (!(await env.RESET_ADDRESS_LIMIT.limit({ key: base64Url(hash) })).success) return;
      const link = await actionLink(env, email, resetAction);
      if (link) await sendAccountEmail(env, email, link, copy.reset);
    } catch {
      console.warn('Compass password reset email could not be sent.');
    }
  }

  return async function accountEmail(requestIn, env, ctx) {
    const reset = new URL(requestIn.url).pathname === '/api/reset-password';
    const origin = requestIn.headers.get('Origin');
    const headers = new Headers({ 'Cache-Control': 'no-store', Vary: 'Origin' });
    const error = (status, code) => Response.json({ code }, { status, headers });
    if (origin) {
      if (origin !== env.COMPASS_WEB_ORIGIN) return error(403, 'origin_not_allowed');
      headers.set('Access-Control-Allow-Origin', origin);
    }
    if (requestIn.method === 'OPTIONS') {
      headers.set('Access-Control-Allow-Methods', 'POST');
      headers.set('Access-Control-Allow-Headers', reset ? 'Content-Type' : 'Authorization');
      return new Response(null, { status: 204, headers });
    }
    if (requestIn.method !== 'POST') return error(405, 'method_not_allowed');
    const auth = requestIn.headers.get('Authorization');
    const idToken = auth?.match(/^Bearer ([\w-]+\.[\w-]+\.[\w-]+)$/)?.[1];
    if (!reset && (!idToken || idToken.length > 8192)) return error(401, 'sign_in_required');
    if (!env.FIREBASE_LINK_SIGNER || !env.RESEND_API_KEY) return error(503, 'email_unavailable');
    try {
      const ip = requestIn.headers.get('CF-Connecting-IP') || 'unknown';
      const ipLimit = reset ? env.RESET_IP_LIMIT : env.EMAIL_IP_LIMIT;
      if (!(await ipLimit.limit({ key: ip })).success) {
        return error(429, 'rate_limited');
      }
      if (reset) {
        const email = await readResetAddress(requestIn);
        if (!email) return error(400, 'invalid_email');
        // Keep the public response independent of account existence and delivery.
        ctx.waitUntil(deliverReset(env, email));
        return new Response(null, { status: 204, headers });
      }
      const lookupUrl = new URL('/v1/accounts:lookup', identityOrigin);
      lookupUrl.searchParams.set('key', env.FIREBASE_API_KEY);
      const lookup = await request(lookupUrl, {}, { idToken });
      if (lookup.status === 400 || lookup.status === 401) {
        return error(401, 'sign_in_required');
      }
      if (!lookup.ok) return error(503, 'email_unavailable');
      const { users } = await lookup.json();
      const account = users?.[0];
      if (!account?.localId || typeof account.email !== 'string' || !account.email || account.disabled) {
        return error(401, 'sign_in_required');
      }
      if (account.emailVerified) return error(409, 'already_verified');
      if (!(await env.EMAIL_ACCOUNT_LIMIT.limit({ key: account.localId })).success) {
        return error(429, 'rate_limited');
      }

      const link = await actionLink(env, account.email, verifyAction);
      await sendAccountEmail(env, account.email, link, copy.verify);
      return new Response(null, { status: 204, headers });
    } catch {
      return error(503, 'email_unavailable');
    }
  };
}
