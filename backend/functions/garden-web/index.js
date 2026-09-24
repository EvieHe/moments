'use strict';

const http = require('http');
const crypto = require('crypto');

const PORT = Number(process.env.PORT || 9000);
const ENV_ID = process.env.CLOUDBASE_ENV_ID || 'moments1-d0ginpt1r80945f2c';
const SERVICE_API_KEY = process.env.CLOUDBASE_APIKEY;
const SITE_PASS = process.env.GARDEN_SITE_PASS;
const SESSION_SECRET = process.env.GARDEN_SESSION_SECRET;
const GATEWAY = `https://${ENV_ID}.api.tcloudbasegateway.com`;
const USERS = new Set(['Theo', 'Evie']);
const SESSION_TTL = 60 * 60 * 24 * 30;

if (!SERVICE_API_KEY) throw new Error('CLOUDBASE_APIKEY is required');
if (!SITE_PASS) throw new Error('GARDEN_SITE_PASS is required');
if (!SESSION_SECRET) throw new Error('GARDEN_SESSION_SECRET is required');

class HttpError extends Error {
  constructor(status, message) { super(message); this.status = status; }
}

function json(res, status, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    'content-type': 'application/json; charset=utf-8',
    'content-length': Buffer.byteLength(body),
    'cache-control': 'no-store'
  });
  res.end(body);
}

async function readJson(req) {
  const chunks = [];
  let total = 0;
  for await (const chunk of req) {
    total += chunk.length;
    if (total > 1024 * 1024) throw new HttpError(413, 'Request too large');
    chunks.push(chunk);
  }
  if (!chunks.length) return {};
  try { return JSON.parse(Buffer.concat(chunks).toString('utf8')); }
  catch { throw new HttpError(400, 'Invalid JSON'); }
}

async function readBytes(req, maxBytes = 8 * 1024 * 1024) {
  const chunks = [];
  let total = 0;
  for await (const chunk of req) {
    total += chunk.length;
    if (total > maxBytes) throw new HttpError(413, 'Request too large');
    chunks.push(chunk);
  }
  return Buffer.concat(chunks);
}


function b64url(input) {
  return Buffer.from(input).toString('base64url');
}
function sign(value) {
  return crypto.createHmac('sha256', SESSION_SECRET).update(value).digest('base64url');
}
function issueToken(user) {
  const payload = b64url(JSON.stringify({ user, exp: Math.floor(Date.now()/1000) + SESSION_TTL }));
  return `${payload}.${sign(payload)}`;
}
function verifyToken(token) {
  const [payload, sig] = String(token || '').split('.');
  if (!payload || !sig) return null;
  const expected = sign(payload);
  const a = Buffer.from(sig), b = Buffer.from(expected);
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) return null;
  try {
    const data = JSON.parse(Buffer.from(payload, 'base64url').toString('utf8'));
    if (!USERS.has(data.user) || !data.exp || data.exp < Math.floor(Date.now()/1000)) return null;
    return data;
  } catch { return null; }
}
function session(req) {
  const auth = String(req.headers.authorization || '');
  const match = auth.match(/^Bearer\s+(.+)$/i);
  return match ? verifyToken(match[1]) : null;
}
function requireSession(req) {
  const s = session(req);
  if (!s) throw new HttpError(401, 'Authentication required');
  return s;
}

async function parseJson(response) {
  const text = await response.text();
  if (!text) return null;
  try { return JSON.parse(text); } catch { return { message: text }; }
}
function rdbUrl(table, query={}) {
  const url = new URL(`${GATEWAY}/v1/rdb/rest/${encodeURIComponent(table)}`);
  for (const [k,v] of Object.entries(query)) if (v != null) url.searchParams.set(k, String(v));
  return url;
}
async function rdb(table, query={}) {
  let response;
  try {
    response = await fetch(rdbUrl(table, query), {
      headers: { authorization: `Bearer ${SERVICE_API_KEY}`, accept: 'application/json' }
    });
  } catch {
    throw new HttpError(503, 'Database unavailable');
  }
  const payload = await parseJson(response);
  if (!response.ok) throw new HttpError(502, payload?.message || 'Database query failed');
  if (!Array.isArray(payload)) throw new HttpError(502, 'Unexpected database response');
  return payload;
}
function inList(values) { return `in.(${values.join(',')})`; }
function nextMonth(year, month) {
  return new Date(Date.UTC(year, month, 1)).toISOString().slice(0,10);
}

