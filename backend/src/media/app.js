import express from 'express';
import { rateLimit } from 'express-rate-limit';
import { randomUUID, createHash } from 'node:crypto';
import { createWriteStream } from 'node:fs';
import { rm, open, chmod } from 'node:fs/promises';
import { Transform } from 'node:stream';
import { pipeline } from 'node:stream/promises';
import path from 'node:path';
import { z } from 'zod';
import { MediaError, validId } from './config.js';
import { resumeOwnerEmails } from './verification_emails.js';
import { businessSchema, businessDraftSchema } from './social.js';
import { processMedia } from './processing.js';
import { createMenuScanner } from './menu_scanner.js';
import { isRetainedBusinessMedia, postReferencesMedia } from './account_closure_media.js';
import {
  canManageRestaurant,
  isDiscoverableRestaurant,
  optionalBusinessActor,
  restaurantMediaIds,
  restaurantMediaSchema,
} from './business_identity.js';
const route = (fn, { allowClosing = false } = {}) => (req, res, next) => {
  const accounts = req.app.locals.accountClosure;
  const uid = allowClosing ? null : req.user?.uid;
  const finish = uid && accounts ? accounts.begin(uid) : null;
  return Promise.resolve().then(async () => {
    if (finish) await accounts.assertActive(uid);
    await fn(req, res);
  }).catch(next).finally(() => finish?.());
};
const mediaMetadata = ({ width, height, durationMs }) => ({
  ...(width > 0 && height > 0 ? { width, height } : {}),
  ...(durationMs > 0 ? { durationMs } : {}),
});
const publishSchema = z.object({
  caption: z.string().trim().min(1).max(2201), category: z.string().min(1).max(50),
  location: z.string().max(100).default(''), restaurantId: z.number().int().min(0).max(1000000).nullable().default(null),
  businessRestaurantId:z.string().regex(/^[A-Za-z0-9_-]{1,128}$/).nullable().default(null),
  businessMenuItemId:z.string().regex(/^[A-Za-z0-9_-]{1,128}$/).nullable().default(null),
  authorRestaurantId:optionalBusinessActor,
  mediaIds: z.array(z.string().uuid()).min(1).max(6),
}).strict();
export function createMediaApp({ config, storage, services, processor = processMedia, menuProvider }) {
  const app = express();
  const menuScanner=createMenuScanner({storage,services,provider:menuProvider});
  app.locals.menuScanner=menuScanner;
  if (services.accountClosure) {
    const pending = new Map();
    app.locals.accountClosure = {
      assertActive: services.accountClosure.assertActive,
      inFlight: uid => pending.has(uid),
      begin(uid) {
        pending.set(uid, (pending.get(uid) ?? 0) + 1);
        return () => {
          const remaining = pending.get(uid) - 1;
          if (remaining) pending.set(uid, remaining);
          else pending.delete(uid);
        };
      },
    };
  }
  app.disable('x-powered-by');
  // Trust only the loopback origin proxy. Firebase UID verification remains mandatory.
  if (config.trustLoopbackProxy) app.set('trust proxy', 'loopback');
  app.use((req, res, next) => {
    res.set({ 'X-Content-Type-Options': 'nosniff', 'Cache-Control': 'private, no-store' }); next();
  });
  app.get('/health', (_req, res) => res.json({ ok: true, service: 'dishcrave-local-media' }));
  app.use('/v1', rateLimit({ windowMs: 60000, limit: 240, standardHeaders: 'draft-8', legacyHeaders: false }));
  if (config.publicDiscoveryEnabled && services.publicDiscovery) {
    const limit = rateLimit({ windowMs: 60000, limit: 30, standardHeaders: 'draft-8', legacyHeaders: false });
    app.get('/v1/discovery/restaurants', limit, route(async (req, res) => {
      res.json(await services.publicDiscovery.page(req.query));
    }));
    app.get('/v1/discovery/restaurants/:id', limit, route(async (req, res) => {
      res.json(await services.publicDiscovery.detail(req.params.id));
    }));
  }
  app.post('/v1/safety/account-closure/status', rateLimit({
    windowMs: 60000, limit: 24, standardHeaders: 'draft-8', legacyHeaders: false,
  }), express.json({ limit: '1kb' }), route(async (req, res) => {
    if (!services.accountClosure) throw new MediaError(503, 'Account closure is unavailable.', 'closure_disabled');
    res.json(await services.accountClosure.status(req.body));
  }));
  app.use('/v1', (req, res, next) => {
    const header = req.get('authorization') || '';
    if (!header.startsWith('Bearer ') || header.length > 8192) return next(new MediaError(401, 'Sign in to access media.', 'missing_bearer'));
    services.verify(header.slice(7)).then(user => {
      if (!user?.uid) throw new MediaError(401, 'Invalid identity.', 'invalid_identity');
      req.user = user; next();
    }).catch(next);
  });
  app.use('/v1', rateLimit({ windowMs: 60000, limit: 120, keyGenerator: req => req.user.uid, standardHeaders: 'draft-8', legacyHeaders: false }));
  const locked = new Set(); const avatarLocks = new Set(); let uploading = 0;
  const withPost = async (uid, post, action) => {
    if (!validId(post)) throw new MediaError(400, 'Invalid post ID.');
    const key = post;
    if (locked.has(key)) throw new MediaError(409, 'This post is busy. Retry shortly.');
    locked.add(key);
    try { return await action(); } finally { locked.delete(key); }
  };
  app.post('/v1/media/upload', route(async (req, res) => {
    if (uploading >= config.concurrency) throw new MediaError(429, 'Uploads are busy. Please retry shortly.');
    uploading++;
    let reply, status = 201;
    try { await withPost(req.user.uid, req.query.postId, async () => {
      const post = req.query.postId, slot = Number(req.query.slot);
      await services.assertPostWritable?.(post);
      if (!Number.isInteger(slot) || slot < 0 || slot >= config.attachments) throw new MediaError(400, 'A post supports up to six attachments.');
      if (req.get('content-type') !== 'application/octet-stream') throw new MediaError(415, 'Send the file as application/octet-stream.');
      const size = Number(req.get('content-length'));
      if (!Number.isSafeInteger(size) || size <= 0) throw new MediaError(411, 'A nonempty file and Content-Length are required.');
      if (size > config.videoBytes) throw new MediaError(413, 'File exceeds the upload limit.');
      await storage.capacity();
      const previous = storage.forPost(req.user.uid, post).find(m => m.slot === slot);
      if (previous && !['ready','publishing','published',...(post.startsWith('menuscan-')?['menu-source']:[])].includes(previous.state)) throw new MediaError(409, 'This attachment cannot be replaced. Retry publishing instead.');
      const id = randomUUID(), tmp = path.join(config.root, 'temporary', id);
      let count = 0; const hash = createHash('sha256');
      const abort = new AbortController();
      const timer = setTimeout(() => abort.abort(), config.timeout);
      let inserted = false;
      try {
        await pipeline(req, new Transform({ transform(chunk, _encoding, callback) {
          count += chunk.length;
          if (count > size || count > config.videoBytes) return callback(new MediaError(413, 'File exceeds the upload limit.'));
          hash.update(chunk); callback(null, chunk);
        } }), createWriteStream(tmp, { flags: 'wx', mode: 0o600 }), { signal: abort.signal });
        if (count !== size) throw new MediaError(400, 'Upload was incomplete. Retry with the same draft.');
        const digest = hash.digest('hex');
        if (previous) {
          const current = storage.get(previous.id);
          if (current) {
            if (!['ready','publishing','published',...(post.startsWith('menuscan-')?['menu-source']:[])].includes(current.state)) throw new MediaError(409, 'This attachment is being removed. Retry uploading shortly.');
            if (current.digest !== digest) throw new MediaError(409, 'Attachment changed. Start a new draft or remove the previous upload.');
            reply = { mediaId: current.id, mediaType: current.type, ...mediaMetadata(current), storageProvider: 'local', displayOrder: slot }; status = 200; return;
          }
        }
        if (await services.getPost(post)) throw new MediaError(409, 'This post is already published.');
        storage.db.prepare('INSERT INTO media(id,uid,post,slot,state,created) VALUES(?,?,?,?,?,?)').run(id, req.user.uid, post, slot, 'uploading', Date.now()); inserted = true;
        const result = await processor(tmp, storage.file(id), storage.file(id, true), post.startsWith('menuscan-')?{...config,menuPage:true}:config);
        for (const target of [storage.file(id), storage.file(id, true)]) {
          await chmod(target, 0o600);
          const handle = await open(target, 'r');
          try { await handle.sync(); } finally { await handle.close(); }
        }
        storage.db.prepare("UPDATE media SET state='ready', type=?, mime=?, bytes=?, digest=?, width=?, height=?, durationMs=? WHERE id=?").run(result.type, result.mime, result.bytes, digest, result.width ?? null, result.height ?? null, result.durationMs ?? null, id);
        reply = { mediaId: id, mediaType: result.type, ...mediaMetadata(result), storageProvider: 'local', displayOrder: slot };
      } catch (e) { if (inserted) await storage.remove({ id }); throw e; }
      finally { clearTimeout(timer); await rm(tmp, { force: true }); }
    }); res.status(status).json(reply); } finally { uploading--; }
  }));
  app.use('/v1/business/restaurants/:id/menu',express.json({limit:'768kb'}));
  app.use(express.json({ limit: '32kb' }));
  app.post('/v1/community/search', rateLimit({
    windowMs:60000, limit:60, keyGenerator:req=>req.user.uid,
    standardHeaders:'draft-8', legacyHeaders:false,
  }), route(async(req,res)=>{
    res.set('Cache-Control','private, no-store').json(await services.search.read(req.user.uid,req.body));
  }));
  app.post('/v1/community/read', route(async(req,res)=>{
    res.set('Cache-Control','private, no-store').json(await services.community.read(req.user.uid,req.body));
  }));
  app.post('/v1/community/watch', route(async(req,res)=>{
    services.community.watch(req.user.uid,req.body,res);
  }));
  app.post('/v1/profile/availability', route(async (req, res) => {
    res.json(await services.profileHandles.available(req.user.uid, req.body?.handle));
  }));
  app.put('/v1/profile', route(async (req, res) => {
    res.json(await services.profileHandles.save(req.user.uid, req.body));
  }));
  app.post('/v1/passport/history', route(async (req, res) => {
    res.json(await services.passport.history(req.user.uid, req.body));
  }));
  app.post('/v1/passport/venues', route(async (req, res) => {
    res.json(await services.passport.venues(req.body));
  }));
  app.put('/v1/passport/visits', rateLimit({windowMs:60000, limit:20, keyGenerator:req=>req.user.uid}),
    route(async (req, res) => {
      res.json(await services.passport.stamp(req.user.uid, req.body));
    }));
  const tasteLimit = () => rateLimit({ windowMs: 60000, limit: 12,
    keyGenerator: req => req.user.uid, standardHeaders: 'draft-8', legacyHeaders: false });
  app.get('/v1/dish-pick', tasteLimit(), route(async (req, res) => {
    res.json(await services.dishPick.load(req.user.uid, req.query.after));
  }));
  app.put('/v1/dish-pick/saved', route(async (req, res) => {
    res.json(await services.dishPick.save(req.user.uid, req.body));
  }));
  app.get('/v1/taste/preferences', route(async (req, res) => {
    res.json(await services.taste.preferences(req.user.uid));
  }));
  app.put('/v1/taste/preferences', route(async (req, res) => {
    res.json(await services.taste.preferences(req.user.uid, req.body));
  }));
  app.get('/v1/taste/matches', tasteLimit(), route(async (req, res) => {
    res.json(await services.taste.matches(req.user.uid, req.query.target));
  }));
  app.get('/v1/safety/account-closure', route(async (req, res) => {
    if (!config.accountClosureEnabled || config.accountClosureAcceptRequests === false || !services.accountClosure) {
      throw new MediaError(503, 'Account closure is unavailable.', 'closure_disabled');
    }
    res.json(await services.accountClosure.preview(req.user));
  }, { allowClosing: true }));
  app.post('/v1/safety/account-closure', rateLimit({
    windowMs: 60000, limit: 8, keyGenerator: req => req.user.uid,
    standardHeaders: 'draft-8', legacyHeaders: false,
  }), route(async (req, res) => {
    if (!config.accountClosureEnabled || config.accountClosureAcceptRequests === false || !services.accountClosure) {
      throw new MediaError(503, 'Account closure is unavailable.', 'closure_disabled');
    }
    res.status(202).json(await services.accountClosure.request(req.user, req.body));
    app.locals.wakeAccountClosure?.();
  }, { allowClosing: true }));
  app.post('/v1/safety/reports', rateLimit({
    windowMs: 60000, limit: 20, keyGenerator: req => req.user.uid,
    standardHeaders: 'draft-8', legacyHeaders: false,
    message: { error: 'Try again in a moment.', errorCode: 'report_throttled' },
  }), route(async (req, res) => {
    res.json(await services.moderationReports.submit(req.user.uid, req.body));
  }));
  app.put('/v1/safety/blocks/:target', route(async (req, res) => {
    res.json(await services.blocks.set(req.user.uid, req.params.target, req.body));
  }));
  app.post('/v1/safety/moderation/query', route(async (req, res) => {
    res.json(await services.moderationCases.search(req.user, req.body));
  }));
  app.get('/v1/safety/moderation/cases/:id', route(async (req, res) => {
    res.json(await services.moderationCases.detail(req.user, req.params.id));
  }));
  app.post('/v1/safety/moderation/cases/:id/decision', route(async (req, res) => {
    res.json(await services.moderationCases.decide(req.user, req.params.id, req.body));
  }));
  app.get('/v1/safety/moderation/cases/:id/thumbnails/:mediaId', route(async (req, res) => {
    const postId = await services.moderationCases.evidencePost(req.user, req.params.id, req.params.mediaId);
    const media = storage.get(req.params.mediaId);
    if (!media || media.post !== postId || !['publishing', 'published'].includes(media.state)) {
      throw new MediaError(404, 'This evidence is unavailable.');
    }
    res.type('image/jpeg');
    res.sendFile(storage.file(media.id, true), { cacheControl: false }, error => {
      if (error && !res.headersSent) res.status(error.statusCode || 404).json({ error: 'This evidence is unavailable.' });
    });
  }));
  app.post('/v1/social/notifications/read',route(async(req,res)=>{
    if(req.body.all===true)return res.json(await services.social.readAllNotifications(req.user.uid));
    await services.social.readNotifications(req.user.uid,req.body.ids);res.json({saved:true});
  }));
  app.put('/v1/social/follow/:type/:target', route(async(req,res)=>{
    res.json(await services.social.follow(req.user.uid,req.params.type,req.params.target,req.body.selected,req.body.actorRestaurantId));
  }));
  app.post('/v1/business/application', route(async(req,res)=>{
    const parsed=(req.body.submit===true?businessSchema:businessDraftSchema).safeParse(req.body.data);
    if(!parsed.success)throw new MediaError(400,'Check your business details.');
    const data=parsed.data;
    const ids=[data?.logoId,data?.coverId,...(data?.menuIds||[])].filter(Boolean);
    if(ids.some(id=>{const m=storage.get(id);return !m||m.uid!==req.user.uid||m.type!=='image'||!['ready','business','avatar'].includes(m.state);}))
      throw new MediaError(403,'Upload restaurant images from this account first.');
    // Pin before the Firestore transaction: uncertain responses must not expire media.
    for(const id of ids) storage.db.prepare("UPDATE media SET state='business' WHERE id=? AND state!='avatar'").run(id);
    res.json(await services.social.application(req.user.uid,data,req.body.submit===true));
  }));
  app.post('/v1/business/claim', route(async(req,res)=>{
    res.json(await services.social.claimRestaurant(req.user.uid,req.body));
  }));
  app.post('/v1/business/applications/:id/decision', route(async(req,res)=>{
    await services.social.decide(req.user,req.params.id,req.body.status,{publicReason:req.body.publicReason??req.body.note??'',internalNotes:req.body.internalNotes??'',...(req.body.expectedRevision?{expectedRevision:req.body.expectedRevision}:{})});res.json({saved:true});
  }));
  app.post('/v1/business/email/resolve',route(async(req,res)=>{
    res.json(await resumeOwnerEmails(services.social.db,req.user.uid,services.resolveUser));
  }));
  app.patch('/v1/business/restaurants/:id', route(async(req,res)=>{
    const result=await services.social.editRestaurant(req.user.uid,req.params.id,req.body);
    res.json({saved:true,...result});
  }));
  app.post('/v1/business/restaurants/:id/rename-decision',route(async(req,res)=>{
    res.json(await services.social.decideRename(req.user,req.params.id,req.body));
  }));
  app.put('/v1/business/restaurants/:id/save',route(async(req,res)=>{
    await services.social.saveRestaurant(req.user.uid,req.params.id,req.body.selected);res.json({saved:req.body.selected});
  }));
  app.get('/v1/me/restaurant-collections', route(async (req, res) => {
    res.json(await services.restaurantCollections.list(req.user.uid, req.query));
  }));
  app.post('/v1/me/restaurant-collections', route(async (req, res) => {
    res.json(await services.restaurantCollections.create(req.user.uid, req.body));
  }));
  app.get('/v1/me/restaurant-collections/:id', route(async (req, res) => {
    res.json(await services.restaurantCollections.read(req.user.uid, req.params.id));
  }));
  app.patch('/v1/me/restaurant-collections/:id', route(async (req, res) => {
    res.json(await services.restaurantCollections.edit(req.user.uid, req.params.id, req.body));
  }));
  app.delete('/v1/me/restaurant-collections/:id', route(async (req, res) => {
    res.json(await services.restaurantCollections.remove(req.user.uid, req.params.id, req.body));
  }));
  app.post('/v1/business/restaurants/:id/reviews',route(async(req,res)=>{
    await services.social.review(req.user.uid,req.params.id,req.body);res.json({saved:true});
  }));
  app.delete('/v1/business/restaurants/:id/reviews', route(async (req, res) => {
    await services.social.deleteReview(req.user.uid, req.params.id);
    res.json({ deleted: true });
  }));
  app.get('/v1/business/restaurants/:id/review-summary', route(async (req, res) => {
    res.json(await services.reviewSummary(req.params.id));
  }));
  app.get('/v1/business/restaurants/:id/items/:itemId/review-summary', route(async (req, res) => {
    res.json(await services.reviewSummary(req.params.id, req.params.itemId));
  }));
  app.put('/v1/business/restaurants/:id/items/:itemId/review',route(async(req,res)=>{
    res.json(await services.itemReview(req.user.uid,req.params.id,req.params.itemId,req.body));
  }));
  app.delete('/v1/business/restaurants/:id/items/:itemId/review',route(async(req,res)=>{
    res.json(await services.itemReview(req.user.uid,req.params.id,req.params.itemId,req.body,true));
  }));
  app.put('/v1/business/restaurants/:id/menu',route(async(req,res)=>{
    for(const item of Array.isArray(req.body.items)?req.body.items:[]){
      if(item.sourceMediaId&&!storage.db.prepare('SELECT 1 FROM menu_scan_sources WHERE media_id=? AND rid=?').get(item.sourceMediaId,req.params.id))throw new MediaError(403,'Use source pages scanned for this restaurant.');
    }
    res.json(await services.social.restaurantMenu(req.user.uid,req.params.id,req.body,req.user.admin===true));
  }));
  app.post('/v1/business/restaurants/:id/menu/scan',route(async(req,res)=>{
    res.json(await menuScanner.scan(req.user,req.params.id,req.body));
  }));
  app.put('/v1/business/restaurants/:id/media',route(async(req,res)=>{
    const media=restaurantMediaSchema.parse(req.body);
    await services.social.restaurantMedia(req.user.uid,req.params.id,media,current=>{
      const existing=new Set(restaurantMediaIds(current));
      const added=restaurantMediaIds(media).filter(id=>!existing.has(id));
      if(added.some(id=>{
        const m=storage.get(id);
        return !m||m.uid!==req.user.uid||m.type!=='image'||!['ready','business','avatar'].includes(m.state);
      }))throw new MediaError(403,'Use images uploaded by this account.');
      // Keep newly referenced media through an uncertain transaction response.
      for(const id of added)storage.db.prepare("UPDATE media SET state='business' WHERE id=? AND state!='avatar'").run(id);
    });
    res.json({saved:true});
  }));
  app.post('/v1/business/restaurants/:id/metrics', route(async(req,res)=>{
    await services.social.metric(req.user.uid,req.params.id,req.body.kind);res.json({saved:true});
  }));
  app.put('/v1/posts/:id/like',route(async(req,res)=>{
    res.json(await services.engagement.like(req.user.uid,req.params.id,req.body));
  }));
  app.put('/v1/posts/:id/comments/:commentId',route(async(req,res)=>{
    res.json(await services.engagement.comment(req.user.uid,req.params.id,req.params.commentId,req.body));
  }));
  app.patch('/v1/posts/:id/comments/:commentId',route(async(req,res)=>{
    await services.engagement.editComment(req.user.uid,req.params.id,req.params.commentId,req.body);
    res.json({ok:true});
  }));
  app.delete('/v1/posts/:id/comments/:commentId',route(async(req,res)=>{
    await services.engagement.deleteComment(req.user.uid,req.params.id,req.params.commentId);
    res.sendStatus(204);
  }));
  app.post('/v1/posts/:postId/publish', route(async (req, res) => {
    await withPost(req.user.uid, req.params.postId, async () => {
      const parsed = publishSchema.safeParse(req.body);
      if (!parsed.success) throw new MediaError(400, 'Check the caption, category and media selection.');
      const { mediaIds, ...metadata } = parsed.data;
      if (new Set(mediaIds).size !== mediaIds.length) throw new MediaError(400, 'Duplicate media references.');
      const rows = mediaIds.map(id => storage.get(id));
      if (rows.some(m => !m || m.uid !== req.user.uid || m.post !== req.params.postId || !['ready','publishing','published'].includes(m.state))) throw new MediaError(403, 'All attachments must be completed uploads owned by this author.', 'story_media_unavailable');
      const media = rows.map((m, i) => ({ mediaId: m.id, mediaType: m.type, ...mediaMetadata(m), storageProvider: 'local', mediaKey: m.id, displayOrder: i }));
      // Null explicitly pins personal authorship, but older clients omitted it
      // for the same personal post. Keep their existing retry key compatible.
      const { authorRestaurantId, ...personalMetadata } = metadata;
      const publishKey = createHash('sha256').update(JSON.stringify({
        ...(authorRestaurantId == null ? personalMetadata : metadata), mediaIds,
      })).digest('hex');
      // Pin before the remote write. Never clean these on an uncertain response.
      storage.db.exec('BEGIN IMMEDIATE');
      try { for (const m of rows) storage.db.prepare("UPDATE media SET state='publishing' WHERE id=?").run(m.id); storage.db.exec('COMMIT'); }
      catch (e) { storage.db.exec('ROLLBACK'); throw e; }
      try {
        await services.publish(req.params.postId, { ...metadata, media, authorUid: req.user.uid, publishKey, kind: 'post' });
      } catch(error) {
        if(error instanceof MediaError && error.status<500) {
          for(const row of rows)storage.db.prepare("UPDATE media SET state=? WHERE id=? AND state='publishing'").run(row.state,row.id);
        }
        throw error;
      }
      for (const m of rows) storage.db.prepare("UPDATE media SET state='published' WHERE id=?").run(m.id);
      res.json({ postId: req.params.postId, published: true });
    });
  }));
  app.get('/v1/profiles/:uid', route(async(req,res)=>res.json(await services.publicProfile(req.params.uid, req.user.uid))));
  app.patch('/v1/posts/:postId', route(async (req,res) => {
    const schema = publishSchema.omit({mediaIds:true,authorRestaurantId:true}).extend({
      expectedRevision:z.number().int().min(0),
      restaurantId: publishSchema.shape.restaurantId.removeDefault().optional(),
      businessRestaurantId: publishSchema.shape.businessRestaurantId.removeDefault().optional(),
      businessMenuItemId: publishSchema.shape.businessMenuItemId.removeDefault().optional(),
    });
    const parsed = schema.safeParse(req.body);
    if(!parsed.success) throw new MediaError(400,'Check the caption and category.');
    await withPost(req.user.uid,req.params.postId,()=>services.editPost(req.params.postId,req.user.uid,parsed.data));
    res.json({updated:true});
  }));
  app.post('/v1/profile/avatar', route(async (req,res) => {
    const uid = req.user.uid;
    const id = req.body?.mediaId;
    if (typeof id !== 'string') throw new MediaError(400,'Choose a profile image.');
    if(avatarLocks.has(uid)) throw new MediaError(409,'Your profile photo is being saved. Retry shortly.');
    avatarLocks.add(uid);
    try {
      const m = storage.get(id);
      if (!m || m.uid !== uid || m.type !== 'image' || !m.post.startsWith('avatar-') || !['ready','avatar'].includes(m.state)) throw new MediaError(403,'Choose an image uploaded by this account.');
      await withPost(uid,m.post,async()=>{
        // Pin before Firestore write; retry is safe if the network response is lost.
        storage.db.prepare("UPDATE media SET state='avatar' WHERE id=?").run(m.id);
        await services.setAvatar(uid,m.id);
      });
      res.json({mediaId:m.id});
    } finally { avatarLocks.delete(uid); }
  }));
  async function businessMediaInUse(uid, mediaId, includeDraft = false) {
    const db=services.social?.db;
    if(!db)return false;
    const original=(await db.doc(`restaurants/${uid}`).get()).data();
    const publicReference=record=>isDiscoverableRestaurant(record)&&restaurantMediaIds(record).includes(mediaId);
    if((includeDraft||isDiscoverableRestaurant(original))&&restaurantMediaIds(original).includes(mediaId))return true;
    const application=(await db.doc(`businessApplications/${uid}`).get()).data();
    if(includeDraft && restaurantMediaIds(application).includes(mediaId))return true;
    if(application?.status==='approved' && application.claimRestaurantId){
      const claimed=(await db.doc(`restaurants/${application.claimRestaurantId}`).get()).data();
      if((includeDraft||isDiscoverableRestaurant(claimed))&&restaurantMediaIds(claimed).includes(mediaId))return true;
    }
    // A media uploader's account and application do not define its restaurant.
    // A subsequent approved manager can replace one slot without orphaning the
    // other published images, and a former manager's avatar cannot be deleted
    // while it is still used as a restaurant logo.
    if(!db.collection)return false;
    const matches=await Promise.all(['logoId','coverId','menuIds','photoIds'].map(field=>
      db.collection('restaurants').where(field,field.endsWith('Ids')?'array-contains':'==',mediaId).get()
    ));
    return matches.some(snapshot=>snapshot.docs.some(doc=>includeDraft||publicReference(doc.data())));
  }
  async function authorized(req) {
    const m = storage.get(req.params.mediaId);
    if (!m) throw new MediaError(404, 'Media not found.');
    if(m.state==='menu-source'){
      const sources=storage.db.prepare('SELECT rid FROM menu_scan_sources WHERE media_id=?').all(m.id);
      for(const source of sources){
        const r=await services.social.db.doc(`restaurants/${source.rid}`).get();
        if(canManageRestaurant(r.data(),req.user.uid)||req.user.admin===true)return m;
      }
      throw new MediaError(404,'Media is not available.');
    }
    if(['business','avatar'].includes(m.state) && m.uid===req.user.uid)return m;
    if (m.state === 'avatar' && await (services.getPublicAvatar ?? services.getAvatar)(m.uid, req.user.uid) === m.id) return m;
    if(['business','avatar'].includes(m.state) && await businessMediaInUse(m.uid,m.id))return m;
    if (m.state === 'ready' && m.uid === req.user.uid) return m;
    if (['published','publishing'].includes(m.state)) {
      const post = await services.getPost(m.post, req.user.uid);
      if (postReferencesMedia(post, m.id) && (post.authorUid === m.uid ||
          (post.authorRestaurantId && (isRetainedBusinessMedia(m) || !post.authorUid)))) return m;
    }
    throw new MediaError(404, 'Media is not available.');
  }
  for (const suffix of ['', '/thumbnail']) app.get(`/v1/media/:mediaId${suffix}`, route(async (req, res) => {
    const m = await authorized(req);
    res.type(suffix ? 'image/jpeg' : m.mime);
    // Express sendFile handles range, conditional requests and streaming.
    res.sendFile(storage.file(m.id, !!suffix), { cacheControl: false, acceptRanges: true }, err => {
      if (err && !res.headersSent) res.status(err.statusCode || 404).json({ error: 'Media unavailable.' });
    });
  }));
  app.delete('/v1/media/:mediaId', route(async (req, res) => {
    const m = storage.get(req.params.mediaId);
    if (!m) return res.sendStatus(204);
    if (m.uid !== req.user.uid) throw new MediaError(403, 'Only the uploader can delete this media.');
    if(m.state==='avatar'&&services.social?.db){
      if(await businessMediaInUse(m.uid,m.id,true))throw new MediaError(409,'This image is still used by your restaurant.');
    }
    await withPost(m.uid, m.post, async () => {
      if ((m.state === 'avatar' ? await services.getAvatar(m.uid) === m.id : !['ready','uploading'].includes(m.state)) || await services.getPost(m.post)) throw new MediaError(409, 'Delete the published post before deleting its attachments.');
      await storage.remove(m);
    }); res.sendStatus(204);
  }));
  app.delete('/v1/posts/:postId', route(async (req, res) => {
    await withPost(req.user.uid, req.params.postId, async () => {
      const post=await services.getPost(req.params.postId);
      const uploader=post?.authorUid??req.user.uid;
      if (storage.forPost(uploader, req.params.postId).some(m => ['avatar','menu-source','business'].includes(m.state))) throw new MediaError(409, 'Profile photos and menu sources are not posts.');
      const deleted=await services.deletePost(req.params.postId, req.user.uid);
      const media = new Map(storage.forPost(deleted?.authorUid ?? uploader, req.params.postId).map(row => [row.id, row]));
      for (const { mediaId } of deleted?.media ?? []) {
        const row = storage.get(mediaId);
        if (row?.post === req.params.postId && ['published','publishing'].includes(row.state)) media.set(row.id, row);
      }
      for (const row of media.values()) await storage.remove(row);
    }); res.sendStatus(204);
  }));
  app.use((err, _req, res, _next) => {
    if (res.headersSent) return res.end();
    if (err.type === 'entity.parse.failed' && err.status === 400) {
      return res.status(400).json({error:'Malformed JSON request.',errorCode:'invalid_json'});
    }
    const status = err instanceof MediaError ? err.status : err instanceof z.ZodError ? 400 : err.type === 'entity.too.large' ? 413 : 503;
    const rawCode = err instanceof MediaError && err.errorCode ? err.errorCode : (typeof err?.code === 'string' || typeof err?.code === 'number' ? String(err.code) : '');
    const code = /^[a-z0-9_/-]{1,48}$/i.test(rawCode) ? rawCode : undefined;
    // Authentication runs before Express selects a route. Classify media
    // failures without logging a URL, token, byte offsets or account ID.
    const mediaRead = ['GET','HEAD'].includes(_req.method) &&
      /^\/v1\/media\/[^/]+(?:\/thumbnail)?$/.test(_req.path);
    const route = _req.route?.path || (mediaRead ? '/v1/media/:mediaId' : 'unknown');
    const transfer = mediaRead ? {transfer: _req.path.endsWith('/thumbnail') ? 'thumbnail' :
      _req.get('range') ? 'range' : 'full'} : {};
    console.warn('Request rejected', {route,...transfer,status,kind:err instanceof z.ZodError?'validation:'+err.issues.map(issue=>issue.path.join('.')).join(','):err.constructor.name,...(code?{code}:{})});
    res.status(status).json({ error: err instanceof MediaError ? err.message : 'Media service is unavailable. Your draft is safe; please retry.',...(err instanceof MediaError&&err.errorCode?{errorCode:err.errorCode}:{}) });
  });
  return app;
}
