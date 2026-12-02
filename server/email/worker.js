import logo from '../../assets/branding/compass-icon.png';
import interFont from '../../assets/fonts/Inter.ttf';
import interLicense from '../../assets/fonts/Inter-OFL.txt';
import template from './verify-email.html';
import copy from './account-email-copy.json';
import { createAccountEmailHandler } from './account-email.js';

const accountEmail = createAccountEmailHandler(template, copy);
const assets = new Map([
  ['/assets/compass-icon.png', [logo, 'image/png']],
  ['/assets/Inter.ttf', [interFont, 'font/ttf']],
  ['/assets/Inter-OFL.txt', [interLicense, 'text/plain; charset=utf-8']],
]);

export default {
  fetch(request, env, ctx) {
    const path = new URL(request.url).pathname;
    if (path === '/api/verify-email' || path === '/api/reset-password') {
      return accountEmail(request, env, ctx);
    }
    const asset = assets.get(path);
    if (asset && (request.method === 'GET' || request.method === 'HEAD')) {
      const [content, type] = asset;
      return new Response(request.method === 'HEAD' ? null : content, {
        headers: {
          'Content-Type': type,
          'Access-Control-Allow-Origin': '*',
          'Cache-Control': 'public, max-age=3600',
          'X-Content-Type-Options': 'nosniff',
        },
      });
    }
    return new Response(null, { status: 404 });
  },
};
