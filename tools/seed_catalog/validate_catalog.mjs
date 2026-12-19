import fs from 'node:fs';
import path from 'node:path';

const seedPath = path.resolve(
  path.dirname(new URL(import.meta.url).pathname),
  'lpu_catalog_seed.json',
);

const raw = JSON.parse(fs.readFileSync(seedPath, 'utf8'));

if (Array.isArray(raw.courses)) {
  const seenCodes = new Set();
  for (const course of raw.courses) {
    if (!course.code || !/^[A-Z0-9]{3,16}$/.test(course.code)) {
      throw new Error(`Invalid course code: ${JSON.stringify(course)}`);
    }
    if (seenCodes.has(course.code)) {
      throw new Error(`Duplicate course code: ${course.code}`);
    }
    if (!course.title || typeof course.title !== 'string') {
      throw new Error(`Missing title on course ${course.code}`);
    }
    if (!course.subjectCategory || typeof course.subjectCategory !== 'string') {
      throw new Error(`Missing subjectCategory on course ${course.code}`);
    }
    seenCodes.add(course.code);
  }

  const schoolIds = new Set(
    Array.isArray(raw.schools) ? raw.schools.map((s) => s.id) : [],
  );

  for (const course of raw.courses) {
    if (course.schoolId && schoolIds.size > 0 && !schoolIds.has(course.schoolId)) {
      throw new Error(
        `Course ${course.code} references unknown schoolId: ${course.schoolId}`,
      );
    }
  }

  const currIds = new Set();
  for (const curr of raw.curricula || []) {
    if (!curr.id || currIds.has(curr.id)) {
      throw new Error(`Invalid or duplicate curriculum id: ${curr.id}`);
    }
    currIds.add(curr.id);
    if (curr.schoolId && schoolIds.size > 0 && !schoolIds.has(curr.schoolId)) {
      throw new Error(
        `Curriculum ${curr.id} references unknown schoolId: ${curr.schoolId}`,
      );
    }
    for (const sem of curr.semesters || []) {
      for (const code of sem.courseCodes || []) {
        if (!seenCodes.has(code)) {
          throw new Error(
            `Curriculum ${curr.id} (${sem.label}) references missing course code: ${code}`,
          );
        }
      }
    }
  }

  console.log(
    `Catalog seed valid (v2 flat): ${raw.courses.length} courses, ` +
      `${(raw.curricula || []).length} curricula, ${schoolIds.size} schools`,
  );
  process.exit(0);
}

throw new Error('Expected flat v2 catalog with "courses" array');
