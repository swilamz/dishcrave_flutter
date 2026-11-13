import 'dotenv/config';
import { PrismaClient } from '@prisma/client';
import { createApp } from './app.js';

const prisma = new PrismaClient();
const app = createApp({ prisma });
const port = Number(process.env.PORT || 8080);

const server = app.listen(port, () => {
  console.log(`Dishcrave API listening on ${port}`);
  if (!process.env.FIREBASE_SERVICE_ACCOUNT_PATH) {
    console.warn(
      'FIREBASE_SERVICE_ACCOUNT_PATH is not set. Firebase ID tokens cannot be verified.',
    );
  }
});

async function shutdown() {
  server.close();
  await prisma.$disconnect();
}

process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
