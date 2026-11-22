import express from 'express';
import { z } from 'zod';
import { verifyBearer } from './auth.js';

const handlePattern = /^[a-zA-Z0-9_.]{3,24}$/;
const reserved = new Set(['dishcrave', 'admin', 'support']);

const text = (max) => z.string().trim().max(max);
const optionalText = (max) => text(max).optional();

const profileSchema = z.object({
  displayName: optionalText(80),
  username: z.string().trim().max(24).optional(),
  bio: optionalText(280),
  photoUrl: optionalText(2000),
  email: z.string().trim().email().max(160).nullable().optional(),
  phone: optionalText(32),
  cuisines: z.array(text(40)).max(20).optional(),
  diets: z.array(text(40)).max(20).optional(),
  priceBand: z.number().int().min(0).max(4).optional(),
  draft: z.record(z.any()).optional(),
});

const onboardingSchema = z.object({
  kind: z.enum(['reviewer', 'business']),
  draft: z.record(z.any()).optional(),
});

const restaurantSchema = z.object({
  name: text(120).min(1),
  description: optionalText(2000),
  category: optionalText(80),
  city: optionalText(80),
  area: optionalText(80),
  street: optionalText(160),
  images: z.array(text(2000)).max(8).optional(),
});

const reviewSchema = z.object({
  rating: z.number().int().min(1).max(5),
  text: optionalText(2000),
  images: z.array(text(2000)).max(6).optional(),
});

export function createApp({ prisma }) {
  const app = express();
  app.disable('x-powered-by');
  app.use(express.json({ limit: '1mb' }));

  app.get('/health', (_req, res) => {
    res.json({ ok: true });
  });

  app.use(async (req, res, next) => {
    if (req.path === '/health') return next();
    try {
      const identity = await verifyBearer(req.header('authorization'));
      req.user = await upsertUser(prisma, identity);
      next();
    } catch (error) {
      const status = error.status || (String(error.code || '').startsWith('auth/') ? 401 : 500);
      const message = status === 401
        ? 'Sign in again to continue.'
        : status === 503
          ? error.message
          : 'The server could not finish that request.';
      res.status(status).json({ error: message });
    }
  });

  app.get('/v1/me', (req, res) => {
    res.json({ user: publicUser(req.user) });
  });

  app.post('/v1/session', (req, res) => {
    res.json({ user: publicUser(req.user) });
  });

  app.get('/v1/handles/:handle', async (req, res, next) => {
    try {
      const handle = req.params.handle.trim().toLowerCase();
      if (!handlePattern.test(handle) || reserved.has(handle)) {
        return res.json({ available: false, suggestions: [] });
      }
      const existing = await prisma.user.findUnique({ where: { username: handle } });
      const mine = existing?.id === req.user.id;
      res.json({ available: !existing || mine, suggestions: [] });
    } catch (error) {
      next(error);
    }
  });

  app.put('/v1/me/profile', async (req, res, next) => {
    try {
      const body = profileSchema.parse(req.body ?? {});
      const data = {};
      if (body.displayName != null) data.displayName = body.displayName;
      if (body.bio != null) data.bio = body.bio;
      if (body.photoUrl != null) data.photoUrl = body.photoUrl;
      if (body.cuisines) data.cuisines = body.cuisines;
      if (body.diets) data.diets = body.diets;
      if (body.priceBand != null) data.priceBand = body.priceBand;
      if (body.draft) data.draft = mergeDraft(req.user.draft, body.draft);
      if (body.phone) data.phone = body.phone;
      if (body.username != null && body.username !== '') {
        const username = normalizeHandle(body.username);
        await assertHandleFree(prisma, username, req.user.id);
        data.username = username;
      }
      const user = await prisma.user.update({
        where: { id: req.user.id },
        data,
      });
      res.json({ user: publicUser(user) });
    } catch (error) {
      next(error);
    }
  });

  app.put('/v1/me/onboarding', async (req, res, next) => {
    try {
      const body = onboardingSchema.parse(req.body ?? {});
      const user = await prisma.user.update({
        where: { id: req.user.id },
        data: {
          role: body.kind,
          draft: body.draft ? mergeDraft(req.user.draft, body.draft) : undefined,
        },
      });
      res.json({ user: publicUser(user) });
    } catch (error) {
      next(error);
    }
  });

  app.post('/v1/me/onboarding/complete', async (req, res, next) => {
    try {
      if (!req.user.displayName || (req.user.role === 'reviewer' && !req.user.username)) {
        return res.status(400).json({
          error: req.user.role === 'business'
            ? 'Add your account name before finishing.'
            : 'Add your name and username before finishing.',
        });
      }
      const user = await prisma.user.update({
        where: { id: req.user.id },
        data: { profileComplete: true },
      });
      res.json({ user: publicUser(user) });
    } catch (error) {
      next(error);
    }
  });

  app.get('/v1/restaurants', async (req, res, next) => {
    try {
      const restaurants = await prisma.restaurant.findMany({
        orderBy: { createdAt: 'desc' },
        take: 50,
        omit: { ownerId: true },
      });
      res.json({ restaurants });
    } catch (error) {
      next(error);
    }
  });

  app.post('/v1/restaurants', async (req, res, next) => {
    try {
      if (req.user.role !== 'business') {
        return res.status(403).json({
          error: 'Only a business account can add a restaurant.',
        });
      }
      const body = restaurantSchema.parse(req.body ?? {});
      const restaurant = await prisma.restaurant.create({
        data: {
          name: body.name,
          description: body.description ?? '',
          category: body.category ?? '',
          city: body.city ?? '',
          area: body.area ?? '',
          street: body.street ?? '',
          images: body.images ?? [],
          ownerId: req.user.id,
          verified: false,
        },
      });
      res.status(201).json({ restaurant });
    } catch (error) {
      next(error);
    }
  });

  app.post('/v1/restaurants/:id/reviews', async (req, res, next) => {
    try {
      const body = reviewSchema.parse(req.body ?? {});
      const restaurant = await prisma.restaurant.findUnique({
        where: { id: req.params.id },
      });
      if (!restaurant) return res.status(404).json({ error: 'Restaurant not found.' });
      const review = await prisma.review.upsert({
        where: {
          userId_restaurantId: {
            userId: req.user.id,
            restaurantId: restaurant.id,
          },
        },
        create: {
          userId: req.user.id,
          restaurantId: restaurant.id,
          rating: body.rating,
          text: body.text ?? '',
          images: body.images ?? [],
        },
        update: {
          rating: body.rating,
          text: body.text ?? '',
          images: body.images ?? [],
        },
      });
      res.status(201).json({ review });
    } catch (error) {
      next(error);
    }
  });

  app.post('/v1/restaurants/:id/favorites', (req, res, next) =>
    toggleRelation(prisma, prisma.favorite, req, res, next),
  );
  app.post('/v1/restaurants/:id/saves', (req, res, next) =>
    toggleRelation(prisma, prisma.savedRestaurant, req, res, next),
  );

  app.use((error, _req, res, _next) => {
    if (error instanceof z.ZodError) {
      return res.status(400).json({ error: 'Check the details and try again.' });
    }
    if (error.status) {
      return res.status(error.status).json({ error: error.message });
    }
    if (error.code === 'P2002') {
      return res.status(409).json({ error: 'That value is already in use.' });
    }
    console.error(error);
    res.status(500).json({ error: 'The server could not finish that request.' });
  });

  return app;
}

