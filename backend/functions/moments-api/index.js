'use strict';

const http = require('http');
const crypto = require('crypto');

const PORT = Number(process.env.PORT || 9000);
const ENV_ID = process.env.CLOUDBASE_ENV_ID;
const SERVICE_API_KEY = process.env.CLOUDBASE_APIKEY;
const GATEWAY_BASE_URL = ENV_ID ? `https://${ENV_ID}.api.tcloudbasegateway.com` : null;

if (!ENV_ID) throw new Error('CLOUDBASE_ENV_ID is required');
if (!SERVICE_API_KEY) throw new Error('CLOUDBASE_APIKEY is required');

const VALID_MOODS = new Set(['happy', 'calm', 'loved', 'tired', 'sad', 'angry']);
const GARDEN_MEDIA_BUCKET = 'garden-media';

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

async function readBuffer(req, maxBytes = 10 * 1024 * 1024) {
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > maxBytes) throw new HttpError(413, 'Request body is too large');
    chunks.push(chunk);
  }
  return Buffer.concat(chunks);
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
    response = await fetch(`${GATEWAY_BASE_URL}/auth/v1/token/introspect`, {
      method: 'GET',
      headers: { Authorization: authorization, Accept: 'application/json' }
    });
  } catch (error) {
    console.error('CloudBase token introspection request failed:', error);
    throw new HttpError(503, 'Authentication service unavailable');
  }

  const payload = await parseResponseJson(response);
  if (!response.ok) {
    console.warn('CloudBase token introspection rejected request:', response.status, payload);
    throw new HttpError(401, 'Invalid or expired access token');
  }

  const userId = payload && (payload.sub || payload.user_id);
  if (!userId) throw new HttpError(401, 'Invalid or expired access token');
  return String(userId);
}

async function parseResponseJson(response) {
  const text = await response.text();
  if (!text) return null;
  try {
    return JSON.parse(text);
  } catch {
    return { message: text };
  }
}

function rdbURL(table, query = {}) {
  const url = new URL(`${GATEWAY_BASE_URL}/v1/rdb/rest/${encodeURIComponent(table)}`);
  for (const [key, value] of Object.entries(query)) {
    if (value !== undefined && value !== null) url.searchParams.set(key, String(value));
  }
  return url;
}

async function rdbRequest(table, { method = 'GET', query = {}, body, prefer } = {}) {
  const headers = {
    Authorization: `Bearer ${SERVICE_API_KEY}`,
    Accept: 'application/json'
  };
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  if (prefer) headers.Prefer = prefer;

  let response;
  try {
    response = await fetch(rdbURL(table, query), {
      method,
      headers,
      body: body === undefined ? undefined : JSON.stringify(body)
    });
  } catch (error) {
    console.error(`CloudBase PostgreSQL REST ${method} ${table} failed:`, error);
    throw new HttpError(503, 'Database service unavailable');
  }

  const payload = await parseResponseJson(response);
  if (!response.ok) {
    const message = payload && (payload.message || payload.error || payload.hint);
    console.error(`CloudBase PostgreSQL REST ${method} ${table} rejected:`, response.status, payload);
    throw new HttpError(500, message || 'Database operation failed');
  }
  return payload;
}

function eq(value) {
  return `eq.${value}`;
}

async function requireGardenService(req) {
  const provided = String(req.headers['x-garden-service-key'] || '').trim();
  if (!provided) throw new HttpError(401, 'Garden service authentication required');

  // Fast path for the deployment key used by this function.
  if (SERVICE_API_KEY) {
    const a = Buffer.from(provided);
    const b = Buffer.from(SERVICE_API_KEY);
    if (a.length === b.length && crypto.timingSafeEqual(a, b)) return;
  }

  // Theo Garden may deliberately use a separate Server API Key. Validate it
  // against this CloudBase environment instead of coupling services to one
  // literal secret value.
  let response;
  try {
    const url = rdbURL('garden_entries', { select: 'id', limit: 1 });
    response = await fetch(url, {
      method: 'GET',
      headers: {
        Authorization: `Bearer ${provided}`,
        Accept: 'application/json'
      }
    });
  } catch (error) {
    console.error('Garden service key validation failed:', error);
    throw new HttpError(503, 'Garden authentication service unavailable');
  }
  if (!response.ok) throw new HttpError(401, 'Garden service authentication required');
}

async function upsertRows(table, rows, conflictColumn = 'id') {
  if (!rows.length) return;
  await rdbRequest(table, {
    method: 'POST',
    query: { on_conflict: conflictColumn },
    body: rows,
    prefer: 'resolution=merge-duplicates,return=minimal'
  });
}

