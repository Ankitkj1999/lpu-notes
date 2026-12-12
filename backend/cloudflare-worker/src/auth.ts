import { createRemoteJWKSet, jwtVerify } from 'jose';
import type { AuthenticatedUser, TokenVerifier } from './types';

const FIREBASE_JWKS_URL = new URL(
  'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com',
);

const FIREBASE_JWKS = createRemoteJWKSet(FIREBASE_JWKS_URL);

export const verifyFirebaseJwt: TokenVerifier = async (
  token: string,
  projectId: string,
): Promise<{ uid: string; email?: string }> => {
  const { payload } = await jwtVerify(token, FIREBASE_JWKS, {
    issuer: `https://securetoken.google.com/${projectId}`,
    audience: projectId,
  });

  if (!payload.sub || typeof payload.sub !== 'string') {
    throw new Error('Firebase token missing subject (sub)');
  }

  return {
    uid: payload.sub,
    email: typeof payload.email === 'string' ? payload.email : undefined,
  };
};

export async function authenticateRequest(
  request: Request,
  projectId: string,
  verifier: TokenVerifier = verifyFirebaseJwt,
): Promise<AuthenticatedUser> {
  const authHeader = request.headers.get('Authorization');
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    throw new Error('Missing or invalid Authorization header');
  }

  const idToken = authHeader.slice('Bearer '.length).trim();
  if (!idToken) {
    throw new Error('Empty Bearer token');
  }

  const verified = await verifier(idToken, projectId);
  return {
    uid: verified.uid,
    email: verified.email,
    idToken,
  };
}
