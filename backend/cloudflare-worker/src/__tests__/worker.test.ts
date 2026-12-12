import { describe, expect, it } from 'vitest';
import { createHandler } from '../index';
import type { Env } from '../types';

class InMemoryR2Bucket {
  private store = new Map<string, { bytes: Uint8Array; httpEtag: string }>();

  async get(
    key: string,
    options?: { range?: { offset?: number; length?: number } },
  ) {
    const entry = this.store.get(key);
    if (!entry) return null;
    const start = options?.range?.offset ?? 0;
    const length = options?.range?.length ?? entry.bytes.byteLength - start;
    const slice = entry.bytes.slice(start, start + length);
    return {
      size: slice.byteLength,
      httpEtag: entry.httpEtag,
      body: slice.buffer.slice(
        slice.byteOffset,
        slice.byteOffset + slice.byteLength,
      ),
      async arrayBuffer() {
        return slice.buffer.slice(
          slice.byteOffset,
          slice.byteOffset + slice.byteLength,
        );
      },
    };
  }

  async head(key: string) {
    const entry = this.store.get(key);
    if (!entry) return null;
    return { size: entry.bytes.byteLength, httpEtag: entry.httpEtag };
  }

  async put(key: string, value: ArrayBufferLike | Uint8Array | string) {
    const bytes =
      typeof value === 'string'
        ? new TextEncoder().encode(value)
        : value instanceof Uint8Array
          ? new Uint8Array(value)
          : new Uint8Array(value);
    const httpEtag = `"etag-${key}-${bytes.byteLength}"`;
    this.store.set(key, { bytes, httpEtag });
    return { key, size: bytes.byteLength, httpEtag };
  }

  async delete(key: string) {
    this.store.delete(key);
  }

  has(key: string) {
    return this.store.has(key);
  }
}

function makeEnv(bucket: InMemoryR2Bucket): Env {
  return {
    NOTES_BUCKET: bucket as unknown as R2Bucket,
    FIREBASE_PROJECT_ID: 'lpu-notes-test',
    ALLOWED_ORIGINS: 'https://lpu-notes-test.web.app,http://localhost:8080',
  };
}

