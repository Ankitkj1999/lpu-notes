import crypto from 'node:crypto';
import fs from 'node:fs';

/**
 * Publishes an in-app notification to Firestore `announcements/{id}`.
 *
 * Usage:
 *   GOOGLE_APPLICATION_CREDENTIALS=./lpu-notes-app-26-firebase-adminsdk-*.json \
 *     node tools/publish_announcement.mjs \
 *       --title "New CSE Notes & PYQs Added" \
 *       --body "CSE101, CSE202, and CSE306 materials are now live." \
 *       --kind materials \
 *       --action-label "Explore Courses" \
 *       --action-route "/explore"
 */

const args = process.argv.slice(2);
function getArg(flag, fallback = null) {
  const idx = args.indexOf(flag);
  if (idx === -1 || idx + 1 >= args.length) return fallback;
  return args[idx + 1];
}

const title = getArg('--title');
const body = getArg('--body');
const kind = getArg('--kind', 'info');
const actionLabel = getArg('--action-label');
const actionRoute = getArg('--action-route');
const allowedKinds = new Set(['materials', 'update', 'feedback', 'info']);

if (!title || !body || !allowedKinds.has(kind)) {
  console.error(
    'Usage: node tools/publish_announcement.mjs --title "..." --body "..." [--kind materials|update|feedback|info] [--action-label "..."] [--action-route "/explore"]',
  );
  process.exit(1);
}

const saPath = process.env.GOOGLE_APPLICATION_CREDENTIALS;
if (!saPath || !fs.existsSync(saPath)) {
  console.error('Set GOOGLE_APPLICATION_CREDENTIALS to a valid service account JSON.');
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
  if (typeof val === 'object') {
    const fields = {};
    for (const [k, v] of Object.entries(val)) {
      fields[k] = encodeValue(v);
    }
    return { mapValue: { fields } };
  }
  return { stringValue: String(val) };
}

const id = `ann_${Date.now()}_${crypto.randomBytes(3).toString('hex')}`;
const token = await getAccessToken();

const res = await fetch(
  `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents:commit`,
  {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      writes: [
        {
          update: {
            name: `projects/${projectId}/databases/(default)/documents/announcements/${id}`,
            fields: encodeValue({
              id,
              title,
              body,
              kind,
              actionLabel: actionLabel || null,
              actionRoute: actionRoute || null,
              isActive: true,
              createdBy: 'cli-script',
            }).mapValue.fields,
          },
          updateTransforms: [
            { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
            { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
          ],
        },
      ],
    }),
  },
);

if (!res.ok) {
  throw new Error(`Firestore commit failed (${res.status}): ${await res.text()}`);
}

console.log(`Published in-app notification ${id} (${kind}): ${title}`);
