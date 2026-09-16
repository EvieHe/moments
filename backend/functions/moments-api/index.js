'use strict';

const http = require('http');
const crypto = require('crypto');
const cloudbase = require('@cloudbase/node-sdk');

const PORT = Number(process.env.PORT || 9000);
const ENV_ID = process.env.CLOUDBASE_ENV_ID;
const GATEWAY_PREFIX = '/moments';

if (!ENV_ID) {
  throw new Error('CLOUDBASE_ENV_ID is required');
}

const app = cloudbase.init({ env: ENV_ID });
const db = app.database();
const auth = app.auth();

const COLLECTIONS = {
  spaces: 'spaces',
  members: 'space_members',
  moments: 'moments',
  invitations: 'invitations'
};

const VALID_MOODS = new Set(['happy', 'calm', 'loved', 'tired', 'sad', 'angry']);

class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function sendJson(res, status, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    'Cache-Control': 'no-store'
  });
  res.end(body);
}

async function readJson(req) {
  const chunks = [];
  let size = 0;

  for await (const chunk of req) {
    size += chunk.length;
    if (size > 1024 * 1024) {
      throw new HttpError(413, 'Request body is too large');
    }
    chunks.push(chunk);
  }

  if (chunks.length === 0) return {};

  try {
    return JSON.parse(Buffer.concat(chunks).toString('utf8'));
  } catch {
    throw new HttpError(400, 'Invalid JSON body');
  }
}

function currentUserId() {
  if (process.env.NODE_ENV !== 'production' && process.env.MOMENTS_DEV_USER_ID) {
    return process.env.MOMENTS_DEV_USER_ID;
  }

  const user = auth.getUserInfo();
  const userId = user && (user.uid || user.customUserId);
  if (!userId) {
    throw new HttpError(401, 'Authentication required');
  }
  return userId;
}

function asISODate(value, fallback = new Date()) {
  const date = value ? new Date(value) : fallback;
  if (Number.isNaN(date.getTime())) {
    throw new HttpError(400, 'Invalid date');
  }
  return date.toISOString();
}

function normalizeGatewayPath(pathname) {
  let path = pathname.replace(/\/$/, '') || '/';
  if (path === GATEWAY_PREFIX) return '/';
  if (path.startsWith(`${GATEWAY_PREFIX}/`)) {
    path = path.slice(GATEWAY_PREFIX.length);
  }
  return path || '/';
}

function serializeSpace(document, memberCount) {
  return {
    id: document._id,
    name: document.name,
    kind: document.kind,
    memberCount
  };
}

function serializeMoment(document) {
  return {
    id: document._id,
    spaceId: document.spaceId,
    authorId: document.authorId,
    authorName: document.authorName || null,
    text: document.text,
    mood: document.mood || null,
    occurredAt: document.occurredAt,
    media: Array.isArray(document.media) ? document.media : []
  };
}

async function findMembership(spaceId, userId) {
  const result = await db.collection(COLLECTIONS.members)
    .where({ spaceId, userId })
    .limit(1)
    .get();
  return result.data[0] || null;
}

async function assertMember(spaceId, userId) {
  const membership = await findMembership(spaceId, userId);
  if (!membership) {
    throw new HttpError(403, 'You are not a member of this space');
  }
  return membership;
}

async function createSpaceForUser(userId, { name, kind }) {
  const now = new Date().toISOString();
  const spaceResult = await db.collection(COLLECTIONS.spaces).add({
    name,
    kind,
    ownerId: userId,
    createdAt: now,
    updatedAt: now
  });

  await db.collection(COLLECTIONS.members).add({
    spaceId: spaceResult.id,
    userId,
    role: 'owner',
    joinedAt: now
  });

  return {
    id: spaceResult.id,
    name,
    kind,
    memberCount: 1
  };
}

async function ensurePersonalSpace(userId) {
  const memberships = await db.collection(COLLECTIONS.members)
    .where({ userId })
    .limit(1)
    .get();

  if (memberships.data.length > 0) return;
  await createSpaceForUser(userId, { name: 'My Space', kind: 'personal' });
}

async function listSpaces(userId) {
  await ensurePersonalSpace(userId);

  const membershipResult = await db.collection(COLLECTIONS.members)
    .where({ userId })
    .get();

  const spaces = await Promise.all(membershipResult.data.map(async (membership) => {
    const spaceResult = await db.collection(COLLECTIONS.spaces).doc(membership.spaceId).get();
    const space = spaceResult.data[0];
    if (!space) return null;

    const countResult = await db.collection(COLLECTIONS.members)
      .where({ spaceId: membership.spaceId })
      .count();

    return serializeSpace(space, countResult.total || 0);
  }));

  return spaces.filter(Boolean);
}

async function createMoment(spaceId, userId, body) {
  await assertMember(spaceId, userId);

  const text = String(body.text || '').trim();
  if (!text) throw new HttpError(400, 'text is required');
  if (text.length > 4000) throw new HttpError(400, 'text is too long');

  const mood = body.mood == null ? null : String(body.mood);
  if (mood && !VALID_MOODS.has(mood)) {
    throw new HttpError(400, 'Unsupported mood');
  }

  const occurredAt = asISODate(body.occurredAt);
  const now = new Date().toISOString();

  const result = await db.collection(COLLECTIONS.moments).add({
    spaceId,
    authorId: userId,
    authorName: body.authorName ? String(body.authorName).slice(0, 80) : null,
    text,
    mood,
    occurredAt,
    media: [],
    createdAt: now,
    updatedAt: now
  });

  const created = await db.collection(COLLECTIONS.moments).doc(result.id).get();
  return serializeMoment(created.data[0]);
}

