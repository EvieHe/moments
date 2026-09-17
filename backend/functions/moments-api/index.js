'use strict';

const http = require('http');
const crypto = require('crypto');
const cloudbase = require('@cloudbase/node-sdk');

const PORT = Number(process.env.PORT || 9000);
const ENV_ID = process.env.CLOUDBASE_ENV_ID;
const AUTH_BASE_URL = ENV_ID ? `https://${ENV_ID}.api.tcloudbasegateway.com` : null;

if (!ENV_ID) {
  throw new Error('CLOUDBASE_ENV_ID is required');
}

// For HTTP Functions, CloudBase Node SDK reads the server API key from
// CLOUDBASE_APIKEY. This key must stay server-side only.
const app = cloudbase.init({ env: ENV_ID });
const db = app.rdb();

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
    if (size > 1024 * 1024) throw new HttpError(413, 'Request body is too large');
    chunks.push(chunk);
  }

  if (chunks.length === 0) return {};

  try {
    return JSON.parse(Buffer.concat(chunks).toString('utf8'));
  } catch {
    throw new HttpError(400, 'Invalid JSON body');
  }
}

async function currentUserId(req) {
  if (process.env.NODE_ENV !== 'production' && process.env.MOMENTS_DEV_USER_ID) {
    return process.env.MOMENTS_DEV_USER_ID;
  }

  const authorization = String(req.headers.authorization || '').trim();
  if (!/^Bearer\s+\S+$/i.test(authorization)) {
    throw new HttpError(401, 'Authentication required');
  }

  let response;
  try {
    response = await fetch(`${AUTH_BASE_URL}/auth/v1/token/introspect`, {
      method: 'GET',
      headers: {
        Authorization: authorization,
        Accept: 'application/json'
      }
    });
  } catch (error) {
    console.error('CloudBase token introspection request failed:', error);
    throw new HttpError(503, 'Authentication service unavailable');
  }

  let payload = {};
  try {
    payload = await response.json();
  } catch {
    payload = {};
  }

  if (!response.ok) {
    console.warn('CloudBase token introspection rejected request:', response.status, payload);
    throw new HttpError(401, 'Invalid or expired access token');
  }

  const userId = payload && (payload.sub || payload.user_id);
  if (!userId) throw new HttpError(401, 'Invalid or expired access token');
  return String(userId);
}

function asISODate(value, fallback = new Date()) {
  const date = value ? new Date(value) : fallback;
  if (Number.isNaN(date.getTime())) throw new HttpError(400, 'Invalid date');
  return date.toISOString();
}

function randomId(prefix) {
  return `${prefix}_${crypto.randomUUID()}`;
}

function assertDb(result, fallbackMessage = 'Database operation failed') {
  if (result && result.error) {
    console.error('CloudBase PostgreSQL error:', result.error);
    throw new HttpError(500, result.error.message || fallbackMessage);
  }
  return (result && result.data) || [];
}

function serializeSpace(row, memberCount) {
  return {
    id: row.id,
    name: row.name,
    kind: row.kind,
    memberCount
  };
}

function serializeMedia(row) {
  return {
    id: row.id,
    storagePath: row.storage_path,
    mimeType: row.mime_type || null,
    width: row.width || null,
    height: row.height || null,
    sortOrder: row.sort_order || 0
  };
}

function serializeMoment(row, media = []) {
  return {
    id: row.id,
    spaceId: row.space_id,
    authorId: row.author_id,
    authorName: row.author_name || null,
    text: row.content,
    mood: row.mood || null,
    occurredAt: row.occurred_at,
    media
  };
}

async function selectRows(table, buildQuery, fallbackMessage) {
  const query = buildQuery(db.from(table).select('*'));
  return assertDb(await query, fallbackMessage);
}

async function getSpace(spaceId) {
  const rows = await selectRows(
    'spaces',
    (q) => q.eq('id', spaceId).limit(1),
    'Failed to load space'
  );
  return rows[0] || null;
}

async function findMembership(spaceId, userId) {
  const rows = await selectRows(
    'space_members',
    (q) => q.eq('space_id', spaceId).eq('user_id', userId).limit(1),
    'Failed to load membership'
  );
  return rows[0] || null;
}