async function listNotes(url) {
  const query = { select:'*', order:'day.desc,ts.desc', limit:1000 };
  const day = url.searchParams.get('index') || url.searchParams.get('day');
  const rawMonth = url.searchParams.get('month');
  const month = rawMonth ? String(rawMonth).trim().slice(0, 7) : null;
  if (day) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(day)) throw new HttpError(400, 'Invalid day');
    query.day = `eq.${day}`;
  } else if (month) {
    const m = month.match(/^(\d{4})-(\d{2})$/);
    if (!m) throw new HttpError(400, 'Invalid month');
    const n = Number(m[2]);
    if (n < 1 || n > 12) throw new HttpError(400, 'Invalid month');
    query.month_key = `eq.${month}`;
  }
  const rows = await rdb('garden_entries', query);
  const ids = rows.map(r => r.id);
  const media = ids.length ? await rdb('garden_media', { select:'*', entry_id:inList(ids), order:'sort_order.asc' }) : [];
  const signed = new Map();
  await Promise.all(media.map(async item => {
    try { signed.set(item.original_path, await signAsset(item.storage_path)); }
    catch (error) { console.warn('Failed to sign garden media', item.storage_path, error?.message || error); }
  }));
  const byEntry = new Map();
  for (const item of media) {
    const list = byEntry.get(item.entry_id) || [];
    list.push(item); byEntry.set(item.entry_id, list);
  }
  return rows.map(row => {
    const m = byEntry.get(row.id) || [];
    const available = m.filter(x => signed.get(x.original_path));
    return {
      id: row.id,
      ts: Number(row.ts),
      day: String(row.day).slice(0,10),
      text: row.content || '',
      author: row.author || '',
      deletedAt: row.deleted_at == null ? 0 : Number(row.deleted_at),
      deletedBy: row.deleted_by || '',
      images: available.map(x => x.original_path),
      imageMeta: available.map(x => ({
        path: x.original_path,
        url: signed.get(x.original_path),
        capturedAt: x.captured_at || null,
        mimeType: x.mime_type || null
      }))
    };
  });
}

async function signAsset(path) {
  if (!/^notes\/[A-Za-z0-9._/-]+$/.test(path) || path.includes('..')) throw new HttpError(400,'Invalid asset path');
  const encoded = path.split('/').map(encodeURIComponent).join('/');
  let response;
  try {
    response = await fetch(`${GATEWAY}/v1/storages/object/sign/garden-media/${encoded}`, {
      method:'POST',
      headers: {
        authorization:`Bearer ${SERVICE_API_KEY}`,
        'content-type':'application/json',
        accept:'application/json'
      },
      body: JSON.stringify({ expiresIn: 900 })
    });
  } catch { throw new HttpError(503,'Storage unavailable'); }
  const payload = await parseJson(response);
  if (!response.ok) throw new HttpError(502,'Failed to sign asset');
  const url = payload?.fullSignedURL || payload?.fullSignedUrl || payload?.url ||
    payload?.signedURL || payload?.signedUrl || payload?.data?.fullSignedURL ||
    payload?.data?.fullSignedUrl || payload?.data?.url || payload?.data?.signedURL || payload?.data?.signedUrl;
  if (!url) throw new HttpError(502,'Signed URL missing');
  return url;
}

const SITE_ASSET_NAMES = new Set(['hero-main.webp','world-section.webp','visual-reference.webp']);

