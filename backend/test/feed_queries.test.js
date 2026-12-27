import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { communityReads } from '../src/media/community_reads.js';
let admin, service;
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test, { after, before } from 'node:test';
import { assertFails, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  Timestamp, collection, doc, documentId, endBefore, getCountFromServer, getDocs, limit,
  limitToLast, orderBy, query, startAfter, where, writeBatch,
} from 'firebase/firestore';

const projectId = 'demo-dishcrave-feed-queries';
let env;

before(async () => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST, 'Use the local Firestore emulator.');
  env = await initializeTestEnvironment({
    projectId,
    firestore: { rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
  admin=initializeApp({projectId});
  service=communityReads(getFirestore(admin));
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async context => {
    const db = context.firestore();
    const batch = writeBatch(db);
    for (let i = 0; i < 107; i++) {
      const id = `post-${String(i).padStart(3, '0')}`;
      // Many documents share the exact timestamp at each page boundary.
      batch.set(doc(db, 'posts', id), {
        createdAt: new Timestamp(1000 + Math.floor(i / 8), 123000),
        authorUid: `user-${i % 34}`,
        authorRestaurantId: i % 10 === 0 || i === 104 ? 'writer-cafe' : null,
        businessRestaurantId: i % 4 === 0 ? 'tagged-cafe' : null,
      });
    }
    await batch.commit();
  });
});

after(async () => {
  await env?.cleanup();
  if(admin)await deleteApp(admin);
});

const page = (limit,params={}) => service.read('reader',{kind:'posts',limit,...params});
const cursor = row => [...row.data.createdAt,row.id];
const ids = result => result.docs.map(row => row.id);
const client = () => env.authenticatedContext('reader').firestore();

test('Home reads 13 initial documents instead of 50 in the same emulator corpus', async t => {
  const db = client();
  const baseline = await getFirestore(admin).collection('posts').orderBy('createdAt','desc').limit(50).get();
  await assertFails(getDocs(query(collection(db,'posts'),limit(13))));
  const first=await page(13);
  assert.equal(baseline.size, 50);
  assert.equal(first.docs.length, 13);
  assert.deepEqual(ids(first).slice(0, 12), ids(baseline).slice(0, 12));
  t.diagnostic(`initial post documents returned: ${baseline.size} before, ${first.docs.length} after (12 displayed, one lookahead)`);
  await assertFails(getDocs(query(collection(env.unauthenticatedContext().firestore(),'posts'), limit(13))));
});

test('two-field cursor traverses tied Home rows and reverses to the closest newer rows', async () => {
  const result = [];
  let previous;
  while (true) {
    const batch = await page(13,previous?{cursor:cursor(previous)}:{});
    result.push(...batch.docs);
    if (batch.docs.length < 13) break;
    previous = batch.docs.at(-1);
  }
  assert.equal(result.length, 107);
  assert.equal(new Set(result.map(row => row.id)).size, 107);
  assert.equal(result[0].id, 'post-106');
  assert.equal(result.at(-1).id, 'post-000');
  const newer = await page(13,{newer:true,cursor:cursor(result[31])});
  assert.deepEqual(ids(newer).reverse(), result.slice(18, 31).map(row => row.id));
});

test('Following sources retain independent author and restaurant boundaries', async () => {
  const groups = [
    {field:'authorUid',values:Array.from({length:30},(_,i)=>'user-'+i)},
    {field:'authorUid',values:['user-31','user-33']},
    {field:'authorRestaurantId',values:['writer-cafe']},
    {field:'businessRestaurantId',values:['tagged-cafe']},
  ];
  const results = await Promise.all(groups.map(async ordered => {
    const first=await page(4,ordered);
    assert.equal(first.docs.length,4);
    const next=await page(4,{...ordered,cursor:cursor(first.docs.at(-1))});
    assert.equal(new Set([...ids(first), ...ids(next)]).size, first.docs.length + next.docs.length);
    return [...ids(first), ...ids(next)];
  }));
  assert.equal(results.length, 4);
  assert.ok(results[2].some(id => results[3].includes(id)));
  assert.ok(results[0].some(id => results[2].includes(id)));
});

test('restaurant story equality queries page in both directions across tied dates', async () => {
  const db = client();
  for (const [field, restaurantId] of [
    ['authorRestaurantId', 'writer-cafe'],
    ['businessRestaurantId', 'tagged-cafe'],
  ]) {
    const filter={field,values:[restaurantId]};
    const first=await page(6,filter);
    const second=await page(6,{...filter,cursor:cursor(first.docs.at(-1))});
    assert.ok(second.docs.length>0);
    assert.equal(new Set([...ids(first),...ids(second)]).size,first.docs.length+second.docs.length);
    const back=await page(6,{...filter,newer:true,cursor:cursor(second.docs[0])});
    assert.deepEqual(ids(back).reverse(),ids(first));
    const watched=await page(6,{ids:ids(second)});
    assert.deepEqual(ids(watched).sort(), ids(second).sort());
  }
});

test('composite configurations cover the Following cursor directions', async () => {
  const { indexes } = JSON.parse(await readFile(new URL('../../firestore.indexes.json', import.meta.url), 'utf8'));
  for (const field of ['authorUid', 'authorRestaurantId', 'businessRestaurantId']) {
    for (const order of ['ASCENDING', 'DESCENDING']) {
      assert.ok(indexes.some(index =>
        index.collectionGroup === 'posts' &&
        index.queryScope === 'COLLECTION' &&
        index.fields[0]?.fieldPath === field &&
        index.fields[1]?.fieldPath === 'createdAt' &&
        index.fields[1]?.order === order
      ), `missing ${field} + ${order} timestamp index`);
    }
  }
});

test('personal profile counts exclude verified restaurant authorship', async () => {
  const authored = getFirestore(admin).collection('posts').where('authorUid','==','user-2');
  assert.equal((await service.read('reader',{kind:'personalCount',parent:'user-2'})).count,2);
  const [all, branded] = await Promise.all([
    authored.count().get(),
    authored.where('authorRestaurantId','>','').count().get(),
  ]);
  assert.equal(all.data().count, 4);
  assert.equal(branded.data().count, 2);
  assert.equal(all.data().count - branded.data().count, 2);
});