async function assertMember(spaceId, userId) {
  const membership = await findMembership(spaceId, userId);
  if (!membership) throw new HttpError(403, 'You are not a member of this space');
  return membership;
}

async function memberCount(spaceId) {
  const rows = await selectRows(
    'space_members',
    (q) => q.eq('space_id', spaceId),
    'Failed to count members'
  );
  return rows.length;
}

async function insertRow(table, value, fallbackMessage) {
  const result = await db.from(table).insert(value);
  assertDb(result, fallbackMessage);
}

async function updateRows(table, value, buildQuery, fallbackMessage) {
  const query = buildQuery(db.from(table).update(value));
  assertDb(await query, fallbackMessage);
}

async function deleteRows(table, buildQuery, fallbackMessage) {
  const query = buildQuery(db.from(table).delete());
  assertDb(await query, fallbackMessage);
}

async function createSpaceForUser(userId, { name, kind }) {
  const now = new Date().toISOString();
  const space = {
    id: randomId('space'),
    name,
    kind,
    owner_id: userId,
    created_at: now,
    updated_at: now
  };

  await insertRow('spaces', space, 'Failed to create space');
  await insertRow('space_members', {
    space_id: space.id,
    user_id: userId,
    role: 'owner',
    joined_at: now
  }, 'Failed to create owner membership');

  return serializeSpace(space, 1);
}

async function ensurePersonalSpace(userId) {
  const rows = await selectRows(
    'spaces',
    (q) => q.eq('owner_id', userId).eq('kind', 'personal').limit(1),
    'Failed to load personal space'
  );

  if (rows[0]) {
    const membership = await findMembership(rows[0].id, userId);
    if (!membership) {
      await insertRow('space_members', {
        space_id: rows[0].id,
        user_id: userId,
        role: 'owner',
        joined_at: new Date().toISOString()
      }, 'Failed to repair personal-space membership');
    }
    return;
  }

  await createSpaceForUser(userId, { name: 'My Space', kind: 'personal' });
}

async function listSpaces(userId) {
  await ensurePersonalSpace(userId);

  const memberships = await selectRows(
    'space_members',
    (q) => q.eq('user_id', userId),
    'Failed to load memberships'
  );

  const spaces = await Promise.all(memberships.map(async (membership) => {
    const space = await getSpace(membership.space_id);
    if (!space) return null;
    return serializeSpace(space, await memberCount(space.id));
  }));

  return spaces.filter(Boolean);
}

async function createMoment(spaceId, userId, body) {
  await assertMember(spaceId, userId);

  const text = String(body.text || '').trim();
  if (!text) throw new HttpError(400, 'text is required');
  if (text.length > 4000) throw new HttpError(400, 'text is too long');

  const mood = body.mood == null ? null : String(body.mood);
  if (mood && !VALID_MOODS.has(mood)) throw new HttpError(400, 'Unsupported mood');

  const now = new Date().toISOString();
  const row = {
    id: randomId('moment'),
    space_id: spaceId,
    author_id: userId,
    author_name: body.authorName ? String(body.authorName).slice(0, 80) : null,
    content: text,
    mood,
    occurred_at: asISODate(body.occurredAt),
    created_at: now,
    updated_at: now
  };

  await insertRow('moments', row, 'Failed to create moment');
  return serializeMoment(row, []);
}

async function listMoments(spaceId, userId) {
  await assertMember(spaceId, userId);

  const rows = await selectRows(
    'moments',
    (q) => q.eq('space_id', spaceId).order('occurred_at', { ascending: false }).limit(200),
    'Failed to load moments'
  );

  const momentIds = rows.map((row) => row.id);
  let mediaRows = [];
  if (momentIds.length > 0) {
    const mediaResult = await db
      .from('moment_media')
      .select('*')
      .in('moment_id', momentIds)
      .order('sort_order', { ascending: true });
    mediaRows = assertDb(mediaResult, 'Failed to load media');
  }

  const mediaByMoment = new Map();
  for (const media of mediaRows) {
    const list = mediaByMoment.get(media.moment_id) || [];
    list.push(serializeMedia(media));
    mediaByMoment.set(media.moment_id, list);
  }

  return rows.map((row) => serializeMoment(row, mediaByMoment.get(row.id) || []));
}

