import type { MaterialRecord, UserRole } from './types';

type FirestoreValue =
  | { stringValue: string }
  | { integerValue: string }
  | { doubleValue: number }
  | { booleanValue: boolean }
  | { nullValue: null }
  | { timestampValue: string }
  | { arrayValue: { values?: FirestoreValue[] } }
  | { mapValue: { fields?: Record<string, FirestoreValue> } };

interface FirestoreDocumentResponse {
  name?: string;
  fields?: Record<string, FirestoreValue>;
}

const FIRESTORE_API = 'https://firestore.googleapis.com/v1';

export function decodeFirestoreValue(value: FirestoreValue | undefined): unknown {
  if (!value) return undefined;
  if ('stringValue' in value) return value.stringValue;
  if ('integerValue' in value) return Number(value.integerValue);
  if ('doubleValue' in value) return value.doubleValue;
  if ('booleanValue' in value) return value.booleanValue;
  if ('nullValue' in value) return null;
  if ('timestampValue' in value) return value.timestampValue;
  if ('arrayValue' in value) {
    return (value.arrayValue.values ?? []).map(decodeFirestoreValue);
  }
  if ('mapValue' in value) {
    return decodeFirestoreFields(value.mapValue.fields ?? {});
  }
  return undefined;
}

export function decodeFirestoreFields(
  fields: Record<string, FirestoreValue>,
): Record<string, unknown> {
  const result: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(fields)) {
    result[key] = decodeFirestoreValue(value);
  }
  return result;
}

export function encodeFirestoreValue(value: unknown): FirestoreValue {
  if (value === null || value === undefined) {
    return { nullValue: null };
  }
  if (typeof value === 'string') {
    return { stringValue: value };
  }
  if (typeof value === 'boolean') {
    return { booleanValue: value };
  }
  if (typeof value === 'number') {
    if (Number.isInteger(value)) {
      return { integerValue: String(value) };
    }
    return { doubleValue: value };
  }
  if (Array.isArray(value)) {
    return { arrayValue: { values: value.map(encodeFirestoreValue) } };
  }
  if (typeof value === 'object') {
    const fields: Record<string, FirestoreValue> = {};
    for (const [k, v] of Object.entries(value as Record<string, unknown>)) {
      fields[k] = encodeFirestoreValue(v);
    }
    return { mapValue: { fields } };
  }
  return { stringValue: String(value) };
}

export class FirestoreHttpError extends Error {
  constructor(
    public readonly status: number,
    message: string,
  ) {
    super(message);
  }
}

export class FirestoreClient {
  private readonly fetchFn: typeof fetch;

  constructor(
    private readonly projectId: string,
    fetchFn?: typeof fetch,
  ) {
    // Wrap fetch so Cloudflare Workers never throws "Illegal invocation"
    // from calling globalThis.fetch with `this === FirestoreClient`.
    this.fetchFn = fetchFn
      ? (input, init) => fetchFn(input, init)
      : (input, init) => globalThis.fetch(input, init);
  }

  private docPath(path: string): string {
    const cleanPath = path.replace(/^\/+/, '');
    return `projects/${this.projectId}/databases/(default)/documents/${cleanPath}`;
  }

  async getDocument(
    path: string,
    idToken: string,
  ): Promise<Record<string, unknown>> {
    const url = `${FIRESTORE_API}/${this.docPath(path)}`;
    const response = await this.fetchFn(url, {
      headers: { Authorization: `Bearer ${idToken}` },
    });

    if (!response.ok) {
      const text = await response.text();
      throw new FirestoreHttpError(
        response.status,
        `Firestore GET ${path} failed (${response.status}): ${text}`,
      );
    }

    const data = (await response.json()) as FirestoreDocumentResponse;
    return decodeFirestoreFields(data.fields ?? {});
  }

