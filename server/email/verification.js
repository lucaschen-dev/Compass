const identityOrigin = 'https://identitytoolkit.googleapis.com';
const googleTokenUrl = 'https://oauth2.googleapis.com/token';
const resendUrl = 'https://api.resend.com/emails';
const requestTimeoutMs = 6000;
const logoContentId = 'compass-logo';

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

export function createVerificationHandler(template, copy, fetcher = fetch) {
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

  async function verificationLink(env, email) {
    const token = await accessToken(env.FIREBASE_LINK_SIGNER);
    const response = await request(
      `${identityOrigin}/v1/projects/${env.FIREBASE_PROJECT_ID}/accounts:sendOobCode`,
      { Authorization: `Bearer ${token}` },
      { requestType: 'VERIFY_EMAIL', email, returnOobLink: true },
    );
    if (!response.ok) throw new Error('Firebase could not generate the verification link.');
    const { oobLink } = await response.json();
    const link = new URL(oobLink);
    if (link.origin !== `https://${env.FIREBASE_PROJECT_ID}.firebaseapp.com` ||
        link.pathname !== '/__/auth/action' ||
        link.searchParams.get('mode') !== 'verifyEmail' || !link.searchParams.get('oobCode')) {
      throw new Error('Firebase returned an unexpected verification link.');
    }
    link.searchParams.delete('continueUrl');
    return link.href;
  }

  return async function verify(requestIn, env) {
    const origin = requestIn.headers.get('Origin');
    const headers = new Headers({ 'Cache-Control': 'no-store', Vary: 'Origin' });
    const error = (status, code) => Response.json({ code }, { status, headers });
    if (origin) {
      if (origin !== env.COMPASS_WEB_ORIGIN) return error(403, 'origin_not_allowed');
      headers.set('Access-Control-Allow-Origin', origin);
    }
    if (requestIn.method === 'OPTIONS') {
      headers.set('Access-Control-Allow-Methods', 'POST');
      headers.set('Access-Control-Allow-Headers', 'Authorization');
      return new Response(null, { status: 204, headers });
    }
    if (requestIn.method !== 'POST') return error(405, 'method_not_allowed');
    // The authenticated Firebase account determines the recipient and link.
    const auth = requestIn.headers.get('Authorization');
    const idToken = auth?.match(/^Bearer ([\w-]+\.[\w-]+\.[\w-]+)$/)?.[1];
    if (!idToken || idToken.length > 8192) return error(401, 'sign_in_required');
    if (!env.FIREBASE_LINK_SIGNER || !env.RESEND_API_KEY) return error(503, 'email_unavailable');
    try {
      const ip = requestIn.headers.get('CF-Connecting-IP') || 'unknown';
      if (!(await env.EMAIL_IP_LIMIT.limit({ key: ip })).success) {
        return error(429, 'rate_limited');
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

      const actionUrl = await verificationLink(env, account.email);
      const values = {
        ...copy,
        actionUrl,
        logoSrc: `cid:${logoContentId}`,
        fontSrc: `${env.EMAIL_ASSET_ORIGIN}/assets/Inter.ttf`,
      };
      const html = template.replace(/\{\{(\w+)\}\}/g, (_, name) => escapeHtml(values[name]));
      const sent = await request(resendUrl, { Authorization: `Bearer ${env.RESEND_API_KEY}` }, {
        from: env.EMAIL_FROM,
        to: [account.email],
        subject: copy.subject,
        html,
        text: `${copy.lead}\n\n${copy.detail}\n${actionUrl}`,
        attachments: [{
          path: `${env.EMAIL_ASSET_ORIGIN}/assets/compass-icon.png`,
          filename: 'compass-icon.png',
          content_type: 'image/png',
          content_id: logoContentId,
        }],
      });
      if (!sent.ok || typeof (await sent.json()).id !== 'string') {
        return error(503, 'email_unavailable');
      }
      return new Response(null, { status: 204, headers });
    } catch {
      return error(503, 'email_unavailable');
    }
  };
}
