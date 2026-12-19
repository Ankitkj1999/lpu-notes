import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

/**
 * Seeds tools/seed_catalog/lpu_catalog_seed.json (v2 flat schema) into
 * Firestore `courses/{code}` and `curricula/{id}` collections.
 *
 * Usage:
 *   GOOGLE_APPLICATION_CREDENTIALS=/path/to/sa.json node tools/seed_catalog/seed_firestore.mjs
 */

const saPath = process.env.GOOGLE_APPLICATION_CREDENTIALS;
if (!saPath || !fs.existsSync(saPath)) {
  console.error('Set GOOGLE_APPLICATION_CREDENTIALS to a valid service account JSON file.');
  process.exit(1);
}

const sa = JSON.parse(fs.readFileSync(saPath, 'utf8'));
const projectId = sa.project_id;

function base64Url(input) {
  return Buffer.from(input)
    .toString('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
}

async function getAccessToken() {
  const now = Math.floor(Date.now() / 1000);
  const header = base64Url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const payload = base64Url(
    JSON.stringify({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/datastore',
      aud: 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600,
    }),
  );
  const signingInput = `${header}.${payload}`;
  const signature = crypto
    .sign('RSA-SHA256', Buffer.from(signingInput), sa.private_key)
    .toString('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');

  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${signingInput}.${signature}`,
    }),
  });
  if (!res.ok) {
    throw new Error(`OAuth token error (${res.status}): ${await res.text()}`);
  }
  const data = await res.json();
  return data.access_token;
}

function encodeValue(val) {
  if (val === null || val === undefined) return { nullValue: null };
  if (typeof val === 'string') return { stringValue: val };
  if (typeof val === 'boolean') return { booleanValue: val };
  if (typeof val === 'number') {
    return Number.isInteger(val)
      ? { integerValue: String(val) }
      : { doubleValue: val };
  }
  if (Array.isArray(val)) {
    return { arrayValue: { values: val.map(encodeValue) } };
  }
  if (typeof val === 'object') {
    const fields = {};
    for (const [k, v] of Object.entries(val)) {
      fields[k] = encodeValue(v);
    }
    return { mapValue: { fields } };
  }
  return { stringValue: String(val) };
}

const seedPath = path.resolve(
  path.dirname(new URL(import.meta.url).pathname),
  'lpu_catalog_seed.json',
);
const seed = JSON.parse(fs.readFileSync(seedPath, 'utf8'));
const token = await getAccessToken();

const writes = [];

for (const course of seed.courses || []) {
  const fields = {
    code: course.code,
    title: course.title,
    prefix: course.prefix ?? course.code.replace(/\d+.*$/, ''),
    subjectCategory: course.subjectCategory,
    schoolId: course.schoolId ?? null,
    credits: course.credits ?? null,
    ltp: course.ltp ?? null,
    semesterHint: course.semesterHint ?? null,
    syllabusPdfCount: course.syllabusPdfCount ?? 0,
    syllabusSourceTag: course.syllabusSourceTag ?? null,
    isVisible: course.isVisible ?? true,
    materialCount: course.materialCount ?? 0,
    createdBy: 'seed-script',
    updatedBy: 'seed-script',
  };
  writes.push({
    update: {
      name: `projects/${projectId}/databases/(default)/documents/courses/${course.code}`,
      fields: encodeValue(fields).mapValue.fields,
    },
    updateTransforms: [
      { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
      { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
    ],
  });
}

for (const curr of seed.curricula || []) {
  const fields = {
    id: curr.id,
    title: curr.title,
    programCode: curr.programCode ?? null,
    schoolId: curr.schoolId ?? null,
    scheme: curr.scheme ?? null,
    semesters: curr.semesters ?? [],
    isVisible: true,
    createdBy: 'seed-script',
    updatedBy: 'seed-script',
  };
  writes.push({
    update: {
      name: `projects/${projectId}/databases/(default)/documents/curricula/${curr.id}`,
      fields: encodeValue(fields).mapValue.fields,
    },
    updateTransforms: [
      { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
      { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
    ],
  });
}

for (let i = 0; i < writes.length; i += 400) {
  const chunk = writes.slice(i, i + 400);
  const res = await fetch(
    `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents:commit`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ writes: chunk }),
    },
  );
  if (!res.ok) {
    throw new Error(`Firestore batch failed (${res.status}): ${await res.text()}`);
  }
}

console.log(
  `Seeded ${(seed.courses || []).length} courses and ${(seed.curricula || []).length} curricula into Firestore (${projectId}).`,
);
