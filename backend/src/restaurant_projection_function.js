import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import { restaurantIdSchema } from './media/business_identity.js';
import { syncRestaurantProjection } from './media/restaurant_projection.js';

export const refreshRestaurantProjection = onDocumentWritten({
  document: 'restaurants/{restaurantId}',
  region: 'europe-west1',
  maxInstances: 3,
  retry: true,
}, async event => {
  const id = restaurantIdSchema.safeParse(event.params.restaurantId);
  if (!id.success) return;
  const app = getApps().find(candidate => candidate.name === '[DEFAULT]') ?? initializeApp();
  await syncRestaurantProjection(getFirestore(app), id.data);
});
