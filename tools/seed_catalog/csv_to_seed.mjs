import fs from 'node:fs';
import path from 'node:path';

/**
 * Converts a CSV of LPU programs/courses into nodes matching lpu_catalog_seed.json.
 * Usage:
 *   node csv_to_seed.mjs path/to/programs.csv
 *
 * Expected CSV header:
 *   id,parentId,kind,title,code,order,linkTargetId
 */
const csvPath = process.argv[2];
if (!csvPath) {
  console.error('Usage: node csv_to_seed.mjs <input.csv>');
  process.exit(1);
}

const lines = fs
  .readFileSync(path.resolve(csvPath), 'utf8')
  .split(/\r?\n/)
  .map((l) => l.trim())
  .filter(Boolean);

if (lines.length < 2) {
  console.error('CSV must include header and at least one row.');
  process.exit(1);
}

const rows = lines.slice(1).map((line) => {
  const [id, parentId, kind, title, code, order, linkTargetId] = line
    .split(',')
    .map((cell) => cell.trim());
  const slug = title
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-|-$/g, '');
  return {
    id,
    parentId: parentId || null,
    kind: kind || 'program',
    title,
    ...(code ? { code } : {}),
    slug: slug || id,
    order: Number(order || 1),
    pathIds: parentId ? [parentId] : [],
    ...(linkTargetId ? { linkTargetId } : {}),
    isVisible: true,
    materialCount: 0,
  };
});

console.log(JSON.stringify({ version: 1, nodes: rows }, null, 2));
