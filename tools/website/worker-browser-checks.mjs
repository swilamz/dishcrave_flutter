import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import { promisify } from 'node:util';
import { fileURLToPath } from 'node:url';
import { deriveEmailToken } from '../../backend/waitlist-worker/src/email.js';

const exec = promisify(execFile);
const worker = fileURLToPath(new URL('../../backend/waitlist-worker/', import.meta.url));
const wrangler = new URL('node_modules/.bin/wrangler', new URL('../../backend/waitlist-worker/', import.meta.url));

async function localSubscriberRows() {
  const persist = process.env.WEBSITE_QA_WORKER_PERSIST;
  if (!persist || !persist.includes('/dishcrave-browser-worker-') || !persist.endsWith('/d1')) {
    throw new Error('Browser QA needs its own isolated D1 state directory.');
  }
  const { stdout } = await exec(fileURLToPath(wrangler), [
    'd1', 'execute', 'DB', '--local', '--persist-to', persist, '--json', '--command',
    `SELECT type, normalized_email, status, locale, consent_at, marketing_consent, confirmation_job_id,
            restaurant_name, city, contact_name, first_name, platform, business_role, campaign
     FROM waitlist_subscribers ORDER BY normalized_email, type`,
  ], { cwd: worker });
  const rows = JSON.parse(stdout)[0].results;
  assert(rows.every(row => row.normalized_email.endsWith('@example.test')));
  return rows;
}

