# Self-Hosting & Deployment Guide

This guide covers deploying your own instance of **LPU Notes** using **Firebase (Spark Free Plan)**, **Cloudflare (R2 + Workers Free Tier)**, and **GitHub Actions** (zero local Flutter SDK installation required).

## Architecture Overview

- **Frontend PWA / Mobile / Desktop**: Flutter (`apps/flutter_app/`) hosted on Firebase Hosting.
- **Auth & Database**: Firebase Auth (Google Sign-In only) + Cloud Firestore (`asia-south2` Delhi).
- **Private Storage & Edge Cache**: Cloudflare R2 (`lpu-notes-storage`) accessed strictly through `backend/cloudflare-worker/` with zero egress fees and a built-in `9.5 GB` storage + `800k/month` Class A write safety cap.

---

## 1. Firebase Setup

1. Create a Firebase project on the Spark (free) plan and enable:
   - **Authentication** -> **Google** sign-in provider.
   - **Cloud Firestore** -> `(default)` Standard database (`asia-south2`).
   - **Hosting**.
2. Copy `.firebaserc.example` to `.firebaserc` and set your Firebase Project ID.
3. Deploy Firestore rules & indexes from the repository root:
   ```bash
   firebase deploy --only firestore
   ```
4. Seed starter academic nodes into Firestore:
   ```bash
   GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json \
     node tools/seed_catalog/seed_firestore.mjs
   ```
5. Sign in once in the app, then promote your user's `role` field in Firestore `users/{uid}` to `"admin"`.

---

## 2. Cloudflare R2 + Worker Setup

1. Enable **R2** in your Cloudflare Dashboard.
2. Create the private R2 bucket and add a 14-day cleanup lifecycle rule for unreviewed pending uploads:
   ```bash
   cd backend/cloudflare-worker
   npx wrangler login
   npx wrangler r2 bucket create lpu-notes-storage
   npx wrangler r2 bucket lifecycle add lpu-notes-storage expire-stale-pending pending/ --expire-days 14
   ```
3. Update `FIREBASE_PROJECT_ID` and `ALLOWED_ORIGINS` in `backend/cloudflare-worker/wrangler.toml`, then deploy:
   ```bash
   npm ci && npm run deploy
   ```
4. **Cost Safety Tips**:
   - Keep **Workers on the Free Plan** (`100k req/day` hard stop, \$0).
   - Keep `MAX_STORAGE_BYTES = "9500000000"` (`9.5 GB`, under R2's 10 GB/month free allowance) in `wrangler.toml`.
   - Set an informational **\$5 Budget Alert** in Cloudflare Dashboard → **Manage Account → Billing → Billable Usage → Create budget alert**.

---

## 3. GitHub Actions CI/CD Secrets & Variables

Configure these in **Settings → Secrets and variables → Actions**:

- **Variables**:
  - `FIREBASE_PROJECT_ID`
  - `FIREBASE_AUTH_DOMAIN`
  - `WORKER_BASE_URL`
  - `CLOUDFLARE_ACCOUNT_ID`
  - `GOOGLE_SERVER_CLIENT_ID` *(optional, for mobile Google Sign-In)*
- **Secrets**:
  - `FIREBASE_API_KEY`
  - `FIREBASE_APP_ID`
  - `FIREBASE_ANDROID_APP_ID`
  - `FIREBASE_MESSAGING_SENDER_ID`
  - `FIREBASE_SERVICE_ACCOUNT` *(needs Firebase Hosting Admin; add Service Usage Consumer + Firebase Rules Admin + Cloud Datastore Index Admin if using `deploy-firestore.yml`)*
  - `CLOUDFLARE_API_TOKEN` *(needs Workers Scripts: Edit + Workers R2 Storage: Edit)*

Pushing to `main` automatically runs tests, builds the Flutter Web PWA, deploys the Cloudflare Worker, deploys Firebase Hosting, and syncs Firestore rules & indexes. Tagging `v*` builds Android APK, Linux, and Windows packages.