async function upsertUser(prisma, identity) {
  const existing = await prisma.user.findUnique({
    where: { firebaseUid: identity.uid },
  });
  if (existing) {
    const data = {};
    if (!existing.email && identity.email) data.email = identity.email;
    if (!existing.phone && identity.phone) data.phone = identity.phone;
    if (!existing.displayName && identity.name) data.displayName = identity.name;
    if (!existing.photoUrl && identity.picture) data.photoUrl = identity.picture;
    if (Object.keys(data).length === 0) return existing;
    return prisma.user.update({ where: { id: existing.id }, data });
  }
  return prisma.user.create({
    data: {
      firebaseUid: identity.uid,
      email: identity.email,
      phone: identity.phone,
      displayName: identity.name || '',
      photoUrl: identity.picture || '',
    },
  });
}

function publicUser(user) {
  return {
    id: user.id,
    firebaseUid: user.firebaseUid,
    username: user.username ?? '',
    displayName: user.displayName,
    email: user.email,
    phone: user.phone,
    photoUrl: user.photoUrl,
    bio: user.bio,
    role: user.role,
    cuisines: user.cuisines,
    diets: user.diets,
    priceBand: user.priceBand,
    profileComplete: user.profileComplete,
    draft: user.draft ?? {},
    createdAt: user.createdAt,
    updatedAt: user.updatedAt,
  };
}

function normalizeHandle(value) {
  const handle = value.trim().toLowerCase();
  if (!handlePattern.test(handle) || reserved.has(handle)) {
    const error = new Error(
      'Use 3–24 letters, numbers, dots, or underscores.',
    );
    error.status = 400;
    throw error;
  }
  return handle;
}

async function assertHandleFree(prisma, username, userId) {
  const existing = await prisma.user.findUnique({ where: { username } });
  if (existing && existing.id !== userId) {
    const error = new Error('That username is already taken.');
    error.status = 409;
    throw error;
  }
}

function mergeDraft(current, next) {
  const base = current && typeof current === 'object' && !Array.isArray(current)
    ? current
    : {};
  return { ...base, ...next };
}

async function toggleRelation(prisma, model, req, res, next) {
  try {
    const restaurant = await prisma.restaurant.findUnique({
      where: { id: req.params.id },
    });
    if (!restaurant) return res.status(404).json({ error: 'Restaurant not found.' });
    const key = { userId: req.user.id, restaurantId: restaurant.id };
    const existing = await model.findUnique({ where: { userId_restaurantId: key } });
    if (existing) {
      await model.delete({ where: { userId_restaurantId: key } });
      return res.json({ saved: false });
    }
    await model.create({ data: key });
    res.status(201).json({ saved: true });
  } catch (error) {
    next(error);
  }
}
