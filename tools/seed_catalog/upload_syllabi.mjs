import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

/**
 * Bulk-uploads verified primary syllabus PDFs from
 * tools/seed_catalog/course_verification_report.json into Cloudflare R2
 * (`published/<CODE>/syllabus_<CODE>.pdf`) and writes published `materials`
 * documents into Firestore, then seeds `courses` + `curricula` and updates
 * `catalog/snapshot.json` in R2.
 *
 * Usage:
 *   node tools/seed_catalog/upload_syllabi.mjs --dry-run
 *   GOOGLE_APPLICATION_CREDENTIALS=/path/to/sa.json node tools/seed_catalog/upload_syllabi.mjs
 */

const isDryRun = process.argv.includes('--dry-run');
const rootDir = path.resolve(
  path.dirname(new URL(import.meta.url).pathname),
  '../..',
);
const reportPath = path.join(
  rootDir,
  'tools/seed_catalog/course_verification_report.json',
);
const seedPath = path.join(
  rootDir,
  'tools/seed_catalog/lpu_catalog_seed.json',
);
const workerDir = path.join(rootDir, 'backend/cloudflare-worker');
const wranglerBin = path.join(workerDir, 'node_modules/.bin/wrangler');
const BUCKET = 'lpu-notes-storage';
const ACCOUNT_ID =
  process.env.CLOUDFLARE_ACCOUNT_ID || '4950c63cdca99fbcd0a3041681ecef4a';

const report = JSON.parse(fs.readFileSync(reportPath, 'utf8'));
const seed = JSON.parse(fs.readFileSync(seedPath, 'utf8'));
const verifiedSyllabi = (report.items || []).filter(
  (item) => item.status === 'verified' && item.primaryPdf,
);

let totalBytes = 0;
for (const item of verifiedSyllabi) {
  const fullPath = path.join(rootDir, item.primaryPdf);
  if (!fs.existsSync(fullPath)) {
    throw new Error(`Missing PDF: ${fullPath}`);
  }
  totalBytes += fs.statSync(fullPath).size;
}

console.log(
  `Prepared ${verifiedSyllabi.length} verified syllabus PDFs (${(totalBytes / (1024 * 1024)).toFixed(2)} MB) ` +
    `and ${(seed.courses || []).length} courses / ${(seed.curricula || []).length} curricula.`,
);

if (isDryRun) {
  console.log('Dry-run complete. Sample entries:');
  for (const item of verifiedSyllabi.slice(0, 5)) {
    console.log(
      `  ${item.code} -> published/${item.code}/syllabus_${item.code.toLowerCase()}.pdf (${item.term || 'latest'})`,
    );
  }
  process.exit(0);
}