async function gardenObjectExists(storagePath) {
  const parts = String(storagePath || '').split('/').filter(Boolean).map(encodeURIComponent).join('/');
  if (!parts) throw new HttpError(400, 'storagePath is required');
  let response;
  try {
    response = await fetch(`${GATEWAY_BASE_URL}/v1/storages/object/${GARDEN_MEDIA_BUCKET}/${parts}`, {
      method: 'GET',
      headers: {
        Authorization: `Bearer ${SERVICE_API_KEY}`,
        Range: 'bytes=0-0'
      }
    });
  } catch (error) {
    console.error('Garden media existence check failed:', error);
    throw new HttpError(503, 'Storage service unavailable');
  }
  if (response.ok) return true;
  if (response.status === 404) return false;
  const payload = await parseResponseJson(response);
  console.error('Garden media existence check rejected:', response.status, payload);
  throw new HttpError(502, 'Storage existence check failed');
}

async function uploadGardenObject(storagePath, mimeType, bytes) {
  const parts = String(storagePath || '').split('/').filter(Boolean).map(encodeURIComponent).join('/');
  if (!parts) throw new HttpError(400, 'storagePath is required');
  if (!Buffer.isBuffer(bytes) || bytes.length === 0) throw new HttpError(400, 'Media body is required');
  if (!['image/jpeg', 'image/png', 'image/webp', 'image/heic', 'image/heif'].includes(mimeType)) {
    throw new HttpError(415, 'Unsupported media type');
  }

  let lastPayload = null;
  for (let attempt = 1; attempt <= 4; attempt += 1) {
    let response;
    try {
      response = await fetch(`${GATEWAY_BASE_URL}/v1/storages/object/${GARDEN_MEDIA_BUCKET}/${parts}`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${SERVICE_API_KEY}`,
          'Content-Type': mimeType
        },
        body: bytes
      });
    } catch (error) {
      console.error('Garden media upload request failed:', error);
      if (attempt === 4) throw new HttpError(503, 'Storage upload unavailable');
      await new Promise(resolve => setTimeout(resolve, attempt * 1000));
      continue;
    }

    if (response.ok) return { uploaded: true };
    const payload = await parseResponseJson(response);
    lastPayload = payload;
    const code = payload && (payload.code || payload.error?.code);
    if (response.status === 409 && code === 'STORAGE_KEY_ALREADY_EXISTS') return { uploaded: false };
    if (
      [502, 503, 504].includes(response.status) ||
      code === 'STORAGE_S3_ERROR' ||
      code === 'STORAGE_ABORTED'
    ) {
      if (attempt === 4) break;
      await new Promise(resolve => setTimeout(resolve, attempt * 1200));
      continue;
    }
    console.error('Garden media upload rejected:', response.status, payload);
    throw new HttpError(502, 'Storage upload failed');
  }

  console.error('Garden media upload retries exhausted:', lastPayload);
  throw new HttpError(502, 'Storage upload failed after retries');
}

async function signGardenObject(storagePath, expiresIn = 900) {
  const parts = String(storagePath || '').split('/').filter(Boolean).map(encodeURIComponent).join('/');
  if (!parts) throw new HttpError(400, 'storagePath is required');
  let response;
  try {
    response = await fetch(`${GATEWAY_BASE_URL}/v1/storages/object/sign/${GARDEN_MEDIA_BUCKET}/${parts}`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${SERVICE_API_KEY}`,
        'Content-Type': 'application/json',
        Accept: 'application/json'
      },
      body: JSON.stringify({ expiresIn })
    });
  } catch (error) {
    console.error('Garden media signing failed:', error);
    throw new HttpError(503, 'Storage service unavailable');
  }
  const payload = await parseResponseJson(response);
  if (!response.ok) {
    console.error('Garden media signing rejected:', response.status, payload);
    throw new HttpError(502, 'Failed to sign garden media');
  }
  const signedUrl = payload && (payload.fullSignedURL || payload.fullSignedUrl || payload.url || payload.signedURL || payload.signedUrl || payload.data?.fullSignedURL || payload.data?.fullSignedUrl || payload.data?.url || payload.data?.signedURL || payload.data?.signedUrl);
  if (!signedUrl) throw new HttpError(502, 'Storage sign response missing URL');
  return signedUrl;
}

function inList(values) {
  return `in.(${values.join(',')})`;
}

