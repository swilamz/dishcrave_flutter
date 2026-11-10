import { readFileSync } from 'node:fs';
import admin from 'firebase-admin';

let app;

function adminApp() {
  if (app) return app;
  const projectId = process.env.FIREBASE_PROJECT_ID || 'dishcrave-app';
  const path = process.env.FIREBASE_SERVICE_ACCOUNT_PATH;
  if (!path) {
    throw new Error(
      'FIREBASE_SERVICE_ACCOUNT_PATH is required to verify Firebase ID tokens.',
    );
  }
  const serviceAccount = JSON.parse(readFileSync(path, 'utf8'));
  app = admin.initializeApp({
    credential: admin.credential.cert(serviceAccount),
    projectId,
  });
  return app;
}

export async function verifyBearer(header) {
  const token = header?.startsWith('Bearer ') ? header.slice(7).trim() : '';
  if (!token) {
    const error = new Error('Sign in again to continue.');
    error.status = 401;
    throw error;
  }

  if (process.env.NODE_ENV !== 'production' && process.env.TEST_AUTH_SECRET) {
    if (token.startsWith('test.')) {
      return testIdentity(token);
    }
  }

  const decoded = await adminApp().auth().verifyIdToken(token);
  return {
    uid: decoded.uid,
    email: decoded.email || null,
    phone: decoded.phone_number || null,
    name: decoded.name || '',
    picture: decoded.picture || '',
  };
}

function testIdentity(token) {
  let payload;
  try {
    payload = JSON.parse(
      Buffer.from(token.slice('test.'.length), 'base64url').toString('utf8'),
    );
  } catch {
    const error = new Error('Sign in again to continue.');
    error.status = 401;
    throw error;
  }
  if (payload.secret !== process.env.TEST_AUTH_SECRET || !payload.uid) {
    const error = new Error('Sign in again to continue.');
    error.status = 401;
    throw error;
  }
  return {
    uid: String(payload.uid),
    email: payload.email || null,
    phone: payload.phone || null,
    name: payload.name || '',
    picture: '',
  };
}

export function testToken(identity) {
  return `test.${Buffer.from(
    JSON.stringify({ ...identity, secret: process.env.TEST_AUTH_SECRET }),
  ).toString('base64url')}`;
}