const saPath = process.env.GOOGLE_APPLICATION_CREDENTIALS;
if (!saPath || !fs.existsSync(saPath)) {
  console.error(
    'Set GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json to write to Firestore.',
  );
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

function r2Put(key, filePath, contentType) {
  execFileSync(
    wranglerBin,
    [
      'r2',
      'object',
      'put',
      `${BUCKET}/${key}`,
      `--file=${filePath}`,
      `--content-type=${contentType}`,
    ],
    {
      cwd: workerDir,
      env: {
        ...process.env,
        CI: 'true',
        WRANGLER_SEND_METRICS: 'false',
        CLOUDFLARE_ACCOUNT_ID: ACCOUNT_ID,
      },
      stdio: 'pipe',
    },
  );
}

const writes = [];

// 1. Upload each verified syllabus PDF to R2 and queue Firestore material doc
for (let i = 0; i < verifiedSyllabi.length; i++) {
  const item = verifiedSyllabi[i];
  const materialId = `syllabus_${item.code.toLowerCase()}`;
  const r2Key = `published/${item.code}/${materialId}.pdf`;
  const fullPath = path.join(rootDir, item.primaryPdf);
  const bytes = fs.readFileSync(fullPath);
  const sha256 = crypto.createHash('sha256').update(bytes).digest('hex');

  r2Put(r2Key, fullPath, 'application/pdf');
  if ((i + 1) % 20 === 0 || i === verifiedSyllabi.length - 1) {
    console.log(`Uploaded ${i + 1}/${verifiedSyllabi.length} syllabus PDFs to R2`);
  }

  writes.push({
    update: {
      name: `projects/${projectId}/databases/(default)/documents/materials/${materialId}`,
      fields: encodeValue({
        id: materialId,
        nodeId: item.code,
        courseCode: item.code,
        title: `${item.code} ${item.title} Syllabus`,
        description: `Verified university syllabus (${item.term || 'standard'})`,
        type: 'syllabus',
        format: 'pdf',
        mimeType: 'application/pdf',
        fileExt: 'pdf',
        originalFileName: path.basename(item.primaryPdf),
        term: item.term || null,
        r2Key,
        thumbR2Key: null,
        sha256,
        sizeBytes: bytes.length,
        pageCount: item.pageCount || 1,
        status: 'published',
        rejectionReason: null,
        uploaderUid: 'seed-script',
        uploaderName: 'LPU Notes Catalog',
        uploaderIsLpuVerified: true,
        reviewedBy: 'seed-script',
        upvotes: 1,
        version: 1,
      }).mapValue.fields,
    },
    updateTransforms: [
      { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
      { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
    ],
  });
}

// 2. Seed courses & curricula into Firestore
for (const course of seed.courses || []) {
  const hasSyllabus = verifiedSyllabi.some((s) => s.code === course.code);
  writes.push({
    update: {
      name: `projects/${projectId}/databases/(default)/documents/courses/${course.code}`,
      fields: encodeValue({
        ...course,
        materialCount: hasSyllabus ? 1 : 0,
        createdBy: 'seed-script',
        updatedBy: 'seed-script',
      }).mapValue.fields,
    },
    updateTransforms: [
      { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
      { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
    ],
  });
}

for (const curr of seed.curricula || []) {
  writes.push({
    update: {
      name: `projects/${projectId}/databases/(default)/documents/curricula/${curr.id}`,
      fields: encodeValue({
        ...curr,
        isVisible: true,
        createdBy: 'seed-script',
        updatedBy: 'seed-script',
      }).mapValue.fields,
    },
    updateTransforms: [
      { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
      { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
    ],
  });
}

const token = await getAccessToken();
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

// 3. Publish fresh catalog/snapshot.json & usage/ledger.json to R2
const tmpSnap = path.join(rootDir, 'tools/seed_catalog/.tmp_snapshot.json');
const tmpLedger = path.join(rootDir, 'tools/seed_catalog/.tmp_ledger.json');
fs.writeFileSync(
  tmpSnap,
  JSON.stringify({
    version: Date.now(),
    schema: 'flat_courses_v2',
    updatedAt: new Date().toISOString(),
    courseCount: (seed.courses || []).length,
    curriculumCount: (seed.curricula || []).length,
    nodeCount: (seed.courses || []).length,
    schools: seed.schools || [],
    courses: seed.courses || [],
    curricula: seed.curricula || [],
  }),
);
fs.writeFileSync(
  tmpLedger,
  JSON.stringify({
    month: new Date().toISOString().slice(0, 7),
    totalBytes,
    monthlyWrites: verifiedSyllabi.length + 2,
  }),
);
try {
  r2Put('catalog/snapshot.json', tmpSnap, 'application/json; charset=utf-8');
  r2Put('usage/ledger.json', tmpLedger, 'application/json; charset=utf-8');
} finally {
  fs.rmSync(tmpSnap, { force: true });
  fs.rmSync(tmpLedger, { force: true });
}

console.log(
  `Done! Published ${verifiedSyllabi.length} syllabi, ${(seed.courses || []).length} courses, ` +
    `${(seed.curricula || []).length} curricula, and updated R2 catalog/snapshot.json.`,
);