async function deleteMoment(momentId, userId) {
  const rows = await selectRows(
    'moments',
    (q) => q.eq('id', momentId).limit(1),
    'Failed to load moment'
  );
  const moment = rows[0];
  if (!moment) throw new HttpError(404, 'Moment not found');

  await assertMember(moment.space_id, userId);
  if (moment.author_id !== userId) {
    throw new HttpError(403, 'Only the author can delete this moment');
  }

  await deleteRows('moments', (q) => q.eq('id', momentId), 'Failed to delete moment');
  return { deleted: true };
}

function createInviteCode() {
  const alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  const bytes = crypto.randomBytes(6);
  let code = '';
  for (let i = 0; i < 6; i += 1) code += alphabet[bytes[i] % alphabet.length];
  return code;
}

async function createInvitation(spaceId, userId) {
  await assertMember(spaceId, userId);

  let code;
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const candidate = createInviteCode();
    const rows = await selectRows(
      'invitations',
      (q) => q.eq('code', candidate).eq('status', 'active').limit(1),
      'Failed to validate invite code'
    );
    if (rows.length === 0) {
      code = candidate;
      break;
    }
  }

  if (!code) throw new HttpError(503, 'Could not allocate invite code');

  const now = new Date();
  const expiresAt = new Date(now.getTime() + 7 * 24 * 60 * 60 * 1000).toISOString();
  await insertRow('invitations', {
    id: randomId('invite'),
    code,
    space_id: spaceId,
    created_by: userId,
    status: 'active',
    created_at: now.toISOString(),
    expires_at: expiresAt
  }, 'Failed to create invitation');

  return { code, expiresAt };
}

async function joinInvitation(code, userId) {
  const rows = await selectRows(
    'invitations',
    (q) => q.eq('code', code.toUpperCase()).eq('status', 'active').limit(1),
    'Failed to load invite code'
  );
  const invitation = rows[0];

  if (!invitation) throw new HttpError(404, 'Invite code not found');
  if (new Date(invitation.expires_at).getTime() <= Date.now()) {
    await updateRows(
      'invitations',
      { status: 'expired' },
      (q) => q.eq('id', invitation.id),
      'Failed to expire invitation'
    );
    throw new HttpError(410, 'Invite code expired');
  }

  const existing = await findMembership(invitation.space_id, userId);
  if (!existing) {
    await insertRow('space_members', {
      space_id: invitation.space_id,
      user_id: userId,
      role: 'member',
      joined_at: new Date().toISOString()
    }, 'Failed to join shared space');
  }

  await updateRows(
    'invitations',
    {
      status: 'used',
      used_by: userId,
      used_at: new Date().toISOString()
    },
    (q) => q.eq('id', invitation.id),
    'Failed to consume invitation'
  );

  const space = await getSpace(invitation.space_id);
  if (!space) throw new HttpError(404, 'Space not found');

  if (space.kind !== 'shared') {
    await updateRows(
      'spaces',
      { kind: 'shared', updated_at: new Date().toISOString() },
      (q) => q.eq('id', invitation.space_id),
      'Failed to update shared space'
    );
    space.kind = 'shared';
  }

  return serializeSpace(space, await memberCount(space.id));
}

function normalizeGatewayPath(pathname) {
  const withoutTrailingSlash = pathname.replace(/\/$/, '') || '/';
  if (withoutTrailingSlash === '/moments') return '/';
  if (withoutTrailingSlash.startsWith('/moments/')) {
    return withoutTrailingSlash.slice('/moments'.length) || '/';
  }
  return withoutTrailingSlash;
}

async function router(req, res) {
  const url = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
  const path = normalizeGatewayPath(url.pathname);

  if (req.method === 'GET' && path === '/health') {
    return sendJson(res, 200, { data: { ok: true, envId: ENV_ID, database: 'postgresql' } });
  }

  const userId = await currentUserId(req);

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
