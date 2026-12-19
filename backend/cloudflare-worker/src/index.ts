import { authenticateRequest, verifyFirebaseJwt } from './auth';
import { applyCorsHeaders, handleCorsPreflight } from './cors';
import { FirestoreClient, FirestoreHttpError } from './firestore';
import type {
  CatalogSnapshot,
  Env,
  MaterialFormat,
  StorageLedger,
  TokenVerifier,
} from './types';

const MAX_FILE_BYTES = 26_214_400; // 25 MiB
const MAX_THUMB_BYTES = 262_144; // 256 KiB
const DEFAULT_MAX_STORAGE_BYTES = 9_500_000_000; // 9.5 GB (< 10 GB free tier)
const DEFAULT_MAX_MONTHLY_WRITES = 800_000; // (< 1M Class A free tier)
const CATALOG_SNAPSHOT_KEY = 'catalog/snapshot.json';
const USAGE_LEDGER_KEY = 'usage/ledger.json';

interface AllowedFileSpec {
  ext: string;
  mimeType: string;
  format: MaterialFormat;
}

const ALLOWED_EXT_MAP: Record<string, AllowedFileSpec> = {
  pdf: { ext: 'pdf', mimeType: 'application/pdf', format: 'pdf' },
  jpg: { ext: 'jpg', mimeType: 'image/jpeg', format: 'image' },
  jpeg: { ext: 'jpg', mimeType: 'image/jpeg', format: 'image' },
  png: { ext: 'png', mimeType: 'image/png', format: 'image' },
  webp: { ext: 'webp', mimeType: 'image/webp', format: 'image' },
  ppt: { ext: 'ppt', mimeType: 'application/vnd.ms-powerpoint', format: 'office' },
  pptx: {
    ext: 'pptx',
    mimeType:
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    format: 'office',
  },
  doc: { ext: 'doc', mimeType: 'application/msword', format: 'office' },
  docx: {
    ext: 'docx',
    mimeType:
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    format: 'office',
  },
  txt: { ext: 'txt', mimeType: 'text/plain; charset=utf-8', format: 'text' },
  md: { ext: 'md', mimeType: 'text/markdown; charset=utf-8', format: 'text' },
};

const DEFAULT_SCHOOLS = [
  { id: 'school_cse', title: 'School of Computer Science & Engineering', shortName: 'CSE & IT', order: 1 },
  { id: 'school_ece', title: 'School of Electronics & Electrical Engineering', shortName: 'ECE & EE', order: 2 },
  { id: 'school_me', title: 'School of Mechanical Engineering', shortName: 'Mechanical', order: 3 },
  { id: 'school_ce', title: 'School of Civil Engineering', shortName: 'Civil', order: 4 },
  { id: 'school_ca', title: 'School of Computer Applications', shortName: 'Computer Apps', order: 5 },
  { id: 'school_biz', title: 'Lovely School of Business & Management', shortName: 'Business', order: 6 },
  { id: 'school_sci', title: 'School of Basic & Applied Sciences', shortName: 'Sciences', order: 7 },
  { id: 'school_agri', title: 'School of Agriculture', shortName: 'Agriculture', order: 8 },
  { id: 'school_bio', title: 'School of Bioengineering & Biosciences', shortName: 'Bio & Food', order: 9 },
  { id: 'school_law', title: 'School of Law & Public Policy', shortName: 'Law', order: 10 },
  { id: 'school_design', title: 'School of Design & Architecture', shortName: 'Design & Arch', order: 11 },
  { id: 'school_hum', title: 'School of Humanities, Languages & Skills', shortName: 'Skills & Humanities', order: 12 },
];

function startsWithBytes(bytes: Uint8Array, prefix: number[]): boolean {
  if (bytes.byteLength < prefix.length) return false;
  for (let i = 0; i < prefix.length; i++) {
    if (bytes[i] !== prefix[i]) return false;
  }
  return true;
}