export async function runWorkerQa({ base, workerOrigin, viewport, go, evaluate, until, screenshot, cdp }) {
  assert.equal(base, 'http://127.0.0.1:8788');
  const health = await fetch(workerOrigin + '/api/waitlist/health', { headers: { Origin: base } });
  assert.equal(health.status, 200);
  assert.equal(health.headers.get('access-control-allow-origin'), base);

  const formVisible = () => evaluate("!document.querySelector('#hero-waitlist-form').hidden");
  const consumerStatus = key => until(
    () => evaluate(`document.querySelector('#hero-status').dataset.messageKey === ${JSON.stringify(key)}`),
    'consumer state ' + key, 30000,
  );
  const activate = selector => evaluate(`document.querySelector(${JSON.stringify(selector)}).click()`);
  const enterEmail = email => evaluate(`
    document.querySelector('#hero-email').value = ${JSON.stringify(email)};
    document.querySelector('#hero-email').focus();
  `);
  const key = async (name, code) => {
    const event = { key: name, code: name, windowsVirtualKeyCode: code };
    // Chromium uses the Enter character event for implicit form submission.
    const character = name === 'Enter' ? { text: '\r', unmodifiedText: '\r' } : {};
    await cdp('Input.dispatchKeyEvent', { type: 'keyDown', ...event, ...character });
    await cdp('Input.dispatchKeyEvent', { type: 'keyUp', ...event });
  };
  const layout = async (language, width) => {
    await viewport(width, width < 600 ? 844 : 1000);
    await go(base + (language === 'ar' ? '/ar/' : '/') + '?lang=' + language);
    await until(formVisible, 'ready Worker form');
    const state = await evaluate(`({
      language: document.documentElement.lang,
      dir: document.documentElement.dir,
      fits: document.documentElement.scrollWidth <= document.documentElement.clientWidth,
      showcase: document.querySelector('.phone-screen img').currentSrc.includes('explore-v5.webp')
        && document.querySelector('.phone-screen img').naturalWidth > 0,
    })`);
    assert.deepEqual(state, { language, dir: language === 'ar' ? 'rtl' : 'ltr', fits: true, showcase: true });
  };

  await layout('en', 1440);
  await screenshot('worker-1440-en-ready');
  await enterEmail('not-an-email');
  await key('Enter', 13);
  await consumerStatus('errInvalidEmail');
  assert.equal((await localSubscriberRows()).length, 0);
  const addresses = [];
  let neutral;
  for (const [width, language] of [[1440, 'en'], [1440, 'ar'], [390, 'en'], [320, 'ar']]) {
    await layout(language, width);
    const email = `browser-qa-${width}-${language}@example.test`;
    addresses.push(email);
    await enterEmail(email);
    await key('Enter', 13);
    await consumerStatus('accepted');
    if(language==='en') neutral=await evaluate("document.querySelector('#hero-status').textContent");
    await screenshot(`worker-${width}-${language}-pending`);
    console.log('PASS Worker/D1 signup, keyboard submit, layout and retained showcase', width, language);
  }
  const fixtureEmail = addresses[0];
  await layout('en', 390);
  await enterEmail(fixtureEmail.toUpperCase());
  await activate('#hero-submit');
  await consumerStatus('accepted');
  assert.equal(await evaluate("document.querySelector('#hero-status').textContent"),neutral);
  assert.equal(await evaluate("document.querySelector('#hero-followup')"),null);
  await enterEmail(fixtureEmail);
  await activate('#hero-waitlist-form [data-waitlist-resend]');
  await consumerStatus('resendSuccess');
  let rows = await localSubscriberRows();
  assert.equal(rows.length, 4);
  for (const row of rows) {
    assert.equal(row.status, 'pending_confirmation');
    assert.equal(row.marketing_consent, 0);
    assert(row.consent_at > 0);
    assert(addresses.includes(row.normalized_email));
  }
  const subject = rows.find(row => row.normalized_email === fixtureEmail);
  assert(subject.confirmation_job_id);
  console.log('PASS normalized duplicate, confirmation resend and persisted consent');

  await cdp('Network.setBlockedURLs', { urls: [workerOrigin + '/api/waitlist/consumer'] });
  await enterEmail('browser-qa-offline@example.test');
  await activate('#hero-submit');
  await consumerStatus('errNetwork');
  assert(await evaluate("!document.querySelector('#hero-submit').disabled"));
  assert.equal((await localSubscriberRows()).length, 4);
  await cdp('Network.setBlockedURLs', { urls: [] });
  await activate('#hero-submit');
  await consumerStatus('accepted');
  assert.equal((await localSubscriberRows()).length, 5);
  console.log('PASS network failure preserves form and retry persists exactly one signup');

  await layout('en', 390);
  const slowAddress = 'browser-qa-slow@example.test';
  const emulateNetwork = (latency, downloadThroughput, uploadThroughput) => cdp('Network.emulateNetworkConditions', {
    offline: false, latency, downloadThroughput, uploadThroughput,
  });
  await emulateNetwork(1200, 125000, 64000);
  try {
    await enterEmail(slowAddress);
    await activate('#hero-submit');
    assert(await evaluate(`document.querySelector('#hero-submit').disabled
      && document.querySelector('#hero-waitlist-form [data-waitlist-resend]').disabled`));
    await key('Enter', 13);
    await consumerStatus('accepted');
  } finally {
    await emulateNetwork(0, -1, -1);
  }
  assert(await evaluate("!document.querySelector('#hero-submit').disabled"));
  assert.equal((await localSubscriberRows()).filter(row => row.normalized_email === slowAddress).length, 1);
  console.log('PASS slow connection shows a pending state and prevents repeat submission');

  const envFile = process.env.WEBSITE_QA_WORKER_ENV_FILE;
  if (!envFile || !envFile.includes('/dishcrave-browser-worker-') || !envFile.endsWith('/local.env')) {
    throw new Error('Browser QA needs its own isolated test environment.');
  }
  const secret = (await readFile(envFile, 'utf8')).match(/^TOKEN_SIGNING_SECRET=([a-f0-9]{64})$/m)?.[1];
  assert(secret, 'Expected a freshly generated local QA signing secret');
  for (const [page, language, previous, expected] of [
    ['confirm', 'ar', 'pending_confirmation', 'registered'],
    ['unsubscribe', 'en', 'registered', 'unsubscribed'],
  ]) {
    const token = await deriveEmailToken(secret, page, subject.confirmation_job_id);
    const pageUrl = base + '/' + page + '/?lang=' + language;
    await go(pageUrl + '#token=' + token, pageUrl);
    rows = await localSubscriberRows();
    assert.equal(rows.find(row => row.normalized_email === fixtureEmail)?.status, previous);
    assert(await evaluate("!document.querySelector('#token-action').hidden"));
    if (page === 'confirm') {
      const spacing = await evaluate(`(() => {
        const primary = document.querySelector('#token-action').getBoundingClientRect();
        const secondary = document.querySelector('#home-link').getBoundingClientRect();
        return Math.max(secondary.top - primary.bottom, primary.left - secondary.right,
          secondary.left - primary.right);
      })()`);
      assert(spacing >= 11, 'confirmation actions should have visible spacing in Arabic on mobile');
      assert.equal(await evaluate("document.querySelector('#token-consent').checked"), false);
      await activate('#token-consent');
    }
    await activate('#token-action');
    await until(() => evaluate("document.querySelector('#token-action').hidden"), 'successful token action');
    rows = await localSubscriberRows();
    assert.equal(rows.find(row => row.normalized_email === fixtureEmail)?.status, expected);
    assert.equal(rows.find(row => row.normalized_email === fixtureEmail)?.marketing_consent,
      page === 'confirm' ? 1 : 0);
    if(page==='confirm') {
      await activate('#hero-followup summary');
      await evaluate(`
        document.querySelector('#hero-first-name').value='Fixture';
        document.querySelector('#hero-platform').value='ios';
        document.querySelector('#hero-city').value='Cairo';
      `);
      await activate('#hero-followup-save');
      await until(()=>evaluate("document.querySelector('#profile-status').textContent.length>0"),'consumer profile saved');
      const consumer=(await localSubscriberRows()).find(row=>row.normalized_email===fixtureEmail);
      assert.equal(consumer.first_name,'Fixture');
      assert.equal(consumer.platform,'ios');
      assert.equal(consumer.city,'Cairo');
      assert(await evaluate("!document.querySelector('#post-confirm').hidden"));
    }
    await screenshot(`worker-${page}-${language}`);
    console.log('PASS D1 lifecycle and scrubbed token URL', page, language);
  }

  // Use a currently confirmed address to verify independent business enrollment.
  const second = addresses[1];
  const originalConsumer = rows.find(row=>row.normalized_email===second);
  const consumerUrl = base + '/confirm/?lang=en&type=consumer';
  await go(consumerUrl+'#token='+await deriveEmailToken(secret,'confirm',originalConsumer.confirmation_job_id),consumerUrl);
  await activate('#token-action');
  await until(()=>evaluate("document.querySelector('#token-feedback').dataset.state==='ok'"),'consumer confirmation');
  await viewport(320,800);
  await go(base+'/ar/?lang=ar&utm_source=whatsapp');
  await until(()=>evaluate("!document.querySelector('#biz-submit').disabled"),'ready business registration');
  await evaluate(`
    document.querySelector('#biz-email').value=${JSON.stringify(second)};
    document.querySelector('#biz-name').value='Fixture Cafe';
    document.querySelector('#biz-city').value='Alexandria';
  `);
  await activate('#biz-submit');
  await until(()=>evaluate("document.querySelector('#biz-status').dataset.messageKey==='accepted'"),'restaurant registration',30000);
  rows=await localSubscriberRows();
  const pair=rows.filter(row=>row.normalized_email===second);
  assert.equal(pair.length,2);
  const business=pair.find(row=>row.type==='business');
  assert.equal(business.status,'pending_confirmation');
  assert.equal(business.restaurant_name,'Fixture Cafe');
  assert.equal(business.city,'Alexandria');
  assert.equal(business.locale,'ar');
  assert.equal(business.contact_name,'');
  assert.equal(business.campaign,'whatsapp');
  assert.equal(pair.find(row=>row.type==='consumer').status,'registered');
  const restaurantUrl=base+'/confirm/?lang=ar&type=business';
  await go(restaurantUrl+'#token='+await deriveEmailToken(secret,'confirm',business.confirmation_job_id),restaurantUrl);
  await activate('#token-action');
  await until(()=>evaluate("document.querySelector('#token-feedback').dataset.state==='ok'"),'business confirmation');
  await activate('#hero-followup summary');
  await evaluate(`
    document.querySelector('#biz-contact').value='Fixture Representative';
    document.querySelector('#biz-role').value='owner';
  `);
  await activate('#hero-followup-save');
  await until(()=>evaluate("document.querySelector('#profile-status').textContent.length>0"),'business profile saved');
  rows=await localSubscriberRows();
  const updated=rows.filter(row=>row.normalized_email===second);
  assert.equal(updated.find(row=>row.type==='consumer').business_role,'');
  assert.equal(updated.find(row=>row.type==='business').business_role,'owner');
  assert.equal(updated.find(row=>row.type==='business').contact_name,'Fixture Representative');
  assert(updated.every(row=>row.status==='registered'&&row.marketing_consent===0));
  await screenshot('worker-320-ar-business');
  console.log('PASS D1 independently verified dual interests, role-scoped post-confirmation profiles, and attribution');

  const oldToken = await deriveEmailToken(secret, 'confirm', subject.confirmation_job_id);
  const confirmUrl = base + '/confirm/?lang=en';
  await go(confirmUrl + '#token=' + oldToken, confirmUrl);
  await activate('#token-action');
  await until(() => evaluate("document.querySelector('#token-feedback').dataset.state === 'inactive'"),
    'a consumed confirmation explains the opt-out');
  assert.equal(await evaluate("document.querySelector('#home-link').hash"), '#signup');
  rows = await localSubscriberRows();
  assert.equal(rows.find(row => row.normalized_email === fixtureEmail)?.status, 'unsubscribed');
  console.log('PASS the original confirmation explains the opt-out and offers rejoining');

  for (const path of ['/admin/waitlist.html', '/admin/firebase-config.json', '/README.md']) {
    assert.equal((await fetch(base + path)).status, 404);
  }
  console.log('PASS owner instructions and legacy administrative assets stay outside public Hosting');
}
