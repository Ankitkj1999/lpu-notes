export type UserRole = 'student' | 'moderator' | 'admin';

export type MaterialFormat = 'pdf' | 'image' | 'office' | 'text';

export interface Env {
  NOTES_BUCKET: R2Bucket;
  FIREBASE_PROJECT_ID: string;
  ALLOWED_ORIGINS?: string;
  MAX_STORAGE_BYTES?: string;
  MAX_MONTHLY_WRITES?: string;
}

export interface StorageLedger {
  month: string;
  totalBytes: number;
  monthlyWrites: number;
}

export interface AuthenticatedUser {
  uid: string;
  email?: string;
  idToken: string;
}

export interface MaterialRecord {
  id: string;
  nodeId?: string | null;
  courseCode?: string | null;
  title: string;
  r2Key: string;
  thumbR2Key?: string | null;
  format?: MaterialFormat;
  mimeType?: string | null;
  fileExt?: string | null;
  originalFileName?: string | null;
  sha256: string;
  sizeBytes: number;
  status: 'pending' | 'published' | 'rejected' | 'archived';
  uploaderUid: string;
  version: number;
}

export interface CatalogSnapshot {
  version: number;
  schema: 'flat_courses_v2';
  updatedAt: string;
  courseCount: number;
  curriculumCount: number;
  nodeCount: number;
  schools: Record<string, unknown>[];
  courses: Record<string, unknown>[];
  curricula: Record<string, unknown>[];
}

export type TokenVerifier = (
  token: string,
  projectId: string,
) => Promise<{ uid: string; email?: string }>;
