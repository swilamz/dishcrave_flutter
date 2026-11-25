import { createHash } from 'node:crypto';
import { MediaError } from './config.js';

const contentKey = content => createHash('sha256').update(content.path).digest('hex');
export const moderationArchive = (db, content) => db.collection('moderationContent').doc(contentKey(content));
export const deletedContentMarker = (db, content) => db.collection('deletedContent').doc(contentKey(content));

export async function assertContentWritable(db, reader, content) {
  const [archive, deleted] = await reader.getAll(moderationArchive(db, content), deletedContentMarker(db, content));
  if (deleted.exists) throw new MediaError(409, 'This content was deleted.', 'content_deleted');
  if (archive.exists) {
    throw new MediaError(409, 'This content is being held for moderation.', 'content_moderated');
  }
}
