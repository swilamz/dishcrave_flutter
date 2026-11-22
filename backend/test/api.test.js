import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import { once } from 'node:events';
import test from 'node:test';
import { promisify } from 'node:util';
import EmbeddedPostgres from 'embedded-postgres';
import { createApp } from '../src/app.js';
import { testToken } from '../src/auth.js';

const exec = promisify(execFile);
process.env.NODE_ENV = 'test';
process.env.TEST_AUTH_SECRET = 'dishcrave-test-secret';
process.env.DATABASE_URL =
  'postgresql://dishcrave:dishcrave@127.0.0.1:54329/dishcrave';

const embedded = new EmbeddedPostgres({
  databaseDir: new URL('../.pgdata', import.meta.url).pathname,
  user: 'dishcrave',
  password: 'dishcrave',
  port: 54329,
  persistent: false,
});
await embedded.initialise();
await embedded.start();
await embedded.createDatabase('dishcrave');
await exec('npx', ['prisma', 'db', 'push', '--skip-generate'], {
  cwd: new URL('..', import.meta.url).pathname,
  env: process.env,
});

const { PrismaClient } = await import('@prisma/client');
const prisma = new PrismaClient();
const app = createApp({ prisma });

test('session, profile, role, and restaurant access', async (t) => {
  const server = app.listen(0);
  await once(server, 'listening');
  const { port } = server.address();
  const base = `http://127.0.0.1:${port}`;
  const uid = `test-${Date.now()}`;
  const auth = {
    authorization: `Bearer ${testToken({
      uid,
      email: `${uid}@example.com`,
      name: 'Test Guest',
    })}`,
    'content-type': 'application/json',
  };

  t.after(async () => {
    await prisma.user.deleteMany({ where: { firebaseUid: uid } });
    server.close();
    await prisma.$disconnect();
    await embedded.stop();
  });

  const first = await fetch(`${base}/v1/me`, { headers: auth });
  assert.equal(first.status, 200);
  const created = await first.json();
  assert.equal(created.user.firebaseUid, uid);
  assert.equal(created.user.profileComplete, false);

  const second = await fetch(`${base}/v1/session`, { method: 'POST', headers: auth });
  const again = await second.json();
  assert.equal(again.user.id, created.user.id);

  const reviewer = await fetch(`${base}/v1/restaurants`, {
    method: 'POST',
    headers: auth,
    body: JSON.stringify({ name: 'Should fail' }),
  });
  assert.equal(reviewer.status, 403);

  const saved = await fetch(`${base}/v1/me/profile`, {
    method: 'PUT',
    headers: auth,
    body: JSON.stringify({
      displayName: 'Test Guest',
      bio: 'Loves breakfast.',
      cuisines: ['Egyptian'],
      priceBand: 2,
      draft: { city: 'Cairo' },
    }),
  });
  assert.equal(saved.status, 200);
  assert.equal((await fetch(`${base}/v1/me/onboarding/complete`, {
    method: 'POST', headers: auth,
  })).status,400);

  const role = await fetch(`${base}/v1/me/onboarding`, {
    method: 'PUT',
    headers: auth,
    body: JSON.stringify({ kind: 'business', draft: { kind: 'business' } }),
  });
  assert.equal(role.status, 200);
  assert.equal((await role.json()).user.role, 'business');

  const done = await fetch(`${base}/v1/me/onboarding/complete`, {
    method: 'POST',
    headers: auth,
  });
  assert.equal(done.status, 200);
  assert.equal((await done.json()).user.profileComplete, true);

  const place = await fetch(`${base}/v1/restaurants`, {
    method: 'POST',
    headers: auth,
    body: JSON.stringify({
      name: 'Morning Table',
      category: 'Breakfast',
      city: 'Cairo',
    }),
  });
  assert.equal(place.status, 201);
  const createdPlace = await place.json();
  assert.equal(createdPlace.restaurant.verified, false);
  const restaurantId = createdPlace.restaurant.id;
  const listing=await (await fetch(`${base}/v1/restaurants`,{headers:auth})).json();
  assert.equal(listing.restaurants[0].id,restaurantId);
  assert.equal(listing.restaurants[0].ownerId,undefined);
  assert.equal(listing.restaurants[0].owner,undefined);

  const review = await fetch(`${base}/v1/restaurants/${restaurantId}/reviews`, {
    method: 'POST',
    headers: auth,
    body: JSON.stringify({ rating: 5, text: 'Excellent foul.' }),
  });
  assert.equal(review.status, 201);
  assert.equal((await review.json()).review.rating, 5);

  const missing = await fetch(`${base}/v1/me`, {
    headers: { authorization: 'Bearer nope' },
  });
  assert.equal(missing.status, 401);
});