async function selectRows(table, filters = {}, options = {}) {
  const query = { select: options.select || '*' };
  for (const [column, value] of Object.entries(filters)) query[column] = eq(value);
  if (options.in) query[options.in.column] = inList(options.in.values);
  if (options.order) query.order = `${options.order.column}.${options.order.ascending === false ? 'desc' : 'asc'}`;
  if (options.limit) query.limit = options.limit;
  const payload = await rdbRequest(table, { query });
  if (!Array.isArray(payload)) throw new HttpError(500, 'Unexpected database response');
  return payload;
}

async function insertRow(table, value, fallbackMessage) {
  try {
    await rdbRequest(table, { method: 'POST', body: value, prefer: 'return=minimal' });
  } catch (error) {
    if (error instanceof HttpError && error.status >= 500) error.message = error.message || fallbackMessage;
    throw error;
  }
}

async function updateRows(table, value, filters, fallbackMessage) {
  const query = {};
  for (const [column, filterValue] of Object.entries(filters)) query[column] = eq(filterValue);
  try {
    await rdbRequest(table, { method: 'PATCH', query, body: value, prefer: 'return=minimal' });
  } catch (error) {
    if (error instanceof HttpError && error.status >= 500) error.message = error.message || fallbackMessage;
    throw error;
  }
}

async function deleteRows(table, filters, fallbackMessage) {
  const query = {};
  for (const [column, filterValue] of Object.entries(filters)) query[column] = eq(filterValue);
  try {
    await rdbRequest(table, { method: 'DELETE', query, prefer: 'return=minimal' });
  } catch (error) {
    if (error instanceof HttpError && error.status >= 500) error.message = error.message || fallbackMessage;
    throw error;
  }
}

function asISODate(value, fallback = new Date()) {
  const date = value ? new Date(value) : fallback;
  if (Number.isNaN(date.getTime())) throw new HttpError(400, 'Invalid date');
  return date.toISOString();
}

function randomId(prefix) {
  return `${prefix}_${crypto.randomUUID()}`;
}

