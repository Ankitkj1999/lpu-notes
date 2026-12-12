# LPU Notes & Campus Hub

A flexible, cross-platform academic notes, syllabi, PYQs, and study-material platform for **Lovely Professional University (LPU)**—starting as a **Flutter Web PWA** and scaling to **Android, iOS, and Desktop**, powered by **Firebase** (Auth, Firestore, Hosting) and **Cloudflare R2 + Workers** (\$0 egress storage), built and deployed automatically via **GitHub Actions**.

## Key Architecture Highlights

- **Flexible Drive-Style Tree & Optional Blocks**: Models `school -> program -> scheme (optional) -> semester -> course -> folder` in a recursive `nodes` tree.
  - Curriculum **Schemes can contain Semesters**, or Semesters can sit directly under Programs.
  - Shared courses (e.g. `INT108`, `CSE306`) use **course symlinks (`linkTargetId`)** so notes uploaded once appear across every branch.
  - Optional blocks (**Syllabus**, **Notice**, **Course Info**) only render when present—if a subject has no syllabus yet, no empty placeholder appears; logged-in students see a subtle *"Contribute Syllabus"* option.
- **Zero-Egress Private Storage (Cloudflare R2 + Worker)**:
  - R2 bucket stays private (`r2.dev` disabled); PDFs stream only after the Cloudflare Worker verifies the caller's Firebase ID Token and checks Firestore permissions (`published` vs `pending`).
  - Rejected uploads are deleted from R2 immediately.
  - Published catalog snapshots cache at the Cloudflare Edge (**0 Firestore reads** for guests browsing 200+ streams).
- **Client-Side Upload Size Optimization**:
  - Converts camera/gallery handwritten note images into compressed PDFs locally.
  - Inspects existing PDFs via `pdfrx`: preserves crisp vector text on digital PDFs while offering 1-tap scan downsampling + grayscale optimization for bloated scanned PDFs, plus SHA-256 deduplication.
- **Encrypted In-App Caching**:
  - Encrypts cached PDFs with AES-256-GCM inside **OPFS / IndexedDB** (Web) or `ApplicationSupportDirectory` (Mobile/Desktop), keyed by `(materialId, sha256)` with LRU eviction + exam pinning.
  - In-app `pdfrx` viewer disables export/print shortcuts, adds a subtle user watermark overlay, and enables Android/iOS screenshot protection via `screen_protector`.

## Repository Structure

```text
├── apps/flutter_app/            # Cross-platform Flutter app (Web PWA + Mobile + Desktop)
├── backend/cloudflare-worker/   # TypeScript Worker (Firebase JWT verify, R2 streaming, catalog snapshot)
├── backend/firebase/            # firebase.json, firestore.rules, firestore.indexes.json
├── tools/seed_catalog/          # Starter LPU catalog JSON, validator & CSV converter
└── .github/workflows/           # CI/CD: PR checks, prod Web+Worker deploy, Mobile/Desktop releases
```

## Setup & Deployment (No Local Flutter Required)

### 1. Firebase Setup
1. Create a Firebase project on the Spark (free) plan and enable:
   - **Authentication** -> **Google** sign-in provider only.
   - **Cloud Firestore** -> Standard database.
   - **Hosting**.
2. Copy `backend/firebase/.firebaserc.example` to `backend/firebase/.firebaserc` and set your Firebase Project ID (or pass `--project` in CI).
3. Deploy rules and indexes (`firebase login` or CI):
   ```bash
   cd backend/firebase
   firebase deploy --only firestore
   ```
4. Seed `nodes` in Firestore from `tools/seed_catalog/lpu_catalog_seed.json`, and promote your own UID's document in `users/{uid}` to `role: "admin"` in the Firebase Console.

### 2. Cloudflare R2 + Worker Setup
1. Log in to Wrangler (`cd backend/cloudflare-worker && npx wrangler login`).
2. Create the private R2 bucket:
   ```bash
   npx wrangler r2 bucket create lpu-notes-storage
   ```
3. Update `FIREBASE_PROJECT_ID` and `ALLOWED_ORIGINS` in `backend/cloudflare-worker/wrangler.toml`, then deploy:
   ```bash
   npm install && npm run deploy
   ```

### 3. GitHub Actions CI/CD Secrets & Variables
Add these in your GitHub repository **Settings -> Secrets and variables -> Actions**:
- **Variables**:
  - `FIREBASE_PROJECT_ID`
  - `FIREBASE_AUTH_DOMAIN` (e.g. `your-project.firebaseapp.com`)
  - `WORKER_BASE_URL` (e.g. `https://lpu-notes-worker.your-subdomain.workers.dev`)
  - `GOOGLE_SERVER_CLIENT_ID` *(for Android/iOS Google Sign-In)*
- **Secrets**:
  - `FIREBASE_API_KEY`
  - `FIREBASE_APP_ID`
  - `FIREBASE_MESSAGING_SENDER_ID`
  - `FIREBASE_SERVICE_ACCOUNT` *(JSON key for Hosting/Firestore deploy)*
  - `CLOUDFLARE_API_TOKEN`
  - `CLOUDFLARE_ACCOUNT_ID`

Pushing to `main` automatically verifies tests, builds the Flutter Web PWA, deploys Firebase Hosting + Firestore rules/indexes, and deploys the Cloudflare Worker. Tagging `v*` (e.g. `v0.1.0`) builds Android APK, Windows, and Linux artifacts in GitHub Actions.
