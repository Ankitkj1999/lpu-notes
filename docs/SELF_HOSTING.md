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
  - `FIREBASE_MEASUREMENT_ID` *(optional, GA4 `G-...` measurement ID for Web Firebase Analytics)*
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

## Android Play Console & Signed Releases

The [`.github/workflows/release-apps.yml`](../.github/workflows/release-apps.yml) workflow builds a signed Play Store App Bundle (`app-release.aab`) and Release APK (`app-release.apk`) for package ID `com.lpunotes.lpu_notes` (`minSdk 24`, `targetSdk 35`, ProGuard shrinking enabled).

### Required Android GitHub Secrets & Variables

- **GitHub Secrets**:
  - `ANDROID_KEYSTORE_BASE64`: Base64-encoded Android upload keystore (`.p12`/`.jks`).
  - `ANDROID_KEYSTORE_PASSWORD`: Keystore password.
  - `ANDROID_KEY_ALIAS`: Signing key alias (e.g. `upload`).
  - `ANDROID_KEY_PASSWORD`: Signing key password.
  - `GOOGLE_SERVICES_JSON`: Raw contents of `google-services.json` from Firebase Console.
  - `FIREBASE_ANDROID_APP_ID`: Firebase Android app ID (`1:<project_number>:android:<app_id>`).
  - `PLAY_STORE_SERVICE_ACCOUNT` *(optional)*: Google Play Android Publisher API service-account JSON to auto-upload `.aab` builds to the `internal` track as a draft.
- **GitHub Variable**:
  - `GOOGLE_SERVER_CLIENT_ID`: OAuth 2.0 Web Client ID (`client_type: 3` from `google-services.json`) required by `google_sign_in` on Android.

### Play Console Setup Steps

1. Trigger **Release Mobile & Desktop Apps** manually (`workflow_dispatch`) or push a semantic version tag (`v0.1.0`), then download the `lpu-notes-android-aab` and `lpu-notes-android-apk` artifacts.
2. Create the app in Google Play Console (`com.lpunotes.lpu_notes`), enroll in **Play App Signing**, and upload `app-release.aab` to Internal Testing.
3. In Play Console (**Setup -> App integrity -> App signing**), copy Google's **App signing key certificate SHA-1 and SHA-256** and add both to Firebase Console (**Project settings -> Your apps -> Android (`com.lpunotes.lpu_notes`)**) alongside your upload key fingerprints so Google Sign-In works for Play Store installs.
4. Set the store Privacy Policy URL to `https://lpunotes.web.app/privacy`.
