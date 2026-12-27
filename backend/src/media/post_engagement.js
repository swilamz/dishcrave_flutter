import { FieldValue } from 'firebase-admin/firestore';
import { z } from 'zod';
import { canManageRestaurant, optionalBusinessActor, resolveBusinessActor } from './business_identity.js';
import { MediaError, validId } from './config.js';
import { assertPersonalInteraction } from './blocks.js';
import { assertContentWritable, deletedContentMarker } from './moderation_state.js';

const commentIdSchema = z.string().regex(/^[A-Za-z0-9_-]{1,100}$/);
const commentSchema = z.object({
  text: z.string().trim().min(1).max(1000),
  parentId: commentIdSchema.nullable().default(null),
  replyToId: commentIdSchema.nullable().default(null),
  authorRestaurantId: optionalBusinessActor,
}).strict();

export const initialEngagement = Object.freeze({likes:0,comments:0,revision:0});

function engagementData(value) {
  return value && ['likes','comments','revision'].every(key=>Number.isSafeInteger(value[key]) && value[key]>=0)
    ? {likes:value.likes,comments:value.comments,revision:value.revision}
    : null;
}

export async function readEngagement(db, tx, post, summary) {
  const initialized = engagementData(summary.data());
  if (initialized) return initialized;
  const likes = db.collection('postInteractions')
    .where('postId', '==', post.id).where('kind', '==', 'like').count();
  const [likeCount, comments] = await Promise.all([
    tx.get(likes), tx.get(post.collection('comments').count()),
  ]);
  return { likes: likeCount.data().count, comments: comments.data().count, revision: 0 };
}

export function updateEngagement(tx, summary, state, key, delta) {
  const next = { ...state, [key]: state[key] + delta, revision: state.revision + 1 };
  if (next[key] < 0) throw new MediaError(503, 'Engagement count needs reconciliation.');
  tx.set(summary, next);
  return next;
}

/**
 * Like documents and threaded comments remain the source records. Summary
 * mutations share the transaction with them. A legacy post's first mutation
 * uses index counts on the same transaction snapshot, so it cannot start from
 * a truncated feed window or miss a concurrent mutation.
 */