function serializeSpace(row, memberCountValue) {
  return { id: row.id, name: row.name, kind: row.kind, memberCount: memberCountValue };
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

async function getSpace(spaceId) {
  const rows = await selectRows('spaces', { id: spaceId }, { limit: 1 });
  return rows[0] || null;
}

async function findMembership(spaceId, userId) {
  const rows = await selectRows('space_members', { space_id: spaceId, user_id: userId }, { limit: 1 });
  return rows[0] || null;
}

async function assertMember(spaceId, userId) {
  const membership = await findMembership(spaceId, userId);
  if (!membership) throw new HttpError(403, 'You are not a member of this space');
  return membership;
}

async function memberCount(spaceId) {
  const rows = await selectRows('space_members', { space_id: spaceId });
  return rows.length;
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
  const rows = await selectRows('spaces', { owner_id: userId, kind: 'personal' }, { limit: 1 });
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
  const memberships = await selectRows('space_members', { user_id: userId });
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
  const rows = await selectRows('moments', { space_id: spaceId }, {
    order: { column: 'occurred_at', ascending: false },
    limit: 200
  });

  const momentIds = rows.map((row) => row.id);
  let mediaRows = [];
  if (momentIds.length > 0) {
    mediaRows = await selectRows('moment_media', {}, {
      in: { column: 'moment_id', values: momentIds },
      order: { column: 'sort_order', ascending: true }
    });
  }

  const mediaByMoment = new Map();
  for (const media of mediaRows) {
    const list = mediaByMoment.get(media.moment_id) || [];
    list.push(serializeMedia(media));
    mediaByMoment.set(media.moment_id, list);
  }
  return rows.map((row) => serializeMoment(row, mediaByMoment.get(row.id) || []));
}

async function registerMomentMedia(momentId, userId, body) {
  const rows = await selectRows('moments', { id: momentId }, { limit: 1 });
  const moment = rows[0];
  if (!moment) throw new HttpError(404, 'Moment not found');
  await assertMember(moment.space_id, userId);
  if (moment.author_id !== userId) throw new HttpError(403, 'Only the author can add media');

  const storagePath = String(body.storagePath || '').trim();
  const expectedPrefix = `${moment.space_id}/${moment.id}/`;
  if (!storagePath.startsWith(expectedPrefix) || storagePath.length <= expectedPrefix.length) {
    throw new HttpError(400, 'Invalid media storage path');
  }

  const mimeType = body.mimeType == null ? null : String(body.mimeType).slice(0, 128);
  if (mimeType && !['image/jpeg', 'image/png'].includes(mimeType)) {
    throw new HttpError(400, 'Unsupported media type');
  }

  const width = body.width == null ? null : Number(body.width);
  const height = body.height == null ? null : Number(body.height);
  const sortOrder = body.sortOrder == null ? 0 : Number(body.sortOrder);
  if (width != null && (!Number.isInteger(width) || width <= 0)) throw new HttpError(400, 'Invalid media width');
  if (height != null && (!Number.isInteger(height) || height <= 0)) throw new HttpError(400, 'Invalid media height');
  if (!Number.isInteger(sortOrder) || sortOrder < 0 || sortOrder > 99) throw new HttpError(400, 'Invalid media sort order');

  const row = {
    id: randomId('media'),
    moment_id: moment.id,
    storage_path: storagePath,
    mime_type: mimeType,
    width,
    height,
    sort_order: sortOrder,
    created_at: new Date().toISOString()
  };
  await insertRow('moment_media', row, 'Failed to register media');
  return serializeMedia(row);
}

async function deleteMoment(momentId, userId) {
  const rows = await selectRows('moments', { id: momentId }, { limit: 1 });
  const moment = rows[0];
  if (!moment) throw new HttpError(404, 'Moment not found');
  await assertMember(moment.space_id, userId);
  if (moment.author_id !== userId) throw new HttpError(403, 'Only the author can delete this moment');

  const mediaRows = await selectRows('moment_media', { moment_id: momentId }, {
    order: { column: 'sort_order', ascending: true }
  });
  if (mediaRows.length > 0) {
    await deleteRows('moment_media', { moment_id: momentId }, 'Failed to delete moment media metadata');
  }
  await deleteRows('moments', { id: momentId }, 'Failed to delete moment');
  return { deleted: true, deletedMediaCount: mediaRows.length };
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
    const rows = await selectRows('invitations', { code: candidate, status: 'active' }, { limit: 1 });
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
  const rows = await selectRows('invitations', { code: code.toUpperCase(), status: 'active' }, { limit: 1 });
  const invitation = rows[0];
  if (!invitation) throw new HttpError(404, 'Invite code not found');

  if (new Date(invitation.expires_at).getTime() <= Date.now()) {
    await updateRows('invitations', { status: 'expired' }, { id: invitation.id }, 'Failed to expire invitation');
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

  await updateRows('invitations', {
    status: 'used',
    used_by: userId,
    used_at: new Date().toISOString()
  }, { id: invitation.id }, 'Failed to consume invitation');

  const space = await getSpace(invitation.space_id);
  if (!space) throw new HttpError(404, 'Space not found');
  if (space.kind !== 'shared') {
    await updateRows('spaces', { kind: 'shared', updated_at: new Date().toISOString() }, { id: invitation.space_id }, 'Failed to update shared space');
    space.kind = 'shared';
  }
  return serializeSpace(space, await memberCount(space.id));
}

function nextMonthStart(year, month) {
  const d = new Date(Date.UTC(year, month, 1));
  return d.toISOString().slice(0, 10);
}

function serializeGardenEntry(row, media = []) {
  return {
    id: row.id,
    ts: Number(row.ts),
    day: String(row.day).slice(0, 10),
    text: row.content || '',
    author: row.author || '',
    deletedAt: row.deleted_at == null ? 0 : Number(row.deleted_at),
    deletedBy: row.deleted_by || '',
    images: media.map((item) => item.original_path),
    imageMeta: media.map((item) => ({
      path: item.original_path,
      capturedAt: item.captured_at || null,
      mimeType: item.mime_type || null
    }))
  };
}

async function listGardenNotes(url) {
  const query = { select: '*', order: 'day.desc,ts.desc', limit: 1000 };
  const month = url.searchParams.get('month');
  const day = url.searchParams.get('day');
  if (day) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(day)) throw new HttpError(400, 'Invalid day');
    query.day = `eq.${day}`;
  } else if (month) {
    const match = month.match(/^(\d{4})-(\d{2})$/);
    if (!match) throw new HttpError(400, 'Invalid month');
    const year = Number(match[1]);
    const monthNumber = Number(match[2]);
    if (monthNumber < 1 || monthNumber > 12) throw new HttpError(400, 'Invalid month');
    const start = `${match[1]}-${match[2]}-01`;
    const end = nextMonthStart(year, monthNumber);
    query.and = `(day.gte.${start},day.lt.${end})`;
  }
  const rows = await rdbRequest('garden_entries', { query });
  if (!Array.isArray(rows)) throw new HttpError(500, 'Unexpected garden database response');
  const ids = rows.map((row) => row.id);
  let mediaRows = [];
  if (ids.length) {
    mediaRows = await rdbRequest('garden_media', { query: { select: '*', entry_id: inList(ids), order: 'sort_order.asc' } });
    if (!Array.isArray(mediaRows)) throw new HttpError(500, 'Unexpected garden media response');
  }
  const byEntry = new Map();
  for (const media of mediaRows) {
    const list = byEntry.get(media.entry_id) || [];
    list.push(media);
    byEntry.set(media.entry_id, list);
  }
  return rows.map((row) => serializeGardenEntry(row, byEntry.get(row.id) || []));
}