  async commitPatch(
    path: string,
    fields: Record<string, unknown>,
    idToken: string,
    serverTimestampFields: string[] = ['updatedAt'],
  ): Promise<void> {
    const url = `${FIRESTORE_API}/projects/${this.projectId}/databases/(default)/documents:commit`;
    const encodedFields: Record<string, FirestoreValue> = {};
    for (const [k, v] of Object.entries(fields)) {
      encodedFields[k] = encodeFirestoreValue(v);
    }

    const fieldPaths = Object.keys(fields);
    const fullDocName = this.docPath(path);

    const body = {
      writes: [
        {
          update: {
            name: fullDocName,
            fields: encodedFields,
          },
          updateMask: {
            fieldPaths,
          },
          updateTransforms: serverTimestampFields.map((fieldPath) => ({
            fieldPath,
            setToServerValue: 'REQUEST_TIME',
          })),
        },
      ],
    };

    const response = await this.fetchFn(url, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${idToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(body),
    });

    if (!response.ok) {
      const text = await response.text();
      throw new FirestoreHttpError(
        response.status,
        `Firestore commit ${path} failed (${response.status}): ${text}`,
      );
    }
  }

  async getUserRole(uid: string, idToken: string): Promise<UserRole> {
    try {
      const user = await this.getDocument(`users/${uid}`, idToken);
      const role = user.role;
      if (role === 'admin' || role === 'moderator' || role === 'student') {
        return role;
      }
      return 'student';
    } catch (err) {
      if (err instanceof FirestoreHttpError && err.status === 404) {
        return 'student';
      }
      throw err;
    }
  }

  async getMaterial(
    materialId: string,
    idToken: string,
  ): Promise<MaterialRecord> {
    const data = await this.getDocument(`materials/${materialId}`, idToken);
    return {
      id: materialId,
      nodeId: typeof data.nodeId === 'string' ? data.nodeId : null,
      courseCode:
        typeof data.courseCode === 'string' ? data.courseCode : null,
      title: String(data.title ?? ''),
      r2Key: String(data.r2Key ?? ''),
      thumbR2Key:
        typeof data.thumbR2Key === 'string' ? data.thumbR2Key : null,
      format:
        data.format === 'pdf' ||
        data.format === 'image' ||
        data.format === 'office' ||
        data.format === 'text'
          ? data.format
          : undefined,
      mimeType: typeof data.mimeType === 'string' ? data.mimeType : null,
      fileExt: typeof data.fileExt === 'string' ? data.fileExt : null,
      originalFileName:
        typeof data.originalFileName === 'string'
          ? data.originalFileName
          : null,
      sha256: String(data.sha256 ?? ''),
      sizeBytes: Number(data.sizeBytes ?? 0),
      status: (data.status as MaterialRecord['status']) ?? 'pending',
      uploaderUid: String(data.uploaderUid ?? ''),
      version: Number(data.version ?? 1),
    };
  }

  async listVisibleCollection(
    collectionName: string,
    idToken: string,
    idField = 'id',
  ): Promise<Record<string, unknown>[]> {
    const items: Record<string, unknown>[] = [];
    let pageToken: string | undefined;

    do {
      const params = new URLSearchParams({ pageSize: '500' });
      if (pageToken) params.set('pageToken', pageToken);
      const url = `${FIRESTORE_API}/${this.docPath(collectionName)}?${params.toString()}`;
      const response = await this.fetchFn(url, {
        headers: { Authorization: `Bearer ${idToken}` },
      });

      if (!response.ok) {
        const text = await response.text();
        throw new FirestoreHttpError(
          response.status,
          `Firestore list ${collectionName} failed (${response.status}): ${text}`,
        );
      }

      const payload = (await response.json()) as {
        documents?: FirestoreDocumentResponse[];
        nextPageToken?: string;
      };

      for (const doc of payload.documents ?? []) {
        const decoded = decodeFirestoreFields(doc.fields ?? {});
        if (!decoded[idField] && doc.name) {
          decoded[idField] = doc.name.split('/').pop();
        }
        if (decoded.isVisible !== false) {
          items.push(decoded);
        }
      }

      pageToken = payload.nextPageToken;
    } while (pageToken);

    return items;
  }

  async listVisibleCourses(idToken: string): Promise<Record<string, unknown>[]> {
    const courses = await this.listVisibleCollection('courses', idToken, 'code');
    courses.sort((a, b) =>
      String(a.code ?? '').localeCompare(String(b.code ?? '')),
    );
    return courses;
  }

  async listVisibleCurricula(
    idToken: string,
  ): Promise<Record<string, unknown>[]> {
    const curricula = await this.listVisibleCollection(
      'curricula',
      idToken,
      'id',
    );
    curricula.sort((a, b) =>
      String(a.title ?? '').localeCompare(String(b.title ?? '')),
    );
    return curricula;
  }
}
