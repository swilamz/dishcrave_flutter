import { fingerprint } from './release-guard.mjs';
import { validWidget, remoteOrigin } from '../../website/scripts/config.js';
import { cp, lstat, mkdtemp, readFile, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join, sep } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const projectId = 'dishcrave-app';
const siteId = 'dishcrave-online';
const turnstileOrigin = 'https://challenges.cloudflare.com';
const approvedWorkerOrigins = Object.freeze({
  production: 'https://dishcrave-waitlist.abdoswilam79.workers.dev',
  staging: 'https://dishcrave-waitlist-staging.abdoswilam79.workers.dev',
});
const productionOrigins = new Set([
  'https://dishcrave.online',
  'https://dishcrave-online.web.app',
  'https://dishcrave-online.firebaseapp.com',
]);
const publicPages = new Set(['index.html', 'ar/index.html', 'privacy/index.html',
  'confirm/index.html', 'unsubscribe/index.html', 'robots.txt', 'sitemap.xml', 'styles/main.css']);
const publicScripts = new Set(['app', 'growth', 'config', 'confirm', 'i18n', 'locale-init',
  'privacy', 'token-page', 'turnstile', 'unsubscribe', 'waitlist-targets']);
const publicDirectories = new Set(['ar', 'privacy', 'confirm', 'unsubscribe', 'styles',
  'scripts', 'assets', 'assets/food', 'assets/fonts']);

export function isPublicWebsitePath(path) {
  if (path === '' || publicDirectories.has(path) || publicPages.has(path)) return true;
  if (path.startsWith('scripts/') && path.endsWith('.js')) return publicScripts.has(path.slice(8, -3));
  if (/^assets\/(?:(?:apple-touch-icon|favicon-32|og-image-v5)\.png|dishcrave-logo\.(?:png|webp)|(?:explore|places|story)-v5\.webp)$/.test(path)) return true;
  if (/^assets\/food\/(?:burger|coffee|dessert|pasta|pizza|sushi)\.webp$/.test(path)) return true;
  return /^assets\/fonts\/(?:cairo-arabic-v31\.woff2|plus-jakarta-sans-latin-v12\.woff2|(?:cairo|plus-jakarta-sans)-OFL\.txt)$/.test(path);
}

function httpsOrigin(value, label) {
  const url = new URL(value);
  if (url.protocol !== 'https:' || url.pathname !== '/' || url.search || url.hash ||
      url.username || url.password || url.port) throw new Error(`Invalid ${label} HTTPS origin.`);
  return url;
}

export function selectWaitlistTargets(mode, apiValue, siteKey, originValues) {
  if (!['staging', 'production'].includes(mode)) throw new Error('Choose staging or production.');
  const api = httpsOrigin(apiValue, 'Worker');
  if (api.origin !== approvedWorkerOrigins[mode] || originValues.some(origin => remoteOrigin(origin) !== api.origin)) {
    throw new Error('Provide the approved Worker origin for this environment.');
  }
  if (!validWidget(mode,siteKey)) {
    throw new Error('A real Turnstile public site key is required.');
  }
  const origins = [...new Set(originValues.map(value => httpsOrigin(value, 'website').origin))];
  if (!origins.length) throw new Error('Provide the exact website origins authorized by the Worker.');
  if (mode === 'production') {
    if (!origins.includes('https://dishcrave.online') || origins.some(origin => !productionOrigins.has(origin))) {
      throw new Error('Use the canonical site and explicitly configured production aliases.');
    }
  } else if (origins.some(origin => !/^https:\/\/dishcrave-online--[a-z0-9-]+\.web\.app$/.test(origin))) {
    throw new Error('Staging requires an isolated Firebase Hosting preview channel origin.');
  }
  return Object.fromEntries(origins.map(origin => [origin, { apiOrigin: api.origin, turnstileSiteKey: siteKey }]));
}

export async function copyPublicWebsite(websiteSource, destination) {
  await cp(websiteSource, destination, {
    recursive: true,
    filter: async source => {
      const relative = source.slice(websiteSource.length).split(sep).filter(Boolean).join('/');
      if (!isPublicWebsitePath(relative)) return false;
      const entry = await lstat(source);
      if (entry.isSymbolicLink() || (relative === '' || publicDirectories.has(relative) ? !entry.isDirectory() : !entry.isFile() || entry.nlink !== 1)) {
        throw new Error('Public website paths must be regular files or directories.');
      }
      return true;
    },
  });
}