async function listMoments(spaceId, userId) {
  await assertMember(spaceId, userId);
  const result = await db.collection(COLLECTIONS.moments)
    .where({ spaceId })
    .orderBy('occurredAt', 'desc')
    .limit(200)
    .get();
  return result.data.map(serializeMoment);
}

async function deleteMoment(momentId, userId) {
  const result = await db.collection(COLLECTIONS.moments).doc(momentId).get();
  const moment = result.data[0];
  if (!moment) throw new HttpError(404, 'Moment not found');

  await assertMember(moment.spaceId, userId);
  if (moment.authorId !== userId) {
    throw new HttpError(403, 'Only the author can delete this moment');
  }

  await db.collection(COLLECTIONS.moments).doc(momentId).remove();
  return { deleted: true };
}

function createInviteCode() {
  const alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  const bytes = crypto.randomBytes(6);
  let code = '';
  for (let i = 0; i < 6; i += 1) {
    code += alphabet[bytes[i] % alphabet.length];
  }
  return code;
}

async function createInvitation(spaceId, userId) {
  await assertMember(spaceId, userId);

  let code;
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const candidate = createInviteCode();
    const existing = await db.collection(COLLECTIONS.invitations)
      .where({ code: candidate, status: 'active' })
      .limit(1)
      .get();
    if (existing.data.length === 0) {
      code = candidate;
      break;
    }
  }

  if (!code) throw new HttpError(503, 'Could not allocate invite code');

  const now = new Date();
  const expiresAt = new Date(now.getTime() + 7 * 24 * 60 * 60 * 1000).toISOString();
  await db.collection(COLLECTIONS.invitations).add({
    code,
    spaceId,
    createdBy: userId,
    status: 'active',
    createdAt: now.toISOString(),
    expiresAt
  });

  return { code, expiresAt };
}

async function joinInvitation(code, userId) {
  const result = await db.collection(COLLECTIONS.invitations)
    .where({ code: code.toUpperCase(), status: 'active' })
    .limit(1)
    .get();
  const invitation = result.data[0];

  if (!invitation) throw new HttpError(404, 'Invite code not found');
  if (new Date(invitation.expiresAt).getTime() <= Date.now()) {
    await db.collection(COLLECTIONS.invitations).doc(invitation._id).update({ status: 'expired' });
    throw new HttpError(410, 'Invite code expired');
  }

  const existing = await findMembership(invitation.spaceId, userId);
  if (!existing) {
    await db.collection(COLLECTIONS.members).add({
      spaceId: invitation.spaceId,
      userId,
      role: 'member',
      joinedAt: new Date().toISOString()
    });
  }

  await db.collection(COLLECTIONS.invitations).doc(invitation._id).update({
    status: 'used',
    usedBy: userId,
    usedAt: new Date().toISOString()
  });

  const spaceResult = await db.collection(COLLECTIONS.spaces).doc(invitation.spaceId).get();
  const space = spaceResult.data[0];
  if (!space) throw new HttpError(404, 'Space not found');

  if (space.kind !== 'shared') {
    await db.collection(COLLECTIONS.spaces).doc(invitation.spaceId).update({
      kind: 'shared',
      updatedAt: new Date().toISOString()
    });
    space.kind = 'shared';
  }

  const countResult = await db.collection(COLLECTIONS.members)
    .where({ spaceId: invitation.spaceId })
    .count();

  return serializeSpace(space, countResult.total || 0);
}

async function router(req, res) {
  const url = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
  const path = normalizeGatewayPath(url.pathname);

  if (req.method === 'GET' && path === '/health') {
    return sendJson(res, 200, { data: { ok: true, envId: ENV_ID } });
  }

  const userId = currentUserId();

  if (req.method === 'GET' && path === '/v1/spaces') {
    return sendJson(res, 200, { data: await listSpaces(userId) });
  }

  if (req.method === 'POST' && path === '/v1/spaces') {
    const body = await readJson(req);
    const name = String(body.name || 'Our Space').trim().slice(0, 80) || 'Our Space';
    return sendJson(res, 201, { data: await createSpaceForUser(userId, { name, kind: 'shared' }) });
  }

  const momentCollectionMatch = path.match(/^\/v1\/spaces\/([^/]+)\/moments$/);
  if (momentCollectionMatch && req.method === 'GET') {
    return sendJson(res, 200, { data: await listMoments(momentCollectionMatch[1], userId) });
  }
  if (momentCollectionMatch && req.method === 'POST') {
    const body = await readJson(req);
    return sendJson(res, 201, { data: await createMoment(momentCollectionMatch[1], userId, body) });
  }

  const momentMatch = path.match(/^\/v1\/moments\/([^/]+)$/);
  if (momentMatch && req.method === 'DELETE') {
    return sendJson(res, 200, { data: await deleteMoment(momentMatch[1], userId) });
  }

  const inviteMatch = path.match(/^\/v1\/spaces\/([^/]+)\/invitations$/);
  if (inviteMatch && req.method === 'POST') {
    return sendJson(res, 201, { data: await createInvitation(inviteMatch[1], userId) });
  }

  const joinMatch = path.match(/^\/v1\/invitations\/([^/]+)\/join$/);
  if (joinMatch && req.method === 'POST') {
    return sendJson(res, 200, { data: await joinInvitation(joinMatch[1], userId) });
  }

  throw new HttpError(404, 'Not found');
}

const server = http.createServer(async (req, res) => {
  try {
    await router(req, res);
  } catch (error) {
    const status = error instanceof HttpError ? error.status : 500;
    const message = error instanceof HttpError ? error.message : 'Internal server error';
    if (status >= 500) console.error(error);
    sendJson(res, status, { error: { message } });
  }
});

server.listen(PORT, '0.0.0.0', () => {
  console.log(`Moments API listening on 0.0.0.0:${PORT} for env ${ENV_ID}`);
});
