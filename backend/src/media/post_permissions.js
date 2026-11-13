import {MediaError} from './config.js';
export function assertEditable(post,uid,now=Date.now()) {
 if(!post || post.authorUid !== uid) throw new MediaError(403,'Only the author can edit this post.');
 if(!post.createdAt || now >= post.createdAt.toMillis()+600000) throw new MediaError(403,'The ten-minute editing period has ended. Your text has been preserved.');
}
