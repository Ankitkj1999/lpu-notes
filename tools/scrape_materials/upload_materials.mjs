import { execFile } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { promisify } from 'node:util';

const execFileAsync = promisify(execFile);

/**
 * Bulk-uploads curated CSE PDF materials from data/materials/manifest.json into
 * Cloudflare R2 (`published/<CODE>/<materialId>.pdf`) and writes published
 * `materials` documents into Firestore, preserving existing syllabus materials.
 *
 * Usage:
 *   node tools/scrape_materials/upload_materials.mjs --dry-run
 *   node tools/scrape_materials/upload_materials.mjs --dry-run --courses CSE101,CSE202,CSE306
 *   GOOGLE_APPLICATION_CREDENTIALS=/path/to/sa.json node tools/scrape_materials/upload_materials.mjs --courses CSE101,CSE202,CSE306
 */

const args = process.argv.slice(2);
const isDryRun = args.includes('--dry-run');
const isForce = args.includes('--force');

function getArgValue(flag) {
  const idx = args.indexOf(flag);
  if (idx === -1 || idx + 1 >= args.length) return null;
  return args[idx + 1];
}

const coursesFilterRaw = getArgValue('--courses');
const coursesFilter = coursesFilterRaw
  ? new Set(coursesFilterRaw.split(',').map((s) => s.trim().toUpperCase()).filter(Boolean))
  : null;

const typesFilterRaw = getArgValue('--types');
const typesFilter = typesFilterRaw
  ? new Set(typesFilterRaw.split(',').map((s) => s.trim().toLowerCase()).filter(Boolean))
  : null;

const limitRaw = getArgValue('--limit');
const limitCount = limitRaw ? Number.parseInt(limitRaw, 10) : null;

const rootDir = path.resolve(
  path.dirname(new URL(import.meta.url).pathname),
  '../..',
);
const manifestPath = path.join(rootDir, 'data/materials/manifest.json');
const reportPath = path.join(rootDir, 'tools/seed_catalog/course_verification_report.json');
const workerDir = path.join(rootDir, 'backend/cloudflare-worker');
const wranglerBin = path.join(workerDir, 'node_modules/.bin/wrangler');
const BUCKET = 'lpu-notes-storage';
const ACCOUNT_ID =
  process.env.CLOUDFLARE_ACCOUNT_ID || '4950c63cdca99fbcd0a3041681ecef4a';

if (!fs.existsSync(manifestPath)) {
  console.error(`Missing manifest: ${manifestPath}`);
  process.exit(1);
}

const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
let items = manifest.files || [];

if (coursesFilter) {
  items = items.filter((i) => coursesFilter.has(i.courseCode));
}
if (typesFilter) {
  items = items.filter((i) => typesFilter.has(i.materialType));
}
if (limitCount && Number.isFinite(limitCount) && limitCount > 0) {
  items = items.slice(0, limitCount);
}

// Compute syllabus baseline bytes & per-course syllabus presence for accurate counts/ledger
let syllabusBytes = 0;
const syllabusCourses = new Set();
if (fs.existsSync(reportPath)) {
  const report = JSON.parse(fs.readFileSync(reportPath, 'utf8'));
  for (const s of report.items || []) {
    if (s.status === 'verified' && s.primaryPdf) {
      syllabusCourses.add(s.code);
      const sp = path.join(rootDir, s.primaryPdf);
      if (fs.existsSync(sp)) {
        syllabusBytes += fs.statSync(sp).size;
      }
    }
  }
}

