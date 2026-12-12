export type UserRole = 'student' | 'moderator' | 'admin';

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
  nodeId: string;
  courseCode?: string | null;
  title: string;
  r2Key: string;
  thumbR2Key?: string | null;
  sha256: string;
  sizeBytes: number;
  status: 'pending' | 'published' | 'rejected' | 'archived';
  uploaderUid: string;
  version: number;
}

export interface CatalogSnapshot {
  version: number;
  updatedAt: string;
  nodeCount: number;
  nodes: Record<string, unknown>[];
}

export type TokenVerifier = (
  token: string,
  projectId: string,
) => Promise<{ uid: string; email?: string }>;
