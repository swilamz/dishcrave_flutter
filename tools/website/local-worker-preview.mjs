import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { extname } from 'node:path';
import { isPublicWebsitePath, workerHostingConfig } from './prepare-worker-hosting.mjs';

const worker = 'http://127.0.0.1:8787';
const host = '127.0.0.1';
const port = 8788;
const website = new URL('../../website/', import.meta.url);
const config = JSON.parse(await readFile(new URL('./hosting-template.json', import.meta.url)));
const { headers: rules } = workerHostingConfig(config, worker).hosting[0];
const headers = Object.fromEntries(rules.find(rule => rule.source === '**').headers
  .map(({ key, value }) => [key, value]));
const types = {
  '.html': 'text/html; charset=utf-8', '.css': 'text/css', '.js': 'text/javascript',
  '.woff2': 'font/woff2', '.png': 'image/png', '.webp': 'image/webp',
  '.txt': 'text/plain; charset=utf-8', '.xml': 'application/xml',
};
const bootstrap = `window.DISHCRAVE_WAITLIST_PREVIEW = Object.freeze({
  apiOrigin: '${worker}', turnstileSiteKey: '1x00000000000000000000AA'
});`;

createServer(async (request, response) => {
  const reply = (status, contentType, body = '') => {
    response.writeHead(status, { ...headers, 'Cache-Control': 'no-store', 'Content-Type': contentType });
    response.end(request.method === 'HEAD' ? '' : body);
  };
  if (!['GET', 'HEAD'].includes(request.method)) return reply(405, types['.txt']);
  const path = new URL(request.url, `http://${host}:${port}`).pathname.slice(1);
  if (path === 'local-preview.js') return reply(200, types['.js'], bootstrap);

  const file = extname(path) ? path : `${path.replace(/\/$/, '')}${path ? '/' : ''}index.html`;
  if (!isPublicWebsitePath(file) || !types[extname(file)]) {
    return reply(404, types['.txt'], 'Page not found.');
  }
  try {
    const content = await readFile(new URL(file, website));
    reply(200, types[extname(file)], extname(file) === '.html'
      ? content.toString().replace('</head>', '  <script src="/local-preview.js"></script>\n</head>')
      : content);
  } catch {
    reply(404, types['.txt'], 'Page not found.');
  }
}).listen(port, host, () => console.log(`Local Dishcrave preview http://${host}:${port}/`));