export function workerHostingConfig(original, apiOrigin) {
  const hosting = structuredClone(original.hosting.find(entry => entry.target === 'website'));
  if (!hosting || hosting.public !== 'website') throw new Error('The website Hosting target changed.');
  hosting.ignore = [...new Set([
    ...hosting.ignore,
    'admin/**',
  ])];
  if (hosting.rewrites || hosting.redirects || hosting.predeploy || hosting.postdeploy ||
      ![...Object.values(approvedWorkerOrigins),'http://127.0.0.1','http://127.0.0.1:8787'].includes(apiOrigin)) {
    throw Error('Unexpected routing or Worker destination.');
  }

  const csp = hosting.headers.find(entry => entry.source === '**')?.headers.find(
    header => header.key === 'Content-Security-Policy',
  );
  if (!csp) throw new Error('The website CSP is missing.');
  const rules = new Map(csp.value.split(';').filter(Boolean).map(rule => {
    const [name, ...values] = rule.trim().split(/\s+/);
    return [name, new Set(values)];
  }));
  // The standalone website uses local assets and only Turnstile and the Worker.
  rules.set('script-src', new Set(["'self'", turnstileOrigin]));
  rules.set('style-src', new Set(["'self'", "'unsafe-inline'"]));
  rules.set('font-src', new Set(["'self'"]));
  rules.set('frame-src', new Set([turnstileOrigin]));
  rules.set('connect-src', new Set(["'self'", apiOrigin, turnstileOrigin]));
  rules.set('object-src', new Set(["'none'"]));
  rules.set('base-uri', new Set(["'none'"]));
  csp.value = [...rules].map(([directive, values]) => [directive, ...values].join(' ')).join('; ');
  for (const source of ['/scripts/waitlist-targets.js', '/confirm', '/confirm/**', '/unsubscribe', '/unsubscribe/**']) {
    hosting.headers.push({ source, headers: [{ key: 'Cache-Control', value: 'no-store' }] });
  }
  return { hosting: [hosting] };
}

async function main() {
  const [mode, api, siteKey, ...origins] = process.argv.slice(2);
  const targets = selectWaitlistTargets(mode, api, siteKey, origins);
  const { apiOrigin } = Object.values(targets)[0];
  const root = fileURLToPath(new URL('../../', import.meta.url));
  const original = JSON.parse(await readFile(join(root, 'tools/website/hosting-template.json'), 'utf8'));
  const rc = JSON.parse(await readFile(join(root, '.firebaserc'), 'utf8'));
  const sites = rc.targets?.[projectId]?.hosting?.website;
  if (sites?.length !== 1 || sites[0] !== siteId) throw new Error('Unexpected website Hosting target mapping.');
  const config = workerHostingConfig(original, apiOrigin);
  if (mode === 'staging') config.hosting[0].headers[0].headers.push({key:'X-Robots-Tag',value:'noindex, nofollow'});
  config.hosting[0].predeploy = ['node release-guard.mjs'];
  const worker = JSON.parse((await readFile(join(root,'backend/waitlist-worker/wrangler.jsonc'),'utf8')).replace(/^\s*\/\/.*$/gm,'')).env[mode];
  const allowed = worker.vars.WAITLIST_ALLOWED_ORIGINS.split(',');
  if (worker.vars.WAITLIST_MODE !== mode || allowed.length !== origins.length ||
      !allowed.every(value => Object.hasOwn(targets,value)) || !Object.hasOwn(targets,worker.vars.WAITLIST_SITE_URL) ||
      !apiOrigin.startsWith('https://' + worker.name + '.')) throw Error('Hosting and Worker environment disagree.');
  const destination = await mkdtemp(join(tmpdir(), 'dishcrave-worker-hosting-'));
  const websiteSource = join(root, 'website');
  await copyPublicWebsite(websiteSource, join(destination, 'website'));
  await Promise.all([
    writeFile(join(destination, 'website/scripts/waitlist-targets.js'),
      `export const REMOTE_WAITLIST_TARGETS = Object.freeze(${JSON.stringify(targets, null, 2)});\n`),
    writeFile(join(destination, 'firebase.json'), JSON.stringify(config, null, 2) + '\n'),
    writeFile(join(destination, '.firebaserc'), JSON.stringify({
      projects: { default: projectId },
      targets: { [projectId]: { hosting: { website: sites } } },
    }, null, 2) + '\n'),
  ]);
  await cp(join(root,'tools/website/release-guard.mjs'),join(destination,'release-guard.mjs'));
  const hashes = await fingerprint(destination);
  for (const path of [...publicPages,...[...publicScripts].map(n=>'scripts/'+n+'.js'),
      'assets/explore-v5.webp','assets/places-v5.webp','assets/story-v5.webp','assets/og-image-v5.png']) {
    if (!hashes['website/'+path]) throw Error('Missing release file ' + path);
  }
  await writeFile(join(destination,'manifest.json'),JSON.stringify({mode,targets,hashes},null,2)+'\n');
  console.log(JSON.stringify({destination,mode,apiOrigin,liveChecks:'required before upload'},null,2));
}

if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url) {
  main().catch(error => {
    console.error(error.message);
    process.exitCode = 1;
  });
}
