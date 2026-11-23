import { FieldValue } from 'firebase-admin/firestore';
import { z } from 'zod';
import { canManageRestaurant, optionalBusinessActor, resolveBusinessActor } from './business_identity.js';
import { MediaError, validId } from './config.js';

const commentIdSchema = z.string().regex(/^[A-Za-z0-9_-]{1,100}$/);
const commentSchema = z.object({
  text: z.string().trim().min(1).max(1000),
  parentId: commentIdSchema.nullable().default(null),
  authorRestaurantId: optionalBusinessActor,
}).strict();

export const initialEngagement = Object.freeze({likes:0,comments:0,revision:0});

function engagementData(value) {
  return value && ['likes','comments','revision'].every(key=>Number.isSafeInteger(value[key]) && value[key]>=0)
    ? {likes:value.likes,comments:value.comments,revision:value.revision}
    : null;
}

/**
 * Like documents and threaded comments remain the source records. Summary
 * mutations share the transaction with them. A legacy post's first mutation
 * uses index counts on the same transaction snapshot, so it cannot start from
 * a truncated feed window or miss a concurrent mutation.
 */
export function postEngagementServices(db) {
  function refs(id) {
    if(!validId(id))throw new MediaError(400,'Invalid post ID.');
    const post = db.doc(`posts/${id}`);
    return {post,comments:post.collection('comments'),summary:post.collection('engagement').doc('summary')};
  }
  async function counts(tx, id, current, comments) {
    const initialized=engagementData(current.data());
    if(initialized)return initialized;
    const likesQuery=db.collection('postInteractions').where('postId','==',id).where('kind','==','like').count();
    const likes=await tx.get(likesQuery);
    const replies=await tx.get(comments.count());
    return {likes:likes.data().count,comments:replies.data().count,revision:0};
  }
  function writeCounter(tx, summary, state, key, delta) {
    const next={...state,[key]:state[key]+delta,revision:state.revision+1};
    if(next[key]<0)throw new MediaError(503,'Engagement count needs reconciliation.');
    tx.set(summary,next);
    return next;
  }
  function ensurePost(snapshot) {
    if(!snapshot.exists)throw new MediaError(404,'This post is no longer available.');
  }
  return {
    async like(uid, id, body) {
      const {selected}=z.object({selected:z.boolean()}).strict().parse(body);
      const {post,comments,summary}=refs(id);
      const interaction=db.doc(`postInteractions/${uid}_${id}_like`);
      return db.runTransaction(async tx=>{
        const [available,existing,current]=await tx.getAll(post,interaction,summary);
        ensurePost(available);
        if(existing.exists){
          const edge=existing.data();
          if(edge.uid!==uid || edge.postId!==id || edge.kind!=='like')throw new MediaError(409,'This interaction no longer matches the post.');
        }
        const state=await counts(tx,id,current,comments);
        if(existing.exists===selected) return {...state,selected};
        selected
          ? tx.create(interaction,{uid,postId:id,kind:'like',text:'',createdAt:FieldValue.serverTimestamp()})
          : tx.delete(interaction);
        return {...writeCounter(tx,summary,state,'likes',selected?1:-1),selected};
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
        const state=await counts(tx,id,current,comments);
        if(existing.exists){
          const saved=existing.data();
          if(saved.uid!==uid || saved.text!==payload.text ||
             (saved.authorRestaurantId??null)!==actor || (saved.parentId??null)!==payload.parentId){
            throw new MediaError(409,'Use a new comment request.');
          }
          return state;
        }
        if(payload.parentId!=null){
          const parent=await tx.get(comments.doc(payload.parentId));
          if(!parent.exists || parent.data().parentId!=null)throw new MediaError(400,'Reply to an existing top-level comment.');
        }
        const account=user.data();
        tx.create(ref,{
          uid,text:payload.text,parentId:payload.parentId,
          ...(actor ? {authorRestaurantId:actor} : {name:String(account?.handle||account?.displayName||'Food lover').slice(0,64)}),
          createdAt:FieldValue.serverTimestamp(),
        });
        return writeCounter(tx,summary,state,'comments',1);
      });
    },
    async deleteComment(uid, id, commentId) {
      const {post,comments,summary}=refs(id);
      const ref=comments.doc(commentIdSchema.parse(commentId));
      return db.runTransaction(async tx=>{
        const [available,existing,current]=await tx.getAll(post,ref,summary);
        ensurePost(available);
        if(!existing.exists)return;
        const comment=existing.data();
        if(comment.authorRestaurantId){
          const restaurant=await tx.get(db.doc(`restaurants/${comment.authorRestaurantId}`));
          if(!canManageRestaurant(restaurant.data(),uid))throw new MediaError(403,'Approved restaurant manager access required.');
        }else if(comment.uid!==uid){
          throw new MediaError(403,'Only the author can delete this comment.');
        }
        const state=await counts(tx,id,current,comments);
        tx.delete(ref);
        writeCounter(tx,summary,state,'comments',-1);
      });
    },
  };
}
