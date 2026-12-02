import assert from 'node:assert/strict';
import { generateKeyPairSync, verify } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { createAccountEmailHandler } from './account-email.js';

const template = readFileSync(new URL('./verify-email.html', import.meta.url), 'utf8');
const copy = JSON.parse(readFileSync(new URL('./account-email-copy.json', import.meta.url), 'utf8'));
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
  RESET_IP_LIMIT: { limit: async () => ({ success: true }) },
  RESET_ADDRESS_LIMIT: { limit: async () => ({ success: true }) },
};
const requestUrl = 'https://compass-mail.example/api/verify-email';
const actionUrl = 'https://compass-test-project.firebaseapp.com/__/auth/action?mode=verifyEmail&oobCode=test-code';
const resetRequestUrl = 'https://compass-mail.example/api/reset-password';
const resetActionUrl = 'https://compass-test-project.firebaseapp.com/__/auth/action?mode=resetPassword&oobCode=reset-code';
const headers = { Origin: env.COMPASS_WEB_ORIGIN, Authorization: 'Bearer test.id.token' };

function request(options = {}) {
  return new Request(requestUrl, { method: 'POST', headers, ...options });
}

function providers({ emailVerified = false, sendStatus = 200, link = actionUrl } = {}) {
  const calls = [];
  const handler = createAccountEmailHandler(template, copy, async (input, options) => {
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

function resetRequest(body = JSON.stringify({ email: ' STUDENT@EXAMPLE.COM ' }), options = {}) {
  return new Request(resetRequestUrl, {
    method: 'POST',
    headers: { Origin: env.COMPASS_WEB_ORIGIN, 'Content-Type': 'application/json' },
    body,
    ...options,
  });
}

function resetProviders({
  result = { oobLink: resetActionUrl },
  linkStatus = 200,
  waitForLink = Promise.resolve(),
} = {}) {
  const requests = [];
  const jobs = [];
  const context = { waitUntil: (job) => jobs.push(job) };
  const handler = createAccountEmailHandler(template, copy, async (input, options) => {
    const url = new URL(input);
    requests.push({ url, options });
    if (url.hostname === 'oauth2.googleapis.com') {
      return Response.json({ access_token: 'test-google-token', expires_in: 3600 });
    }
    if (url.pathname.endsWith('/accounts:sendOobCode')) {
      await waitForLink;
      return Response.json(result, { status: linkStatus });
    }
    return Response.json({ id: 'test-reset-message' });
  });
  return { handler, context, requests, jobs };
}

test('sends a branded reset button with an inline logo and no private site redirect', { timeout: 5000 }, async () => {
  let finishLink;
  const waitForLink = new Promise((resolve) => { finishLink = resolve; });
  const link = `${resetActionUrl}&continueUrl=${encodeURIComponent(env.COMPASS_WEB_ORIGIN)}`;
  const { handler, context, jobs, requests } = resetProviders({ waitForLink, result: { oobLink: link } });
  const response = await handler(resetRequest(), env, context);
  assert.equal(response.status, 204);
  assert.equal(await response.text(), '');
  assert.equal(jobs.length, 1);
  finishLink();
  await Promise.all(jobs);

  assert.equal(requests.length, 3);
  assert.equal(requests[1].url.pathname, '/v1/projects/compass-test-project/accounts:sendOobCode');
  assert.equal(requests[1].options.headers.Authorization, 'Bearer test-google-token');
  assert.deepEqual(JSON.parse(requests[1].options.body), {
    requestType: 'PASSWORD_RESET', email: 'student@example.com', returnOobLink: true,
  });
  assert.equal(requests[2].url.href, 'https://api.resend.com/emails');
  const email = JSON.parse(requests[2].options.body);
  assert.deepEqual(email.to, ['student@example.com']);
  assert.equal(email.subject, 'Reset your Compass password');
  assert.match(email.html, />Reset password<\/span>/);
  assert.match(email.html, /src="cid:compass-logo"/);
  assert.equal(email.attachments[0].content_id, 'compass-logo');
  assert.match(email.html, /href="https:\/\/compass-test-project\.firebaseapp\.com\/__\/auth\/action\?mode=resetPassword&amp;oobCode=reset-code"/);
  assert.ok(email.text.endsWith(resetActionUrl));
  assert.doesNotMatch(email.html, /continueUrl|compass\.example/);
});

test('acknowledges unknown and address-limited users identically without mailing them', async () => {
  const missing = resetProviders({
    result: { error: { message: 'EMAIL_NOT_FOUND' } }, linkStatus: 400,
  });
  const limited = resetProviders();
  const addresses = [];
  const limitedEnv = {
    ...env,
    RESET_ADDRESS_LIMIT: { limit: async ({ key }) => {
      addresses.push(key);
      return { success: false };
    } },
  };
  const unknownResponse = await missing.handler(resetRequest(), env, missing.context);
  const limitedResponse = await limited.handler(resetRequest(), limitedEnv, limited.context);
  assert.equal(unknownResponse.status, 204);
  assert.equal(limitedResponse.status, unknownResponse.status);
  assert.deepEqual([...limitedResponse.headers], [...unknownResponse.headers]);
  assert.equal(await limitedResponse.text(), await unknownResponse.text());
  await Promise.all([...missing.jobs, ...limited.jobs]);
  assert.equal(missing.requests.length, 2);
  assert.deepEqual(limited.requests, []);
  assert.match(addresses[0], /^[A-Za-z0-9_-]{43}$/);
});

test('checks the origin, request body and ingress limit before starting a reset', async () => {
  const { handler, context, jobs, requests } = resetProviders();
  const preflight = await handler(resetRequest(undefined, { method: 'OPTIONS', body: undefined }), env, context);
  assert.equal(preflight.status, 204);
  assert.equal(preflight.headers.get('Access-Control-Allow-Headers'), 'Content-Type');
  const badOrigin = resetRequest(undefined, {
    headers: { Origin: 'https://other.example', 'Content-Type': 'application/json' },
  });
  assert.equal((await handler(badOrigin, env, context)).status, 403);
  assert.equal((await handler(resetRequest('{"email":42}'), env, context)).status, 400);
  const oversized = JSON.stringify({ email: 'student@example.com', extra: 'x'.repeat(4096) });
  assert.equal((await handler(resetRequest(oversized), env, context)).status, 400);
  const limited = { ...env, RESET_IP_LIMIT: { limit: async () => ({ success: false }) } };
  assert.equal((await handler(resetRequest(), limited, context)).status, 429);
  assert.deepEqual(jobs, []);
  assert.deepEqual(requests, []);
});