async function importGarden(body) {
  const rawEntries = Array.isArray(body.entries) ? body.entries : [];
  const rawMedia = Array.isArray(body.media) ? body.media : [];
  if (rawEntries.length > 500 || rawMedia.length > 2000) throw new HttpError(413, 'Garden import batch too large');
  const entries = rawEntries.map((item) => ({
    id: String(item.id || ''),
    ts: Number(item.ts),
    day: String(item.day || ''),
    month_key: String(item.day || '').slice(0, 7),
    content: String(item.text || ''),
    author: item.author ? String(item.author).slice(0, 80) : null,
    deleted_at: item.deletedAt ? Number(item.deletedAt) : null,
    deleted_by: item.deletedBy ? String(item.deletedBy).slice(0, 80) : null,
    source_path: item.sourcePath ? String(item.sourcePath) : null,
    updated_at: new Date().toISOString()
  }));
  for (const item of entries) {
    if (!item.id || !Number.isFinite(item.ts) || !/^\d{4}-\d{2}-\d{2}$/.test(item.day)) throw new HttpError(400, 'Invalid garden entry');
  }
  const media = rawMedia.map((item) => ({
    id: String(item.id || ''),
    entry_id: String(item.entryId || ''),
    storage_path: String(item.storagePath || ''),
    original_path: String(item.originalPath || ''),
    mime_type: item.mimeType ? String(item.mimeType).slice(0, 128) : null,
    captured_at: item.capturedAt || null,
    sort_order: Number.isInteger(Number(item.sortOrder)) ? Number(item.sortOrder) : 0
  }));
  for (const item of media) {
    if (!item.id || !item.entry_id || !item.storage_path || !item.original_path) throw new HttpError(400, 'Invalid garden media');
  }
  await upsertRows('garden_entries', entries, 'id');
  await upsertRows('garden_media', media, 'id');
  return { entries: entries.length, media: media.length };
}

function normalizeGatewayPath(pathname) {
  const withoutTrailingSlash = pathname.replace(/\/$/, '') || '/';
  if (withoutTrailingSlash === '/moments') return '/';
  if (withoutTrailingSlash.startsWith('/moments/')) return withoutTrailingSlash.slice('/moments'.length) || '/';
  return withoutTrailingSlash;
}

async function router(req, res) {
  const url = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
  const path = normalizeGatewayPath(url.pathname);

  if (req.method === 'GET' && path === '/health') {
    return sendJson(res, 200, { data: { ok: true, envId: ENV_ID, database: 'postgresql' } });
  }

  if (path.startsWith('/v1/garden/')) {
    await requireGardenService(req);
    if (req.method === 'GET' && path === '/v1/garden/notes') {
      return sendJson(res, 200, { data: await listGardenNotes(url) });
    }
    if (req.method === 'POST' && path === '/v1/garden/import') {
      return sendJson(res, 200, { data: await importGarden(await readJson(req)) });
    }
    if (req.method === 'POST' && path === '/v1/garden/media/sign') {
      const body = await readJson(req);
      return sendJson(res, 200, { data: { url: await signGardenObject(body.storagePath, 900) } });
    }
    if (req.method === 'POST' && path === '/v1/garden/media/exists') {
      const body = await readJson(req);
      return sendJson(res, 200, { data: { exists: await gardenObjectExists(body.storagePath) } });
    }
    if (req.method === 'POST' && path === '/v1/garden/media/upload') {
      const storagePath = url.searchParams.get('path') || '';
      const mimeType = String(req.headers['content-type'] || '').split(';')[0].trim().toLowerCase();
      const bytes = await readBuffer(req);
      return sendJson(res, 200, { data: await uploadGardenObject(storagePath, mimeType, bytes) });
    }
    throw new HttpError(404, 'Not found');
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

  const mediaMatch = path.match(/^\/v1\/moments\/([^/]+)\/media$/);
  if (mediaMatch && req.method === 'POST') {
    const body = await readJson(req);
    return sendJson(res, 201, { data: await registerMomentMedia(mediaMatch[1], userId, body) });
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
