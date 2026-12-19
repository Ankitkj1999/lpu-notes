const DEFAULT_ALLOWED_HEADERS =
  'Authorization, Content-Type, X-Material-Id, X-File-Kind, X-File-Ext, X-File-Name, Range, If-None-Match';
const DEFAULT_ALLOWED_METHODS = 'GET, POST, PUT, DELETE, OPTIONS';

export function resolveCorsOrigin(
  request: Request,
  allowedOriginsRaw?: string,
): string | null {
  const origin = request.headers.get('Origin');
  if (!origin) return null;

  const configured = (allowedOriginsRaw ?? '')
    .split(',')
    .map((item) => item.trim())
    .filter(Boolean);

  if (configured.includes('*')) {
    return origin;
  }

  for (const allowed of configured) {
    if (allowed === origin) {
      return origin;
    }
    // Allow any local dev port when localhost origin is configured
    if (
      allowed.startsWith('http://localhost') &&
      origin.startsWith('http://localhost:')
    ) {
      return origin;
    }
  }

  return null;
}

export function applyCorsHeaders(
  headers: Headers,
  request: Request,
  allowedOriginsRaw?: string,
): void {
  const allowedOrigin = resolveCorsOrigin(request, allowedOriginsRaw);
  if (allowedOrigin) {
    headers.set('Access-Control-Allow-Origin', allowedOrigin);
    headers.set('Vary', 'Origin');
  }
  headers.set('Access-Control-Allow-Headers', DEFAULT_ALLOWED_HEADERS);
  headers.set('Access-Control-Allow-Methods', DEFAULT_ALLOWED_METHODS);
  headers.set(
    'Access-Control-Expose-Headers',
    'Content-Length, Content-Range, Accept-Ranges, ETag, X-Material-Sha256',
  );
}

export function handleCorsPreflight(
  request: Request,
  allowedOriginsRaw?: string,
): Response {
  const headers = new Headers();
  applyCorsHeaders(headers, request, allowedOriginsRaw);
  headers.set('Access-Control-Max-Age', '86400');
  return new Response(null, { status: 204, headers });
}