function publicSiteAssetUrl(name) {
  return `${GATEWAY}/v1/storages/object/garden-site-assets/${encodeURIComponent(name)}`;
}

async function uploadSiteAsset(req, url, currentUser) {
  if (currentUser.user !== 'Evie') throw new HttpError(403, 'Evie only');
  const name = String(url.searchParams.get('name') || '');
  if (!SITE_ASSET_NAMES.has(name)) throw new HttpError(400, 'Invalid asset name');

  const bytes = await readBytes(req);
  if (!bytes.length) throw new HttpError(400, 'Empty asset');
  const contentType = String(req.headers['content-type'] || '');
  if (contentType !== 'image/webp') throw new HttpError(415, 'Site assets must be WebP');

  const objectUrl = publicSiteAssetUrl(name);
  const upload = async () => fetch(objectUrl, {
    method: 'POST',
    headers: {
      authorization: `Bearer ${SERVICE_API_KEY}`,
      'content-type': 'image/webp',
      accept: 'application/json'
    },
    body: bytes
  });

  let response = await upload();
  if (response.status === 409) {
    const remove = await fetch(objectUrl, {
      method: 'DELETE',
      headers: { authorization: `Bearer ${SERVICE_API_KEY}`, accept: 'application/json' }
    });
    if (!remove.ok && remove.status !== 404) throw new HttpError(502, 'Failed to replace site asset');
    response = await upload();
  }
  const payload = await parseJson(response);
  if (!response.ok) throw new HttpError(502, payload?.message || 'Failed to upload site asset');
  return { name, bytes: bytes.length, url: objectUrl };
}

function normalize(pathname) {
  const p = pathname.replace(/\/$/,'') || '/';
  if (p === '/garden-api') return '/';
  if (p.startsWith('/garden-api/')) return p.slice('/garden-api'.length) || '/';
  return p;
}

async function router(req,res) {
  if (req.method === 'OPTIONS') {
    res.writeHead(204);
    return res.end();
  }
  const url = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
  const path = normalize(url.pathname);

  if (req.method === 'GET' && path === '/health') return json(res,200,{ok:true,service:'garden-web'});

  if (req.method === 'POST' && path === '/login') {
    const body = await readJson(req);
    const user = String(body.user || '');
    const pass = String(body.pass || '');
    if (!USERS.has(user) || pass !== SITE_PASS) throw new HttpError(401,'Invalid credentials');
    return json(res,200,{ok:true,user,token:issueToken(user),expiresIn:SESSION_TTL});
  }

  if (req.method === 'GET' && path === '/session') {
    const s = requireSession(req);
    return json(res,200,{ok:true,user:s.user});
  }

  const currentUser = requireSession(req);

  if (req.method === 'POST' && path === '/site-assets') {
    return json(res,200,{ok:true,data:await uploadSiteAsset(req,url,currentUser)});
  }

  if (req.method === 'GET' && (path === '/notes' || path === '/v1/notes')) {
    return json(res,200,{ok:true,items:await listNotes(url),source:'cloudbase'});
  }
  if (req.method === 'GET' && (path === '/date-ideas' || path === '/v1/date-ideas')) {
    return json(res,200,{ok:true,items:[]});
  }
  if (req.method === 'GET' && (path === '/asset' || path === '/v1/assets')) {
    const pathValue = url.searchParams.get('path') || '';
    return json(res,200,{ok:true,url:await signAsset(pathValue)});
  }

  throw new HttpError(404,'Not found');
}

const server = http.createServer(async (req,res)=>{
  try { await router(req,res); }
  catch (error) {
    const status = error instanceof HttpError ? error.status : 500;
    if (status >= 500) console.error(error);
    json(res,status,{error:{message:error instanceof HttpError ? error.message : 'Internal server error'}});
  }
});
server.listen(PORT,'0.0.0.0',()=>console.log(`garden-web listening on ${PORT}`));
