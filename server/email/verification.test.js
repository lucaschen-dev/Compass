import assert from 'node:assert/strict';
import { generateKeyPairSync, verify } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { createVerificationHandler } from './verification.js';

const template = readFileSync(new URL('./verify-email.html', import.meta.url), 'utf8');
const copy = JSON.parse(readFileSync(new URL('./account-email-copy.json', import.meta.url), 'utf8')).verify;
const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const env = {
  FIREBASE_PROJECT_ID: 'compass-test-project',
  FIREBASE_API_KEY: 'test-project-key',
  FIREBASE_LINK_SIGNER: JSON.stringify({
    client_email: 'verification@compass-test-project.iam.gserviceaccount.com',
    private_key: privateKey.export({ format: 'pem', type: 'pkcs8' }),
  }),
  RESEND_API_KEY: 'test-sending-key',
  COMPASS_WEB_ORIGIN: 'https://compass.example',
  EMAIL_ASSET_ORIGIN: 'https://compass-mail.example',
  EMAIL_FROM: 'Compass <noreply@example.com>',
  EMAIL_IP_LIMIT: { limit: async () => ({ success: true }) },
  EMAIL_ACCOUNT_LIMIT: { limit: async () => ({ success: true }) },
};
const requestUrl = 'https://compass-mail.example/api/verify-email';
const actionUrl = 'https://compass-test-project.firebaseapp.com/__/auth/action?mode=verifyEmail&oobCode=test-code';
const headers = { Origin: env.COMPASS_WEB_ORIGIN, Authorization: 'Bearer test.id.token' };

function request(options = {}) {
  return new Request(requestUrl, { method: 'POST', headers, ...options });
}

function providers({ emailVerified = false, sendStatus = 200, link = actionUrl } = {}) {
  const calls = [];
  const handler = createVerificationHandler(template, copy, async (input, options) => {
    const url = new URL(input);
    calls.push(url.host + url.pathname);
    if (url.pathname === '/v1/accounts:lookup') {
      assert.equal(url.searchParams.get('key'), env.FIREBASE_API_KEY);
      assert.deepEqual(JSON.parse(options.body), { idToken: 'test.id.token' });
      return Response.json({ users: [{ localId: 'test-uid', email: 'student@example.com', emailVerified }] });
    }
    if (url.hostname === 'oauth2.googleapis.com') {
      const [header, claims, signature] = options.body.get('assertion').split('.');
      assert.equal(JSON.parse(Buffer.from(header, 'base64url')).alg, 'RS256');
      const payload = JSON.parse(Buffer.from(claims, 'base64url'));
      assert.equal(payload.aud, url.href);
      assert.equal(payload.scope, 'https://www.googleapis.com/auth/identitytoolkit');
      assert.equal(verify('sha256', Buffer.from(`${header}.${claims}`), publicKey,
        Buffer.from(signature, 'base64url')), true);
      return Response.json({ access_token: 'test-google-token', expires_in: 3600 });
    }
    if (url.pathname.endsWith('/accounts:sendOobCode')) {
      assert.equal(url.pathname, '/v1/projects/compass-test-project/accounts:sendOobCode');
      assert.equal(options.headers.Authorization, 'Bearer test-google-token');
      assert.deepEqual(JSON.parse(options.body), {
        requestType: 'VERIFY_EMAIL', email: 'student@example.com', returnOobLink: true,
      });
      return Response.json({ oobLink: link });
    }
    assert.equal(url.href, 'https://api.resend.com/emails');
    assert.equal(options.headers.Authorization, 'Bearer test-sending-key');
    const email = JSON.parse(options.body);
    assert.equal(email.from, env.EMAIL_FROM);
    assert.deepEqual(email.to, ['student@example.com']);
    assert.equal(email.subject, 'Verify your Compass email');
    assert.match(email.html, /href="https:\/\/compass-test-project\.firebaseapp\.com\/__\/auth\/action\?mode=verifyEmail&amp;oobCode=test-code"/);
    assert.match(email.html, /compass-mail\.example\/assets\/Inter\.ttf/);
    assert.match(email.html, /src="cid:compass-logo"/);
    assert.deepEqual(email.attachments, [{
      path: 'https://compass-mail.example/assets/compass-icon.png',
      filename: 'compass-icon.png',
      content_type: 'image/png',
      content_id: 'compass-logo',
    }]);
    assert.doesNotMatch(email.html, /\{\{/);
    assert.ok(email.text.includes(actionUrl));
    return Response.json({ id: 'test-message-id' }, { status: sendStatus });
  });
  return { calls, handler };
}

test('sends the approved template with a Firebase link for the signed-in email', async () => {
  const { handler, calls } = providers();
  const response = await handler(request({ body: '{"email":"ignored@example.com"}' }), env);
  assert.equal(response.status, 204);
  assert.equal(response.headers.get('Access-Control-Allow-Origin'), env.COMPASS_WEB_ORIGIN);
  assert.equal(response.headers.get('Cache-Control'), 'no-store');
  assert.equal(await response.text(), '');
  assert.equal(calls.length, 4);
});

test('accepts the Compass web preflight and requires a token', async () => {
  const { handler, calls } = providers();
  const preflight = await handler(request({ method: 'OPTIONS' }), env);
  assert.equal(preflight.status, 204);
  assert.equal(preflight.headers.get('Access-Control-Allow-Headers'), 'Authorization');
  assert.equal((await handler(request({ headers: {} }), env)).status, 401);
  assert.equal((await handler(request({ headers: { ...headers, Origin: 'https://other.example' } }), env)).status, 403);
  assert.deepEqual(calls, []);
});

test('verification links stay on the public Firebase result page', async () => {
  const link = `${actionUrl}&continueUrl=${encodeURIComponent(env.COMPASS_WEB_ORIGIN)}`;
  const { handler } = providers({ link });
  const response = await handler(request(), env);
  assert.equal(response.status, 204);
});

test('skips link generation for already verified and rate-limited accounts', async () => {
  const verifiedAccount = providers({ emailVerified: true });
  const verified = await verifiedAccount.handler(request(), env);
  assert.equal(verified.status, 409);
  assert.deepEqual(verifiedAccount.calls, ['identitytoolkit.googleapis.com/v1/accounts:lookup']);
  const limitedAccount = providers();
  const limited = await limitedAccount.handler(request(), {
    ...env, EMAIL_ACCOUNT_LIMIT: { limit: async ({ key }) => ({ success: key !== 'test-uid' }) },
  });
  assert.equal(limited.status, 429);
  assert.deepEqual(limitedAccount.calls, ['identitytoolkit.googleapis.com/v1/accounts:lookup']);
});

test('keeps sign-up in the verification step if the provider rejects email', async () => {
  const { handler } = providers({ sendStatus: 403 });
  const response = await handler(request(), env);
  assert.equal(response.status, 503);
  assert.deepEqual(await response.json(), { code: 'email_unavailable' });
});

test('declines unexpected links and keeps their values out of responses', async () => {
  const { handler, calls } = providers({ link: actionUrl.replace('firebaseapp.com', 'example.com') });
  const response = await handler(request(), env);
  assert.equal(response.status, 503);
  assert.deepEqual(await response.json(), { code: 'email_unavailable' });
  assert.equal(calls.length, 3);
});