function isValidFileContent(bytes: Uint8Array, spec: AllowedFileSpec): boolean {
  switch (spec.ext) {
    case 'pdf':
      return startsWithBytes(bytes, [0x25, 0x50, 0x44, 0x46, 0x2d]); // %PDF-
    case 'jpg':
      return startsWithBytes(bytes, [0xff, 0xd8, 0xff]);
    case 'png':
      return startsWithBytes(bytes, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    case 'webp':
      return (
        startsWithBytes(bytes, [0x52, 0x49, 0x46, 0x46]) &&
        bytes.byteLength >= 12 &&
        bytes[8] === 0x57 &&
        bytes[9] === 0x45 &&
        bytes[10] === 0x42 &&
        bytes[11] === 0x50
      );
    case 'pptx':
    case 'docx':
      return (
        startsWithBytes(bytes, [0x50, 0x4b, 0x03, 0x04]) ||
        startsWithBytes(bytes, [0x50, 0x4b, 0x05, 0x06])
      ); // ZIP container
    case 'ppt':
    case 'doc':
      return startsWithBytes(bytes, [0xd0, 0xcf, 0x11, 0xe0, 0xa1, 0xb1, 0x1a, 0xe1]); // OLE2
    case 'txt':
    case 'md': {
      // Reject binary files containing null bytes in the first 4 KiB
      const limit = Math.min(bytes.byteLength, 4096);
      for (let i = 0; i < limit; i++) {
        if (bytes[i] === 0x00) return false;
      }
      return true;
    }
    default:
      return false;
  }
}

function resolveUploadSpec(request: Request, forcePdf = false): AllowedFileSpec | null {
  if (forcePdf) return ALLOWED_EXT_MAP.pdf;
  const rawExt = (request.headers.get('X-File-Ext') ?? '')
    .toLowerCase()
    .replace(/^\./, '')
    .trim();
  if (rawExt && ALLOWED_EXT_MAP[rawExt]) {
    return ALLOWED_EXT_MAP[rawExt];
  }
  const contentType = (request.headers.get('Content-Type') ?? '')
    .split(';')[0]
    .trim()
    .toLowerCase();
  for (const spec of Object.values(ALLOWED_EXT_MAP)) {
    if (spec.mimeType.split(';')[0].trim().toLowerCase() === contentType) {
      return spec;
    }
  }
  return null;
}

function inferExtFromKey(r2Key: string): string {
  const idx = r2Key.lastIndexOf('.');
  if (idx < 0 || idx === r2Key.length - 1) return 'pdf';
  return r2Key.substring(idx + 1).toLowerCase();
}

function sanitizeDownloadFilename(rawTitle: string, ext: string): string {
  const base = rawTitle
    .replace(/[^a-zA-Z0-9._ -]+/g, '')
    .trim()
    .replace(/\s+/g, '_')
    .slice(0, 80);
  const safeBase = base || 'lpu-notes-file';
  const safeExt = ext.replace(/[^a-z0-9]/gi, '').toLowerCase();
  return safeExt ? `${safeBase}.${safeExt}` : safeBase;
}

function currentYearMonth(): string {
  return new Date().toISOString().slice(0, 7);
}

async function readUsageLedger(bucket: R2Bucket): Promise<StorageLedger> {
  const month = currentYearMonth();
  const obj = await bucket.get(USAGE_LEDGER_KEY);
  if (!obj) {
    return { month, totalBytes: 0, monthlyWrites: 0 };
  }
  try {
    const parsed = JSON.parse(
      new TextDecoder().decode(await obj.arrayBuffer()),
    ) as Partial<StorageLedger>;
    const sameMonth = parsed.month === month;
    return {
      month,
      totalBytes: Math.max(0, Number(parsed.totalBytes ?? 0)),
      monthlyWrites: sameMonth
        ? Math.max(0, Number(parsed.monthlyWrites ?? 0))
        : 0,
    };
  } catch {
    return { month, totalBytes: 0, monthlyWrites: 0 };
  }
}

async function writeUsageLedger(
  bucket: R2Bucket,
  ledger: StorageLedger,
): Promise<void> {
  await bucket.put(USAGE_LEDGER_KEY, JSON.stringify(ledger), {
    httpMetadata: { contentType: 'application/json; charset=utf-8' },
  });
}

export interface HandlerDependencies {
  verifyToken?: TokenVerifier;
  fetchFn?: typeof fetch;
}

function jsonResponse(
  body: unknown,
  status: number,
  request: Request,
  env: Env,
  extraHeaders?: Record<string, string>,
): Response {
  const headers = new Headers({
    'Content-Type': 'application/json; charset=utf-8',
    ...extraHeaders,
  });
  applyCorsHeaders(headers, request, env.ALLOWED_ORIGINS);
  return new Response(JSON.stringify(body), { status, headers });
}

async function computeSha256Hex(buffer: ArrayBuffer): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', buffer);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

function sanitizeId(raw: string): string | null {
  const clean = raw.trim();
  if (!/^[a-zA-Z0-9_-]{4,80}$/.test(clean)) return null;
  return clean;
}

function parseByteRange(
  rangeHeader: string | null,
  totalSize: number,
): { offset: number; length: number; end: number } | null {
  if (!rangeHeader) return null;
  const match = /^bytes=(\d+)-(\d*)$/.exec(rangeHeader.trim());
  if (!match) return null;
  const start = Number(match[1]);
  const rawEnd = match[2] ? Number(match[2]) : totalSize - 1;
  if (
    !Number.isFinite(start) ||
    !Number.isFinite(rawEnd) ||
    start < 0 ||
    start >= totalSize ||
    rawEnd < start
  ) {
    return null;
  }
  const end = Math.min(rawEnd, totalSize - 1);
  return { offset: start, length: end - start + 1, end };
}

export function createHandler(deps: HandlerDependencies = {}) {
  const tokenVerifier = deps.verifyToken ?? verifyFirebaseJwt;
  const fetchFn: typeof fetch =
    deps.fetchFn ?? ((input, init) => globalThis.fetch(input, init));

  return {
    async fetch(request: Request, env: Env): Promise<Response> {
      if (request.method === 'OPTIONS') {
        return handleCorsPreflight(request, env.ALLOWED_ORIGINS);
      }

      const url = new URL(request.url);
      const path = url.pathname;

      try {
        // 1. Health check
        if (path === '/health' && request.method === 'GET') {
          return jsonResponse(
            { ok: true, service: 'lpu-notes-worker' },
            200,
            request,
            env,
          );
        }

        // 2. Public edge-cached catalog snapshot (0 Firestore reads for guests)
        if (path === '/v1/catalog/snapshot' && request.method === 'GET') {
          const object = await env.NOTES_BUCKET.get(CATALOG_SNAPSHOT_KEY);
          if (!object) {
            return jsonResponse(
              { error: 'Catalog snapshot not published yet' },
              404,
              request,
              env,
            );
          }

          const ifNoneMatch = request.headers.get('If-None-Match');
          if (ifNoneMatch && ifNoneMatch === object.httpEtag) {
            const headers = new Headers({ ETag: object.httpEtag });
            applyCorsHeaders(headers, request, env.ALLOWED_ORIGINS);
            return new Response(null, { status: 304, headers });
          }

          const headers = new Headers({
            'Content-Type': 'application/json; charset=utf-8',
            'Cache-Control': 'public, max-age=300, stale-while-revalidate=3600',
            ETag: object.httpEtag,
          });
          applyCorsHeaders(headers, request, env.ALLOWED_ORIGINS);
          return new Response(object.body, { status: 200, headers });
        }

        // All routes below require valid Firebase Auth ID Token
        let authUser;
        try {
          authUser = await authenticateRequest(
            request,
            env.FIREBASE_PROJECT_ID,
            tokenVerifier,
          );
        } catch (authErr) {
          const message =
            authErr instanceof Error ? authErr.message : 'Unauthorized';
          return jsonResponse({ error: message }, 401, request, env);
        }
        const firestore = new FirestoreClient(env.FIREBASE_PROJECT_ID, fetchFn);

        // 3. Publish authoritative flat v2 catalog snapshot from Firestore -> R2 (mod/admin)
        if (path === '/v1/catalog/publish' && request.method === 'POST') {
          const role = await firestore.getUserRole(authUser.uid, authUser.idToken);
          if (role !== 'admin' && role !== 'moderator') {
            return jsonResponse({ error: 'Forbidden' }, 403, request, env);
          }

          const [courses, curricula] = await Promise.all([
            firestore.listVisibleCourses(authUser.idToken),
            firestore.listVisibleCurricula(authUser.idToken),
          ]);
          const version = Date.now();
          const snapshot: CatalogSnapshot = {
            version,
            schema: 'flat_courses_v2',
            updatedAt: new Date(version).toISOString(),
            courseCount: courses.length,
            curriculumCount: curricula.length,
            nodeCount: courses.length,
            schools: DEFAULT_SCHOOLS,
            courses,
            curricula,
          };

          const payload = JSON.stringify(snapshot);
          await env.NOTES_BUCKET.put(CATALOG_SNAPSHOT_KEY, payload, {
            httpMetadata: { contentType: 'application/json; charset=utf-8' },
          });

          await firestore.commitPatch(
            'catalogMeta/current',
            {
              snapshotVersion: version,
              schemaVersion: 2,
              nodeCount: courses.length,
              publishedBy: authUser.uid,
            },
            authUser.idToken,
            ['updatedAt'],
          );

          return jsonResponse(
            {
              ok: true,
              version,
              courseCount: courses.length,
              curriculumCount: curricula.length,
              nodeCount: courses.length,
            },
            200,
            request,
            env,
          );
        }

        // 4. Upload study document into R2 pending/ (multi-format + /pdf alias)
        if (
          (path === '/v1/uploads/file' || path === '/v1/uploads/pdf') &&
          request.method === 'POST'
        ) {
          const rawId =
            request.headers.get('X-Material-Id') ?? crypto.randomUUID();
          const materialId = sanitizeId(rawId);
          if (!materialId) {
            return jsonResponse(
              { error: 'Invalid X-Material-Id' },
              400,
              request,
              env,
            );
          }

          const spec = resolveUploadSpec(request, path === '/v1/uploads/pdf');
          if (!spec) {
            return jsonResponse(
              {
                error:
                  'Unsupported file type. Allowed: pdf, jpg, jpeg, png, webp, ppt, pptx, doc, docx, txt, md',
              },
              400,
              request,
              env,
            );
          }

          const bodyBuffer = await request.arrayBuffer();
          if (bodyBuffer.byteLength === 0 || bodyBuffer.byteLength > MAX_FILE_BYTES) {
            return jsonResponse(
              { error: 'File must be between 1 byte and 25 MiB' },
              413,
              request,
              env,
            );
          }

          const bytes = new Uint8Array(bodyBuffer);
          if (!isValidFileContent(bytes, spec)) {
            return jsonResponse(
              { error: `Invalid file content for .${spec.ext}` },
              400,
              request,
              env,
            );
          }

          const maxStorageBytes = Number(
            env.MAX_STORAGE_BYTES ?? DEFAULT_MAX_STORAGE_BYTES,
          );
          const maxMonthlyWrites = Number(
            env.MAX_MONTHLY_WRITES ?? DEFAULT_MAX_MONTHLY_WRITES,
          );
          const ledger = await readUsageLedger(env.NOTES_BUCKET);
          if (ledger.totalBytes + bodyBuffer.byteLength > maxStorageBytes) {
            return jsonResponse(
              {
                error:
                  'Storage safety cap reached to stay within the free R2 allowance.',
              },
              507,
              request,
              env,
            );
          }
          if (ledger.monthlyWrites >= maxMonthlyWrites) {
            return jsonResponse(
              {
                error:
                  'Monthly write safety cap reached to stay within the free R2 allowance.',
              },
              429,
              request,
              env,
            );
          }

          const sha256 = await computeSha256Hex(bodyBuffer);
          const r2Key = `pending/${authUser.uid}/${materialId}.${spec.ext}`;
          await env.NOTES_BUCKET.put(r2Key, bodyBuffer, {
            httpMetadata: { contentType: spec.mimeType },
            customMetadata: {
              uploaderUid: authUser.uid,
              sha256,
              materialId,
              format: spec.format,
              fileExt: spec.ext,
            },
          });

          await writeUsageLedger(env.NOTES_BUCKET, {
            month: ledger.month,
            totalBytes: ledger.totalBytes + bodyBuffer.byteLength,
            monthlyWrites: ledger.monthlyWrites + 2,
          });

          return jsonResponse(
            {
              ok: true,
              materialId,
              r2Key,
              sha256,
              sizeBytes: bodyBuffer.byteLength,
              format: spec.format,
              mimeType: spec.mimeType,
              fileExt: spec.ext,
            },
            201,
            request,
            env,
          );
        }

        if (path === '/v1/uploads/thumb' && request.method === 'POST') {
          const materialId = sanitizeId(
            request.headers.get('X-Material-Id') ?? '',
          );
          if (!materialId) {
            return jsonResponse(
              { error: 'Missing or invalid X-Material-Id' },
              400,
              request,
              env,
            );
          }

          const bodyBuffer = await request.arrayBuffer();
          if (
            bodyBuffer.byteLength === 0 ||
            bodyBuffer.byteLength > MAX_THUMB_BYTES
          ) {
            return jsonResponse(
              { error: 'Thumbnail must be <= 256 KiB' },
              413,
              request,
              env,
            );
          }

          const contentType =
            request.headers.get('Content-Type') === 'image/webp'
              ? 'image/webp'
              : 'image/jpeg';
          const ext = contentType === 'image/webp' ? 'webp' : 'jpg';
          const thumbR2Key = `thumbs/${authUser.uid}/${materialId}.${ext}`;
          await env.NOTES_BUCKET.put(thumbR2Key, bodyBuffer, {
            httpMetadata: { contentType },
          });

          return jsonResponse(
            { ok: true, thumbR2Key, sizeBytes: bodyBuffer.byteLength },
            201,
            request,
            env,
          );
        }

        // 5. Stream or download authenticated material bytes from private R2
        const streamMatch = /^\/v1\/materials\/([a-zA-Z0-9_-]{4,80})\/stream$/.exec(
          path,
        );
        if (streamMatch && request.method === 'GET') {
          const materialId = streamMatch[1];
          const material = await firestore.getMaterial(
            materialId,
            authUser.idToken,
          );

          if (!material.r2Key) {
            return jsonResponse(
              { error: 'Material object key missing' },
              404,
              request,
              env,
            );
          }

          const fileExt =
            (material.fileExt || inferExtFromKey(material.r2Key)).toLowerCase();
          const spec = ALLOWED_EXT_MAP[fileExt];
          const contentType =
            material.mimeType || spec?.mimeType || 'application/octet-stream';
          const wantsDownload = url.searchParams.get('download') === '1';
          const downloadName = sanitizeDownloadFilename(
            material.title || material.originalFileName || materialId,
            fileExt,
          );

          const rangeHeader = request.headers.get('Range');
          if (rangeHeader) {
            const headObj = await env.NOTES_BUCKET.head(material.r2Key);
            if (!headObj) {
              return jsonResponse({ error: 'File not found' }, 404, request, env);
            }
            const parsedRange = parseByteRange(rangeHeader, headObj.size);
            if (!parsedRange) {
              return jsonResponse(
                { error: 'Invalid Range header' },
                416,
                request,
                env,
              );
            }
            const rangedObj = await env.NOTES_BUCKET.get(material.r2Key, {
              range: { offset: parsedRange.offset, length: parsedRange.length },
            });
            if (!rangedObj) {
              return jsonResponse({ error: 'File not found' }, 404, request, env);
            }
            const headers = new Headers({
              'Content-Type': contentType,
              'Cache-Control': 'private, no-store',
              'X-Content-Type-Options': 'nosniff',
              'Accept-Ranges': 'bytes',
              'Content-Range': `bytes ${parsedRange.offset}-${parsedRange.end}/${headObj.size}`,
              'Content-Length': String(parsedRange.length),
              'X-Material-Sha256': material.sha256,
            });
            if (wantsDownload) {
              headers.set(
                'Content-Disposition',
                `attachment; filename="${downloadName}"`,
              );
            }
            applyCorsHeaders(headers, request, env.ALLOWED_ORIGINS);
            return new Response(rangedObj.body, { status: 206, headers });
          }

          const object = await env.NOTES_BUCKET.get(material.r2Key);
          if (!object) {
            return jsonResponse({ error: 'File not found' }, 404, request, env);
          }

          const headers = new Headers({
            'Content-Type': contentType,
            'Cache-Control': 'private, no-store',
            'X-Content-Type-Options': 'nosniff',
            'Accept-Ranges': 'bytes',
            'Content-Length': String(object.size),
            'X-Material-Sha256': material.sha256,
          });
          if (wantsDownload) {
            headers.set(
              'Content-Disposition',
              `attachment; filename="${downloadName}"`,
            );
          }
          applyCorsHeaders(headers, request, env.ALLOWED_ORIGINS);
          return new Response(object.body, { status: 200, headers });
        }

        // 6. Moderate material (approve moves pending -> published; reject/archive deletes R2 object)
        const modMatch = /^\/v1\/materials\/([a-zA-Z0-9_-]{4,80})\/moderate$/.exec(
          path,
        );
        if (modMatch && request.method === 'POST') {
          const materialId = modMatch[1];
          const role = await firestore.getUserRole(authUser.uid, authUser.idToken);
          if (role !== 'admin' && role !== 'moderator') {
            return jsonResponse({ error: 'Forbidden' }, 403, request, env);
          }

          const body = (await request.json()) as {
            action?: 'approve' | 'reject' | 'archive';
            rejectionReason?: string;
          };

          if (
            body.action !== 'approve' &&
            body.action !== 'reject' &&
            body.action !== 'archive'
          ) {
            return jsonResponse(
              { error: 'Invalid action (expected approve | reject | archive)' },
              400,
              request,
              env,
            );
          }

          const material = await firestore.getMaterial(
            materialId,
            authUser.idToken,
          );

          if (body.action === 'approve') {
            const folderScope = material.courseCode || material.nodeId || 'general';
            const ext = (material.fileExt || inferExtFromKey(material.r2Key)).toLowerCase();
            const publishedKey = `published/${folderScope}/${materialId}.${ext}`;
            let activeKey = material.r2Key;

            if (material.r2Key !== publishedKey) {
              const sourceObj = await env.NOTES_BUCKET.get(material.r2Key);
              if (!sourceObj) {
                return jsonResponse(
                  { error: 'Source file missing in R2' },
                  404,
                  request,
                  env,
                );
              }
              const bytes = await sourceObj.arrayBuffer();
              const spec = ALLOWED_EXT_MAP[ext];
              await env.NOTES_BUCKET.put(publishedKey, bytes, {
                httpMetadata: {
                  contentType:
                    material.mimeType || spec?.mimeType || 'application/octet-stream',
                },
                customMetadata: {
                  sha256: material.sha256,
                  materialId,
                },
              });
              await env.NOTES_BUCKET.delete(material.r2Key);
              activeKey = publishedKey;
            }

            await firestore.commitPatch(
              `materials/${materialId}`,
              {
                status: 'published',
                r2Key: activeKey,
                reviewedBy: authUser.uid,
                rejectionReason: null,
              },
              authUser.idToken,
              ['updatedAt'],
            );

            return jsonResponse(
              { ok: true, status: 'published', r2Key: activeKey },
              200,
              request,
              env,
            );
          }

          // Reject or Archive -> free R2 storage immediately and reclaim ledger quota
          if (material.r2Key) {
            await env.NOTES_BUCKET.delete(material.r2Key);
          }
          if (material.thumbR2Key) {
            await env.NOTES_BUCKET.delete(material.thumbR2Key);
          }
          const ledger = await readUsageLedger(env.NOTES_BUCKET);
          await writeUsageLedger(env.NOTES_BUCKET, {
            month: ledger.month,
            totalBytes: Math.max(0, ledger.totalBytes - material.sizeBytes),
            monthlyWrites: ledger.monthlyWrites + 2,
          });

          const nextStatus = body.action === 'reject' ? 'rejected' : 'archived';
          await firestore.commitPatch(
            `materials/${materialId}`,
            {
              status: nextStatus,
              reviewedBy: authUser.uid,
              rejectionReason:
                typeof body.rejectionReason === 'string'
                  ? body.rejectionReason.slice(0, 500)
                  : null,
            },
            authUser.idToken,
            ['updatedAt'],
          );

          return jsonResponse(
            { ok: true, status: nextStatus, deletedFromR2: true },
            200,
            request,
            env,
          );
        }

        return jsonResponse({ error: 'Not Found' }, 404, request, env);
      } catch (err) {
        if (err instanceof FirestoreHttpError) {
          const status = err.status === 404 ? 404 : err.status === 403 ? 403 : 502;
          return jsonResponse({ error: err.message }, status, request, env);
        }
        const message =
          err instanceof Error ? err.message : 'Unauthorized or server error';
        const isAuthErr =
          message.includes('Authorization') ||
          message.includes('token') ||
          message.includes('signature');
        return jsonResponse(
          { error: message },
          isAuthErr ? 401 : 500,
          request,
          env,
        );
      }
    },
  };
}

export default createHandler();
