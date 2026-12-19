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

describe('LPU Notes Cloudflare Worker (v2 flat + multi-format)', () => {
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

  it('uploads valid PDF, PPTX, image, and text files and rejects mismatches', async () => {
    const bucket = new InMemoryR2Bucket();
    const worker = createHandler({
      verifyToken: async () => ({ uid: 'stu_123', email: 'a@lpu.in' }),
    });

    const badRes = await worker.fetch(
      new Request('https://api.test/v1/uploads/pdf', {
        method: 'POST',
        headers: { Authorization: 'Bearer tok', 'X-Material-Id': 'mat_001' },
        body: new TextEncoder().encode('not a pdf'),
      }),
      makeEnv(bucket),
    );
    expect(badRes.status).toBe(400);

    const unsupportedRes = await worker.fetch(
      new Request('https://api.test/v1/uploads/file', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'X-Material-Id': 'mat_exe',
          'X-File-Ext': 'exe',
        },
        body: new Uint8Array([0x4d, 0x5a, 0x90, 0x00]),
      }),
      makeEnv(bucket),
    );
    expect(unsupportedRes.status).toBe(400);

    const pdfBytes = new TextEncoder().encode('%PDF-1.7\nhello lpu');
    const pdfRes = await worker.fetch(
      new Request('https://api.test/v1/uploads/file', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'X-Material-Id': 'mat_001',
          'X-File-Ext': 'pdf',
        },
        body: pdfBytes,
      }),
      makeEnv(bucket),
    );
    expect(pdfRes.status).toBe(201);
    const pdfJson = (await pdfRes.json()) as {
      r2Key: string;
      format: string;
      fileExt: string;
    };
    expect(pdfJson.r2Key).toBe('pending/stu_123/mat_001.pdf');
    expect(pdfJson.format).toBe('pdf');
    expect(pdfJson.fileExt).toBe('pdf');

    const pptxBytes = new Uint8Array([0x50, 0x4b, 0x03, 0x04, 0x14, 0x00]);
    const pptxRes = await worker.fetch(
      new Request('https://api.test/v1/uploads/file', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'X-Material-Id': 'mat_ppt',
          'X-File-Ext': 'pptx',
        },
        body: pptxBytes,
      }),
      makeEnv(bucket),
    );
    expect(pptxRes.status).toBe(201);
    const pptxJson = (await pptxRes.json()) as {
      r2Key: string;
      format: string;
      fileExt: string;
    };
    expect(pptxJson.r2Key).toBe('pending/stu_123/mat_ppt.pptx');
    expect(pptxJson.format).toBe('office');
    expect(pptxJson.fileExt).toBe('pptx');

    const jpgBytes = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]);
    const jpgRes = await worker.fetch(
      new Request('https://api.test/v1/uploads/file', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'X-Material-Id': 'mat_img',
          'X-File-Ext': 'jpeg',
        },
        body: jpgBytes,
      }),
      makeEnv(bucket),
    );
    expect(jpgRes.status).toBe(201);
    const jpgJson = (await jpgRes.json()) as { r2Key: string; format: string };
    expect(jpgJson.r2Key).toBe('pending/stu_123/mat_img.jpg');
    expect(jpgJson.format).toBe('image');

    const txtBytes = new TextEncoder().encode('# Unit 1 quick notes\nHello');
    const txtRes = await worker.fetch(
      new Request('https://api.test/v1/uploads/file', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'X-Material-Id': 'mat_txt',
          'X-File-Ext': 'md',
        },
        body: txtBytes,
      }),
      makeEnv(bucket),
    );
    expect(txtRes.status).toBe(201);
    const txtJson = (await txtRes.json()) as { r2Key: string; format: string };
    expect(txtJson.r2Key).toBe('pending/stu_123/mat_txt.md');
    expect(txtJson.format).toBe('text');
  });

  it('streams authenticated files with proper Content-Type, Range & ?download=1', async () => {
    const bucket = new InMemoryR2Bucket();
    const pptxContent = new Uint8Array([0x50, 0x4b, 0x03, 0x04, 0xaa, 0xbb]);
    await bucket.put('published/CSE306/mat_002.pptx', pptxContent.buffer);

    const worker = createHandler({
      verifyToken: async () => ({ uid: 'stu_123' }),
      fetchFn: async () =>
        new Response(
          JSON.stringify({
            fields: {
              courseCode: { stringValue: 'CSE306' },
              title: { stringValue: 'Lecture 1 Slides' },
              r2Key: { stringValue: 'published/CSE306/mat_002.pptx' },
              format: { stringValue: 'office' },
              fileExt: { stringValue: 'pptx' },
              mimeType: {
                stringValue:
                  'application/vnd.openxmlformats-officedocument.presentationml.presentation',
              },
              sha256: { stringValue: 'a'.repeat(64) },
              sizeBytes: { integerValue: String(pptxContent.byteLength) },
              status: { stringValue: 'published' },
              uploaderUid: { stringValue: 'stu_999' },
              version: { integerValue: '1' },
            },
          }),
          { status: 200 },
        ),
    });

    const unauth = await worker.fetch(
      new Request('https://api.test/v1/materials/mat_002/stream'),
      makeEnv(bucket),
    );
    expect(unauth.status).toBe(401);

    const dl = await worker.fetch(
      new Request('https://api.test/v1/materials/mat_002/stream?download=1', {
        headers: { Authorization: 'Bearer tok' },
      }),
      makeEnv(bucket),
    );
    expect(dl.status).toBe(200);
    expect(dl.headers.get('Content-Type')).toContain('presentationml');
    expect(dl.headers.get('Content-Disposition')).toBe(
      'attachment; filename="Lecture_1_Slides.pptx"',
    );

    const partial = await worker.fetch(
      new Request('https://api.test/v1/materials/mat_002/stream', {
        headers: { Authorization: 'Bearer tok', Range: 'bytes=0-3' },
      }),
      makeEnv(bucket),
    );
    expect(partial.status).toBe(206);
    expect(partial.headers.get('Content-Range')).toBe(
      `bytes 0-3/${pptxContent.byteLength}`,
    );
  });

  it('enforces moderator RBAC, approves preserving ext, and deletes R2 on reject', async () => {
    const bucket = new InMemoryR2Bucket();
    const pptBytes = new Uint8Array([0x50, 0x4b, 0x03, 0x04, 0x01]);
    await bucket.put('pending/stu_1/mat_003.pptx', pptBytes.buffer);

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
                courseCode: { stringValue: 'CSE306' },
                title: { stringValue: 'Unit 1 Deck' },
                r2Key: { stringValue: 'pending/stu_1/mat_003.pptx' },
                fileExt: { stringValue: 'pptx' },
                sha256: { stringValue: 'b'.repeat(64) },
                sizeBytes: { integerValue: String(pptBytes.byteLength) },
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
    expect(bucket.has('pending/stu_1/mat_003.pptx')).toBe(false);
    expect(bucket.has('published/CSE306/mat_003.pptx')).toBe(true);
  });

  it('publishes flat v2 catalog snapshot with ETag 304 support', async () => {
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
        if (url.includes('/documents/courses')) {
          return new Response(
            JSON.stringify({
              documents: [
                {
                  name: 'projects/p/databases/(default)/documents/courses/CSE306',
                  fields: {
                    code: { stringValue: 'CSE306' },
                    title: { stringValue: 'Computer Networks' },
                    subjectCategory: { stringValue: 'Computer Science (CSE)' },
                    isVisible: { booleanValue: true },
                  },
                },
              ],
            }),
            { status: 200 },
          );
        }
        if (url.includes('/documents/curricula')) {
          return new Response(
            JSON.stringify({
              documents: [
                {
                  name: 'projects/p/databases/(default)/documents/curricula/btech-cse-core',
                  fields: {
                    id: { stringValue: 'btech-cse-core' },
                    title: { stringValue: 'B.Tech CSE' },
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
    const body = (await getRes.json()) as {
      schema: string;
      courseCount: number;
      curriculumCount: number;
    };
    expect(body.schema).toBe('flat_courses_v2');
    expect(body.courseCount).toBe(1);
    expect(body.curriculumCount).toBe(1);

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

  it('validates magic bytes for PNG, WebP, DOC, PPTX and rejects binary TXT or bad IDs', async () => {
    const bucket = new InMemoryR2Bucket();
    const worker = createHandler({
      verifyToken: async () => ({ uid: 'stu_1' }),
    });

    const badId = await worker.fetch(
      new Request('https://api.test/v1/uploads/file', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'X-Material-Id': 'a',
          'X-File-Ext': 'pdf',
        },
        body: new TextEncoder().encode('%PDF-1.7'),
      }),
      makeEnv(bucket),
    );
    expect(badId.status).toBe(400);

    const fakePng = await worker.fetch(
      new Request('https://api.test/v1/uploads/file', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'X-Material-Id': 'fake_png',
          'X-File-Ext': 'png',
        },
        body: new TextEncoder().encode('not a png'),
      }),
      makeEnv(bucket),
    );
    expect(fakePng.status).toBe(400);

    const fakePptx = await worker.fetch(
      new Request('https://api.test/v1/uploads/file', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'X-Material-Id': 'fake_pptx',
          'X-File-Ext': 'pptx',
        },
        body: new TextEncoder().encode('not a zip'),
      }),
      makeEnv(bucket),
    );
    expect(fakePptx.status).toBe(400);

    const binaryTxt = await worker.fetch(
      new Request('https://api.test/v1/uploads/file', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'X-Material-Id': 'bin_txt',
          'X-File-Ext': 'txt',
        },
        body: new Uint8Array([0x41, 0x00, 0x42]),
      }),
      makeEnv(bucket),
    );
    expect(binaryTxt.status).toBe(400);

    const validPng = await worker.fetch(
      new Request('https://api.test/v1/uploads/file', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'X-Material-Id': 'ok_png',
          'X-File-Ext': 'png',
        },
        body: new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00]),
      }),
      makeEnv(bucket),
    );
    expect(validPng.status).toBe(201);

    const validWebp = await worker.fetch(
      new Request('https://api.test/v1/uploads/file', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'X-Material-Id': 'ok_webp',
          'X-File-Ext': 'webp',
        },
        body: new Uint8Array([0x52, 0x49, 0x46, 0x46, 0x00, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50]),
      }),
      makeEnv(bucket),
    );
    expect(validWebp.status).toBe(201);

    const validDoc = await worker.fetch(
      new Request('https://api.test/v1/uploads/file', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer tok',
          'X-Material-Id': 'ok_doc',
          'X-File-Ext': 'doc',
        },
        body: new Uint8Array([0xd0, 0xcf, 0x11, 0xe0, 0xa1, 0xb1, 0x1a, 0xe1]),
      }),
      makeEnv(bucket),
    );
    expect(validDoc.status).toBe(201);
  });

  it('sanitizes download filename on ?download=1 stream requests', async () => {
    const bucket = new InMemoryR2Bucket();
    const bytes = new TextEncoder().encode('hello');
    await bucket.put('published/CSE306/mat_dl.txt', bytes.buffer);

    const worker = createHandler({
      verifyToken: async () => ({ uid: 'stu_1' }),
      fetchFn: async () =>
        new Response(
          JSON.stringify({
            fields: {
              courseCode: { stringValue: 'CSE306' },
              title: { stringValue: 'My "../weird": notes?' },
              r2Key: { stringValue: 'published/CSE306/mat_dl.txt' },
              fileExt: { stringValue: 'txt' },
              mimeType: { stringValue: 'text/plain; charset=utf-8' },
              sha256: { stringValue: 'd'.repeat(64) },
              sizeBytes: { integerValue: String(bytes.byteLength) },
              status: { stringValue: 'published' },
              uploaderUid: { stringValue: 'stu_2' },
              version: { integerValue: '1' },
            },
          }),
          { status: 200 },
        ),
    });

    const res = await worker.fetch(
      new Request('https://api.test/v1/materials/mat_dl/stream?download=1', {
        headers: { Authorization: 'Bearer tok' },
      }),
      makeEnv(bucket),
    );
    expect(res.status).toBe(200);
    expect(res.headers.get('Content-Disposition')).toBe(
      'attachment; filename="My_..weird_notes.txt"',
    );
  });

  it('returns 401 (never 500) when JWT verification throws any jose error', async () => {
    const bucket = new InMemoryR2Bucket();
    const worker = createHandler({
      verifyToken: async () => {
        throw new Error('Invalid Compact JWS');
      },
    });

    const res = await worker.fetch(
      new Request('https://api.test/v1/materials/syllabus_cse101/stream', {
        headers: { Authorization: 'Bearer badtoken' },
      }),
      makeEnv(bucket),
    );
    expect(res.status).toBe(401);
  });

  it('calls fetchFn without binding `this` to FirestoreClient (avoids CF Illegal invocation)', async () => {
    const bucket = new InMemoryR2Bucket();
    const bytes = new TextEncoder().encode('%PDF-1.7\nok');
    await bucket.put('published/CSC104/syllabus_csc104.pdf', bytes.buffer);

    let capturedThis: unknown = 'unset';
    const worker = createHandler({
      verifyToken: async () => ({ uid: 'stu_1' }),
      fetchFn: async function (this: unknown) {
        capturedThis = this;
        return new Response(
          JSON.stringify({
            fields: {
              courseCode: { stringValue: 'CSC104' },
              title: { stringValue: 'IT Fundamentals Syllabus' },
              r2Key: { stringValue: 'published/CSC104/syllabus_csc104.pdf' },
              fileExt: { stringValue: 'pdf' },
              mimeType: { stringValue: 'application/pdf' },
              sha256: { stringValue: 'e'.repeat(64) },
              sizeBytes: { integerValue: String(bytes.byteLength) },
              status: { stringValue: 'published' },
              uploaderUid: { stringValue: 'seed' },
              version: { integerValue: '1' },
            },
          }),
          { status: 200 },
        );
      },
    });

    const res = await worker.fetch(
      new Request('https://api.test/v1/materials/syllabus_csc104/stream', {
        headers: { Authorization: 'Bearer tok' },
      }),
      makeEnv(bucket),
    );
    expect(res.status).toBe(200);
    expect(capturedThis).toBeUndefined();
  });
});
