import { closureJob } from './account_closure.js';
import { accountClosureContentSteps } from './account_closure_content.js';
import { accountClosureMediaStep } from './account_closure_media.js';
import { accountClosureSocialSteps } from './account_closure_social.js';

export function accountClosureSteps(db, storage, root) {
  const { ownProfile, ...relationships } = accountClosureSocialSteps(db);
  return {
    ...relationships,
    ...accountClosureContentSteps(db),
    ownProfile,
    closeMedia: accountClosureMediaStep(db, storage, root),
    async clearCheckpoints(uid) {
      const folders = await closureJob(db, uid).listCollections();
      for (const folder of folders) {
        const page = await folder.limit(100).get();
        if (page.empty) continue;
        const batch = db.batch();
        for (const doc of page.docs) batch.delete(doc.ref);
        await batch.commit();
        return false;
      }
      return true;
    },
  };
}
