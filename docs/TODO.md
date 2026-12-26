# TODO

## Current — Verify & Finish CSE Rollout
- [ ] Re-authenticate Wrangler (`cd backend/cloudflare-worker && npx wrangler login` or set `CLOUDFLARE_API_TOKEN`) and run `GOOGLE_APPLICATION_CREDENTIALS=./lpu-notes-app-26-firebase-adminsdk-fbsvc-42c6a774fe.json node tools/scrape_materials/upload_materials.mjs` to upload the remaining CSE PDFs & backfill `folder`/`unit`/`unitTitle` across all 886 docs.
- [ ] Add `FIREBASE_MEASUREMENT_ID` (`G-P7JG20E10Q`) GitHub Actions variable for Web GA4, refresh `GOOGLE_SERVICES_JSON` from Firebase Console if changed, and click **Send changes for review** on Play Console Publishing overview.
- [ ] Verify `CSE101`, `CSE202`, and `CSE306` materials in the web & mobile app (`pdfrx` rendering, dark-mode invert, offline pinning).
- [x] Tighten textbook exclusions (`deisenroth` in `INT254`, `Python_Machine_Learning.pdf` in `INT354`).
- [ ] Optional: add Ghostscript `/screen` pass for >8 MB scanned PDFs (`CSE310` `Unit_1` / `Unit_2` ~16 MB).
- [x] Parallelize `r2Put` in `tools/scrape_materials/upload_materials.mjs`.
- [ ] Commit & push app changes to `main` so GitHub Actions deploys the updated Flutter Web PWA (folder grouping + Analytics + Privacy Policy).

## Completed — Unit / Subfolder Support in App
- [x] Add optional `folder`, `unit`, and `unitTitle` fields to `MaterialItem`, `MaterialRepository`, `firestore.rules` (deployed), and `upload_materials.mjs`.
- [x] Group materials by Unit 1–6 / custom folders / `General` inside `CourseDetailScreen` (flat when uncategorized, 0 extra Firestore reads).
- [x] Add optional `Folder / Unit` selector to `UploadScreen` and `Assign Folder / Unit` dialog to `CourseDetailScreen` & `ModerationScreen` for moderators/faculty.

## Later — Format Conversion & Non-CSE Expansion
- [ ] Add offline LibreOffice (`.ppt`/`.pptx`/`.docx` → PDF) + image-bundling pipeline for non-PDF materials.
- [ ] Expand curated material sourcing beyond `school_cse` (`MTH*`, `ECE*`, `PHY*`, `CHE*`, `MEC*`, `CAP*`, `PEA/PEL/PES/PEV`).
