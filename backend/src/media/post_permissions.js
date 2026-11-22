import {MediaError} from './config.js';
import {canManageRestaurant} from './business_identity.js';
export function assertEditable(post,uid,now=Date.now(),restaurant=null) {
 if(!post || (post.authorRestaurantId
   ? !canManageRestaurant(restaurant,uid)
   : post.authorUid !== uid)) throw new MediaError(403,'Only the author or an approved restaurant manager can edit this post.');
 if(!post.createdAt || now >= post.createdAt.toMillis()+600000) throw new MediaError(403,'The ten-minute editing period has ended. Your text has been preserved.');
}
