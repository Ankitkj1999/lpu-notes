import { authenticateRequest, verifyFirebaseJwt } from './auth';
import { applyCorsHeaders, handleCorsPreflight } from './cors';
import { FirestoreClient, FirestoreHttpError } from './firestore';
import type { CatalogSnapshot, Env, StorageLedger, TokenVerifier } from './types';

const MAX_PDF_BYTES = 26_214_400; // 25 MiB
const MAX_THUMB_BYTES = 262_144; // 256 KiB
const DEFAULT_MAX_STORAGE_BYTES = 9_500_000_000; // 9.5 GB (< 10 GB free tier)
const DEFAULT_MAX_MONTHLY_WRITES = 800_000; // (< 1M Class A free tier)
const PDF_MAGIC = new Uint8Array([0x25, 0x50, 0x44, 0x46, 0x2d]); // %PDF-
const CATALOG_SNAPSHOT_KEY = 'catalog/snapshot.json';
const USAGE_LEDGER_KEY = 'usage/ledger.json';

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

function hasPdfMagicHeader(bytes: Uint8Array): boolean {
  if (bytes.byteLength < PDF_MAGIC.byteLength) return false;
  for (let i = 0; i < PDF_MAGIC.byteLength; i++) {
    if (bytes[i] !== PDF_MAGIC[i]) return false;
  }
  return true;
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
  const fetchFn = deps.fetchFn ?? fetch;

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
        const authUser = await authenticateRequest(
          request,
          env.FIREBASE_PROJECT_ID,
          tokenVerifier,
        );
        const firestore = new FirestoreClient(env.FIREBASE_PROJECT_ID, fetchFn);

        // 3. Publish authoritative catalog snapshot from Firestore -> R2 (mod/admin)
        if (path === '/v1/catalog/publish' && request.method === 'POST') {
          const role = await firestore.getUserRole(authUser.uid, authUser.idToken);
          if (role !== 'admin' && role !== 'moderator') {
            return jsonResponse({ error: 'Forbidden' }, 403, request, env);
          }

          const nodes = await firestore.listVisibleNodes(authUser.idToken);
          const version = Date.now();
          const snapshot: CatalogSnapshot = {
            version,
            updatedAt: new Date(version).toISOString(),
            nodeCount: nodes.length,
            nodes,
          };

          const payload = JSON.stringify(snapshot);
          await env.NOTES_BUCKET.put(CATALOG_SNAPSHOT_KEY, payload, {
            httpMetadata: { contentType: 'application/json; charset=utf-8' },
          });

          await firestore.commitPatch(
            'catalogMeta/current',
            {
              snapshotVersion: version,
              nodeCount: nodes.length,
              publishedBy: authUser.uid,
            },
            authUser.idToken,
            ['updatedAt'],
          );

          return jsonResponse(
            { ok: true, version, nodeCount: nodes.length },
            200,
            request,
            env,
          );
        }

        // 4. Upload PDF or WebP Thumbnail into R2 pending/
        if (path === '/v1/uploads/pdf' && request.method === 'POST') {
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

          const bodyBuffer = await request.arrayBuffer();
          if (bodyBuffer.byteLength === 0 || bodyBuffer.byteLength > MAX_PDF_BYTES) {
            return jsonResponse(
              { error: 'PDF must be between 1 byte and 25 MiB' },
              413,
              request,
              env,
            );
          }

          const bytes = new Uint8Array(bodyBuffer);
          if (!hasPdfMagicHeader(bytes)) {
            return jsonResponse(
              { error: 'Invalid file format: expected PDF (%PDF- header)' },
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
          const r2Key = `pending/${authUser.uid}/${materialId}.pdf`;
          await env.NOTES_BUCKET.put(r2Key, bodyBuffer, {
            httpMetadata: { contentType: 'application/pdf' },
            customMetadata: {
              uploaderUid: authUser.uid,
              sha256,
              materialId,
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

        // 5. Stream authenticated PDF bytes from private R2 (no attachment download header)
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
              'Content-Type': 'application/pdf',
              'Cache-Control': 'private, no-store',
              'X-Content-Type-Options': 'nosniff',
              'Accept-Ranges': 'bytes',
              'Content-Range': `bytes ${parsedRange.offset}-${parsedRange.end}/${headObj.size}`,
              'Content-Length': String(parsedRange.length),
              'X-Material-Sha256': material.sha256,
            });
            applyCorsHeaders(headers, request, env.ALLOWED_ORIGINS);
            return new Response(rangedObj.body, { status: 206, headers });
          }

          const object = await env.NOTES_BUCKET.get(material.r2Key);
          if (!object) {
            return jsonResponse({ error: 'File not found' }, 404, request, env);
          }

          const headers = new Headers({
            'Content-Type': 'application/pdf',
            'Cache-Control': 'private, no-store',
            'X-Content-Type-Options': 'nosniff',
            'Accept-Ranges': 'bytes',
            'Content-Length': String(object.size),
            'X-Material-Sha256': material.sha256,
          });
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
            const publishedKey = `published/${folderScope}/${materialId}.pdf`;
            let activeKey = material.r2Key;

            if (material.r2Key !== publishedKey) {
              const sourceObj = await env.NOTES_BUCKET.get(material.r2Key);
              if (!sourceObj) {
                return jsonResponse(
                  { error: 'Source PDF missing in R2' },
                  404,
                  request,
                  env,
                );
              }
              const bytes = await sourceObj.arrayBuffer();
              await env.NOTES_BUCKET.put(publishedKey, bytes, {
                httpMetadata: { contentType: 'application/pdf' },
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