export function postEngagementServices(db) {
  async function authorizeChange(tx, snapshot, uid, editing) {
    const comment = snapshot.data();
    if (comment.authorRestaurantId) {
      const restaurant = await tx.get(db.doc(`restaurants/${comment.authorRestaurantId}`));
      if (!canManageRestaurant(restaurant.data(), uid)) {
        throw new MediaError(403, 'Approved restaurant manager access required.');
      }
    } else if (comment.uid !== uid) {
      throw new MediaError(403, 'Only the author can change this comment.');
    }
    const created = comment.createdAt?.toMillis?.() ?? snapshot.createTime.toMillis();
    if (editing && snapshot.readTime.toMillis() - created >= 10 * 60_000) {
      throw new MediaError(409, 'The ten-minute editing period has ended.', 'comment_edit_expired');
    }
  }
  function refs(id) {
    if(!validId(id))throw new MediaError(400,'Invalid post ID.');
    const post = db.doc(`posts/${id}`);
    return {post,comments:post.collection('comments'),summary:post.collection('engagement').doc('summary')};
  }
  function ensurePost(snapshot) {
    if(!snapshot.exists)throw new MediaError(404,'This post is no longer available.');
  }
  return {
    async like(uid, id, body) {
      const {selected}=z.object({selected:z.boolean()}).strict().parse(body);
      const {post,summary}=refs(id);
      const interaction=db.doc(`postInteractions/${uid}_${id}_like`);
      return db.runTransaction(async tx=>{
        const [available,existing,current]=await tx.getAll(post,interaction,summary);
        ensurePost(available);
        const author = available.data();
        if (selected && !author.authorRestaurantId) {
          await assertPersonalInteraction(db, tx, uid, author.authorUid);
        }
        if(existing.exists){
          const edge=existing.data();
          if(edge.uid!==uid || edge.postId!==id || edge.kind!=='like')throw new MediaError(409,'This interaction no longer matches the post.');
        }
        const state=await readEngagement(db,tx,post,current);
        if(existing.exists===selected) return {...state,selected};
        selected
          ? tx.create(interaction,{uid,postId:id,kind:'like',text:'',createdAt:FieldValue.serverTimestamp()})
          : tx.delete(interaction);
        return {...updateEngagement(tx,summary,state,'likes',selected?1:-1),selected};
      });
    },
    async comment(uid, id, commentId, body) {
      const payload=commentSchema.parse(body);
      const {post,comments,summary}=refs(id);
      const ref=comments.doc(commentIdSchema.parse(commentId));
      const profile=db.doc(`users/${uid}`);
      return db.runTransaction(async tx=>{
        const [available,existing,current,user]=await tx.getAll(post,ref,summary,profile);
        ensurePost(available);
        const actor=await resolveBusinessActor(db,tx,uid,user.data(),payload.authorRestaurantId);
        const state=await readEngagement(db,tx,post,current);
        if(existing.exists){
          const saved=existing.data();
          if(saved.uid!==uid || saved.text!==payload.text ||
             (saved.authorRestaurantId??null)!==actor || (saved.parentId??null)!==payload.parentId ||
             (saved.replyToId??null)!==payload.replyToId){
            throw new MediaError(409,'Use a new comment request.');
          }
          return state;
        }
        await assertContentWritable(db, tx, ref);
        const author = available.data();
        if (!author.authorRestaurantId) {
          await assertPersonalInteraction(db, tx, uid, author.authorUid);
        }
        if(payload.parentId!=null){
          const parent=await tx.get(comments.doc(payload.parentId));
          if(!parent.exists || parent.data().parentId!=null)throw new MediaError(400,'Reply to an existing top-level comment.');
          const rootComment = parent.data();
          if (!rootComment.authorRestaurantId) {
            await assertPersonalInteraction(db, tx, uid, rootComment.uid);
          }
        }
        if (payload.replyToId != null) {
          const reply = (await tx.get(comments.doc(payload.replyToId))).data();
          if (payload.parentId == null || !reply || reply.parentId !== payload.parentId) {
            throw new MediaError(400, 'Reply to an existing comment in this thread.');
          }
          if (!reply.authorRestaurantId) await assertPersonalInteraction(db, tx, uid, reply.uid);
        }
        const account=user.data();
        tx.create(ref,{
          uid,text:payload.text,parentId:payload.parentId,
          ...(payload.replyToId ? {replyToId:payload.replyToId} : {}),
          ...(actor ? {authorRestaurantId:actor} : {name:String(account?.handle||account?.displayName||'Food lover').slice(0,64)}),
          createdAt:FieldValue.serverTimestamp(),
        });
        return updateEngagement(tx,summary,state,'comments',1);
      });
    },
    async editComment(uid, id, commentId, body) {
      const {text} = z.object({text:commentSchema.shape.text}).strict().parse(body);
      const {post, comments} = refs(id);
      const ref = comments.doc(commentIdSchema.parse(commentId));
      return db.runTransaction(async tx => {
        const [available, existing] = await tx.getAll(post, ref);
        ensurePost(available);
        if (!existing.exists) throw new MediaError(404, 'Comment unavailable.');
        await authorizeChange(tx, existing, uid, true);
        await assertContentWritable(db, tx, ref);
        if (existing.data().text !== text) {
          tx.update(ref, {text, editedAt:FieldValue.serverTimestamp()});
        }
      });
    },
    async deleteComment(uid, id, commentId) {
      const {post,comments,summary}=refs(id);
      const ref=comments.doc(commentIdSchema.parse(commentId));
      return db.runTransaction(async tx=>{
        const [available,existing,current]=await tx.getAll(post,ref,summary);
        ensurePost(available);
        if(!existing.exists)return;
        await authorizeChange(tx, existing, uid, false);
        await assertContentWritable(db,tx,ref);
        const state=await readEngagement(db,tx,post,current);
        tx.set(deletedContentMarker(db,ref), {deletedAt:FieldValue.serverTimestamp()});
        tx.delete(ref);
        updateEngagement(tx,summary,state,'comments',-1);
      });
    },
  };
}