function buildTitle(item) {
  const base = path
    .basename(item.localPath, '.pdf')
    .replace(/^[A-Za-z0-9-]+__/, '')
    .replace(/[_-]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
  return base.slice(0, 190) || `${item.courseCode} Study Material`;
}

function buildFolderFields(item) {
  const unit =
    Number.isInteger(item.unit) && item.unit >= 1 && item.unit <= 50
      ? item.unit
      : null;
  const rawUnitTitle =
    typeof item.unitTitle === 'string' ? item.unitTitle.trim() : '';
  const unitTitle =
    unit && rawUnitTitle ? rawUnitTitle.slice(0, 120) : null;
  const rawFolder = typeof item.folder === 'string' ? item.folder.trim() : '';
  const isStandardBucket =
    !rawFolder ||
    rawFolder === 'General' ||
    rawFolder === 'PYQ' ||
    rawFolder === 'Lab' ||
    /^Unit_\d+/.test(rawFolder);
  const folder = !isStandardBucket ? rawFolder.slice(0, 80) : null;
  return { folder, unit, unitTitle };
}

function buildDescription(item) {
  const parts = [];
  if (item.unitTitle) parts.push(`Unit ${item.unit}: ${item.unitTitle}`);
  else if (item.folder && item.folder !== 'General') parts.push(item.folder);
  parts.push(`Source: ${item.source}`);
  return parts.join(' · ').slice(0, 1900);
}

function buildMaterialId(item) {
  const shortHash = item.sha256.slice(0, 10);
  return `mat_${item.courseCode.toLowerCase()}_${item.materialType}_${shortHash}`;
}

let materialsBytes = 0;
for (const item of items) {
  const fullPath = path.join(rootDir, item.localPath);
  if (!fs.existsSync(fullPath)) {
    throw new Error(`Missing PDF: ${fullPath}`);
  }
  materialsBytes += fs.statSync(fullPath).size;
}

const uniqueCourseCount = new Set(items.map((i) => i.courseCode)).size;
console.log(
  `Prepared ${items.length} CSE PDFs (${(materialsBytes / (1024 * 1024)).toFixed(2)} MB) ` +
    `across ${uniqueCourseCount} courses.`,
);

if (isDryRun) {
  console.log('Dry-run complete. Sample entries:');
  for (const item of items.slice(0, 8)) {
    const id = buildMaterialId(item);
    console.log(
      `  [${item.courseCode}][${item.materialType}] ${buildTitle(item)} -> published/${item.courseCode}/${id}.pdf`,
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

async function r2Put(key, filePath, contentType, retries = 4) {
  for (let attempt = 1; attempt <= retries; attempt++) {
    try {
      await execFileAsync(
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
        },
      );
      return;
    } catch (err) {
      if (attempt === retries) throw err;
      const delayMs = 2000 * attempt;
      console.warn(
        `[RETRY ${attempt}/${retries}] ${key} failed (${err.code || 'err'}), retrying in ${delayMs}ms...`,
      );
      await new Promise((r) => setTimeout(r, delayMs));
    }
  }
}

const checkpointPath = path.join(rootDir, 'data/materials/.uploaded_r2_keys.json');
const uploadedSet = new Set(
  !isForce && fs.existsSync(checkpointPath)
    ? JSON.parse(fs.readFileSync(checkpointPath, 'utf8'))
    : [],
);

const writes = [];
const perCourseUploaded = new Map();
const CONCURRENCY = 3;
let uploadedCount = 0;

for (let i = 0; i < items.length; i++) {
  const item = items[i];
  const materialId = buildMaterialId(item);
  const r2Key = `published/${item.courseCode}/${materialId}.pdf`;
  const fullPath = path.join(rootDir, item.localPath);
  const bytes = fs.readFileSync(fullPath);
  const sha256 = crypto.createHash('sha256').update(bytes).digest('hex');

  perCourseUploaded.set(
    item.courseCode,
    (perCourseUploaded.get(item.courseCode) || 0) + 1,
  );

  const folderFields = buildFolderFields(item);

  writes.push({
    update: {
      name: `projects/${projectId}/databases/(default)/documents/materials/${materialId}`,
      fields: encodeValue({
        id: materialId,
        nodeId: item.courseCode,
        courseCode: item.courseCode,
        title: buildTitle(item),
        description: buildDescription(item),
        type: item.materialType,
        format: 'pdf',
        mimeType: 'application/pdf',
        fileExt: 'pdf',
        originalFileName: path.basename(item.localPath),
        term: null,
        folder: folderFields.folder,
        unit: folderFields.unit,
        unitTitle: folderFields.unitTitle,
        r2Key,
        thumbR2Key: null,
        sha256,
        sizeBytes: bytes.length,
        pageCount: item.pageCount || 1,
        status: 'published',
        rejectionReason: null,
        uploaderUid: 'seed-script',
        uploaderName: 'LPU Notes Archive',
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

let cursor = 0;
async function uploadWorker() {
  while (cursor < items.length) {
    const idx = cursor++;
    const item = items[idx];
    const materialId = buildMaterialId(item);
    const r2Key = `published/${item.courseCode}/${materialId}.pdf`;
    const fullPath = path.join(rootDir, item.localPath);
    if (!uploadedSet.has(r2Key)) {
      await r2Put(r2Key, fullPath, 'application/pdf');
      uploadedSet.add(r2Key);
      fs.writeFileSync(checkpointPath, JSON.stringify([...uploadedSet]));
    }
    uploadedCount++;
    if (uploadedCount % 25 === 0 || uploadedCount === items.length) {
      console.log(`Uploaded ${uploadedCount}/${items.length} material PDFs to R2`);
    }
  }
}

await Promise.all(
  Array.from({ length: Math.min(CONCURRENCY, items.length) }, () => uploadWorker()),
);
fs.writeFileSync(checkpointPath, JSON.stringify([...uploadedSet]));

// Update materialCount on affected courses (preserving syllabus count if present)
for (const [code, count] of perCourseUploaded.entries()) {
  const totalForCourse = count + (syllabusCourses.has(code) ? 1 : 0);
  writes.push({
    update: {
      name: `projects/${projectId}/databases/(default)/documents/courses/${code}`,
      fields: encodeValue({
        materialCount: totalForCourse,
        updatedBy: 'seed-script',
      }).mapValue.fields,
    },
    updateMask: { fieldPaths: ['materialCount', 'updatedBy', 'updatedAt'] },
    updateTransforms: [{ fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' }],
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

// Update usage/ledger.json in R2 (syllabi + uploaded materials)
const tmpLedger = path.join(rootDir, 'tools/scrape_materials/.tmp_ledger.json');
fs.writeFileSync(
  tmpLedger,
  JSON.stringify({
    month: new Date().toISOString().slice(0, 7),
    totalBytes: syllabusBytes + materialsBytes,
    monthlyWrites: items.length + 1,
  }),
);
try {
  await r2Put('usage/ledger.json', tmpLedger, 'application/json; charset=utf-8');
} finally {
  fs.rmSync(tmpLedger, { force: true });
}

console.log(
  `Done! Published ${items.length} CSE PDFs across ${perCourseUploaded.size} courses to R2 & Firestore.`,
);
