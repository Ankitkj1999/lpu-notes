import fs from 'node:fs';
import path from 'node:path';

const VALID_KINDS = new Set([
  'school',
  'program',
  'scheme',
  'semester',
  'course',
  'folder',
]);

const seedPath = path.resolve(
  path.dirname(new URL(import.meta.url).pathname),
  'lpu_catalog_seed.json',
);

const raw = JSON.parse(fs.readFileSync(seedPath, 'utf8'));
if (!Array.isArray(raw.nodes)) {
  throw new Error('Expected nodes array in seed JSON');
}

const byId = new Map();
for (const node of raw.nodes) {
  if (!node.id || typeof node.id !== 'string') {
    throw new Error(`Invalid node id: ${JSON.stringify(node)}`);
  }
  if (byId.has(node.id)) {
    throw new Error(`Duplicate node id: ${node.id}`);
  }
  if (!VALID_KINDS.has(node.kind)) {
    throw new Error(`Invalid kind "${node.kind}" on node ${node.id}`);
  }
  byId.set(node.id, node);
}

for (const node of raw.nodes) {
  if (node.parentId !== null && !byId.has(node.parentId)) {
    throw new Error(
      `Node ${node.id} references missing parentId: ${node.parentId}`,
    );
  }
  if (node.linkTargetId && !byId.has(node.linkTargetId)) {
    throw new Error(
      `Node ${node.id} references missing linkTargetId: ${node.linkTargetId}`,
    );
  }
  if (node.linkTargetId === node.id) {
    throw new Error(`Node ${node.id} cannot symlink to itself`);
  }
}

const counts = {};
for (const node of raw.nodes) {
  counts[node.kind] = (counts[node.kind] || 0) + 1;
}

console.log(
  `Catalog seed valid: ${raw.nodes.length} nodes`,
  JSON.stringify(counts),
);