describe('LPU Notes Cloudflare Worker', () => {
  it('returns health check with CORS header for allowed origin', async () => {
    const bucket = new InMemoryR2Bucket();
    const worker = createHandler();
    const res = await worker.fetch(
      new Request('https://api.test/health', {
        headers: { Origin: 'http://localhost:54321' },
      }),
      makeEnv(bucket),
    );
    expect(res.status).toBe(200);
    expect(res.headers.get('Access-Control-Allow-Origin')).toBe(
      'http://localhost:54321',
    );
    expect(await res.json()).toEqual({ ok: true, service: 'lpu-notes-worker' });
  });

  it('uploads valid PDF to pending/ and rejects non-PDF', async () => {
    const bucket = new InMemoryR2Bucket();
    const worker = createHandler({
      verifyToken: async () => ({ uid: 'stu_123', email: 'a@lpu.in' }),
    });

    const badRes = await worker.fetch(
      new Request('https://api.test/v1/uploads/pdf', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'X-Material-Id': 'mat_001',
        },
        body: new TextEncoder().encode('not a pdf'),
      }),
      makeEnv(bucket),
    );
    expect(badRes.status).toBe(400);

    const pdfBytes = new TextEncoder().encode('%PDF-1.7\nhello lpu');
    const okRes = await worker.fetch(
      new Request('https://api.test/v1/uploads/pdf', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'X-Material-Id': 'mat_001',
        },
        body: pdfBytes,
      }),
      makeEnv(bucket),
    );
    expect(okRes.status).toBe(201);
    const json = (await okRes.json()) as { r2Key: string; sha256: string };
    expect(json.r2Key).toBe('pending/stu_123/mat_001.pdf');
    expect(json.sha256).toHaveLength(64);
    expect(bucket.has('pending/stu_123/mat_001.pdf')).toBe(true);
  });

  it('streams authenticated PDF with no-store & supports HTTP Range requests', async () => {
    const bucket = new InMemoryR2Bucket();
    const pdfContent = new TextEncoder().encode('%PDF-1.7\n0123456789abcdef');
    await bucket.put('published/CSE306/mat_002.pdf', pdfContent.buffer);

    const worker = createHandler({
      verifyToken: async () => ({ uid: 'stu_123' }),
      fetchFn: async () =>
        new Response(
          JSON.stringify({
            fields: {
              nodeId: { stringValue: 'course_cse306' },
              courseCode: { stringValue: 'CSE306' },
              title: { stringValue: 'CN Notes' },
              r2Key: { stringValue: 'published/CSE306/mat_002.pdf' },
              sha256: { stringValue: 'a'.repeat(64) },
              sizeBytes: { integerValue: String(pdfContent.byteLength) },
              status: { stringValue: 'published' },
              uploaderUid: { stringValue: 'stu_999' },
              version: { integerValue: '1' },
            },
          }),
          { status: 200 },
        ),
    });

    // Unauthenticated rejected
    const unauth = await worker.fetch(
      new Request('https://api.test/v1/materials/mat_002/stream'),
      makeEnv(bucket),
    );
    expect(unauth.status).toBe(401);

    // Full stream
    const full = await worker.fetch(
      new Request('https://api.test/v1/materials/mat_002/stream', {
        headers: { Authorization: 'Bearer tok' },
      }),
      makeEnv(bucket),
    );
    expect(full.status).toBe(200);
    expect(full.headers.get('Cache-Control')).toBe('private, no-store');
    expect(full.headers.get('Content-Disposition')).toBeNull();
    expect(await full.arrayBuffer()).toEqual(pdfContent.buffer);

    // Byte range stream
    const partial = await worker.fetch(
      new Request('https://api.test/v1/materials/mat_002/stream', {
        headers: { Authorization: 'Bearer tok', Range: 'bytes=0-7' },
      }),
      makeEnv(bucket),
    );
    expect(partial.status).toBe(206);
    expect(partial.headers.get('Content-Range')).toBe(
      `bytes 0-7/${pdfContent.byteLength}`,
    );
    expect(new TextDecoder().decode(await partial.arrayBuffer())).toBe(
      '%PDF-1.7',
    );
  });

  it('enforces moderator RBAC, approves into published/, and deletes R2 on reject', async () => {
    const bucket = new InMemoryR2Bucket();
    const pdfBytes = new TextEncoder().encode('%PDF-1.7\nunit1');
    await bucket.put('pending/stu_1/mat_003.pdf', pdfBytes.buffer);

    let callerRole = 'student';
    const worker = createHandler({
      verifyToken: async () => ({ uid: 'mod_1' }),
      fetchFn: async (input) => {
        const url = String(input);
        if (url.includes('/users/mod_1')) {
          return new Response(
            JSON.stringify({ fields: { role: { stringValue: callerRole } } }),
            { status: 200 },
          );
        }
        if (url.includes('/materials/mat_003')) {
          return new Response(
            JSON.stringify({
              fields: {
                nodeId: { stringValue: 'course_cse306' },
                courseCode: { stringValue: 'CSE306' },
                title: { stringValue: 'Unit 1' },
                r2Key: { stringValue: 'pending/stu_1/mat_003.pdf' },
                sha256: { stringValue: 'b'.repeat(64) },
                sizeBytes: { integerValue: String(pdfBytes.byteLength) },
                status: { stringValue: 'pending' },
                uploaderUid: { stringValue: 'stu_1' },
                version: { integerValue: '1' },
              },
            }),
            { status: 200 },
          );
        }
        if (url.includes(':commit')) {
          return new Response(JSON.stringify({ writeResults: [{}] }), {
            status: 200,
          });
        }
        return new Response('not found', { status: 404 });
      },
    });

    // Student blocked
    const forbidden = await worker.fetch(
      new Request('https://api.test/v1/materials/mat_003/moderate', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ action: 'approve' }),
      }),
      makeEnv(bucket),
    );
    expect(forbidden.status).toBe(403);

    // Moderator approves -> moved from pending/ to published/
    callerRole = 'moderator';
    const approved = await worker.fetch(
      new Request('https://api.test/v1/materials/mat_003/moderate', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ action: 'approve' }),
      }),
      makeEnv(bucket),
    );
    expect(approved.status).toBe(200);
    expect(bucket.has('pending/stu_1/mat_003.pdf')).toBe(false);
    expect(bucket.has('published/CSE306/mat_003.pdf')).toBe(true);

    // Reject deletes R2 file immediately
    await bucket.put('pending/stu_1/mat_004.pdf', pdfBytes.buffer);
    const workerReject = createHandler({
      verifyToken: async () => ({ uid: 'mod_1' }),
      fetchFn: async (input) => {
        const url = String(input);
        if (url.includes('/users/mod_1')) {
          return new Response(
            JSON.stringify({ fields: { role: { stringValue: 'moderator' } } }),
            { status: 200 },
          );
        }
        if (url.includes('/materials/mat_004')) {
          return new Response(
            JSON.stringify({
              fields: {
                nodeId: { stringValue: 'course_cse306' },
                title: { stringValue: 'Spam' },
                r2Key: { stringValue: 'pending/stu_1/mat_004.pdf' },
                sha256: { stringValue: 'c'.repeat(64) },
                sizeBytes: { integerValue: String(pdfBytes.byteLength) },
                status: { stringValue: 'pending' },
                uploaderUid: { stringValue: 'stu_1' },
                version: { integerValue: '1' },
              },
            }),
            { status: 200 },
          );
        }
        return new Response(JSON.stringify({ writeResults: [{}] }), {
          status: 200,
        });
      },
    });
    const rejected = await workerReject.fetch(
      new Request('https://api.test/v1/materials/mat_004/moderate', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          action: 'reject',
          rejectionReason: 'Blurry scan',
        }),
      }),
      makeEnv(bucket),
    );
    expect(rejected.status).toBe(200);
    expect(bucket.has('pending/stu_1/mat_004.pdf')).toBe(false);
  });

  it('publishes and serves catalog snapshot with ETag 304 support', async () => {
    const bucket = new InMemoryR2Bucket();
    const worker = createHandler({
      verifyToken: async () => ({ uid: 'admin_1' }),
      fetchFn: async (input) => {
        const url = String(input);
        if (url.includes('/users/admin_1')) {
          return new Response(
            JSON.stringify({ fields: { role: { stringValue: 'admin' } } }),
            { status: 200 },
          );
        }
        if (url.includes('/documents/nodes')) {
          return new Response(
            JSON.stringify({
              documents: [
                {
                  name: 'projects/p/databases/(default)/documents/nodes/school_cse',
                  fields: {
                    id: { stringValue: 'school_cse' },
                    kind: { stringValue: 'school' },
                    title: { stringValue: 'School of Computer Science & Engineering' },
                    order: { integerValue: '1' },
                    isVisible: { booleanValue: true },
                  },
                },
              ],
            }),
            { status: 200 },
          );
        }
        return new Response(JSON.stringify({ writeResults: [{}] }), {
          status: 200,
        });
      },
    });

    const pubRes = await worker.fetch(
      new Request('https://api.test/v1/catalog/publish', {
        method: 'POST',
        headers: { Authorization: 'Bearer tok' },
      }),
      makeEnv(bucket),
    );
    expect(pubRes.status).toBe(200);

    const getRes = await worker.fetch(
      new Request('https://api.test/v1/catalog/snapshot'),
      makeEnv(bucket),
    );
    expect(getRes.status).toBe(200);
    const etag = getRes.headers.get('ETag')!;
    const body = (await getRes.json()) as { nodeCount: number };
    expect(body.nodeCount).toBe(1);

    const cachedRes = await worker.fetch(
      new Request('https://api.test/v1/catalog/snapshot', {
        headers: { 'If-None-Match': etag },
      }),
      makeEnv(bucket),
    );
    expect(cachedRes.status).toBe(304);
  });

  it('enforces hard storage cap (507) to prevent R2 billing overages', async () => {
    const bucket = new InMemoryR2Bucket();
    const worker = createHandler({
      verifyToken: async () => ({ uid: 'stu_1' }),
    });
    const env = { ...makeEnv(bucket), MAX_STORAGE_BYTES: '20' };
    const pdfBytes = new TextEncoder().encode('%PDF-1.7\n12345'); // 14 bytes

    const first = await worker.fetch(
      new Request('https://api.test/v1/uploads/pdf', {
        method: 'POST',
        headers: { Authorization: 'Bearer tok', 'X-Material-Id': 'cap_1' },
        body: pdfBytes,
      }),
      env,
    );
    expect(first.status).toBe(201);

    const second = await worker.fetch(
      new Request('https://api.test/v1/uploads/pdf', {
        method: 'POST',
        headers: { Authorization: 'Bearer tok', 'X-Material-Id': 'cap_2' },
        body: pdfBytes,
      }),
      env,
    );
    expect(second.status).toBe(507);
    expect(bucket.has('pending/stu_1/cap_2.pdf')).toBe(false);
  });
});
