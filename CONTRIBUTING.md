# Contributing to LPU Notes

Thank you for helping make study materials, syllabi, and PYQs cleaner and easier to access for Lovely Professional University students!

## Ways to Contribute
1. **Curriculum & Program Data**: Add or update LPU schools, programs, curriculum schemes, or courses in `tools/seed_catalog/lpu_catalog_seed.json` (and validate with `node tools/seed_catalog/validate_catalog.mjs`), or convert a CSV via `node tools/seed_catalog/csv_to_seed.mjs`.
2. **Flutter UI & Features**: Explore `apps/flutter_app/lib/ui/features/` (Explorer, Reader, Upload Size Optimizer, Offline Library, Moderation, Admin CMS).
3. **Cloudflare Edge Worker**: Worker handlers and Vitest tests live in `backend/cloudflare-worker/`.

## Running Checks Locally

### Cloudflare Worker & Catalog (Node 22)
```bash
cd backend/cloudflare-worker
npm ci
npm run typecheck
npm test

cd ../../
node tools/seed_catalog/validate_catalog.mjs
```

### Flutter App (Optional locally — also runs on every PR via GitHub Actions)
```bash
cd apps/flutter_app
flutter pub get
flutter analyze
flutter test
```

## Pull Request Guidelines
- Keep changes focused and modular.
- Never commit `.env`, `.firebaserc`, or service-account credential files.
- Open a PR against `main`; GitHub Actions automatically runs tests, static analysis, and Web PWA build checks.
