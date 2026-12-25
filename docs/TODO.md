# TODO

## Current — Verify & Finish CSE Rollout
- [ ] Add `FIREBASE_MEASUREMENT_ID` (`G-P7JG20E10Q`) GitHub Actions variable for Web GA4, refresh `GOOGLE_SERVICES_JSON` from Firebase Console if changed, and click **Send changes for review** on Play Console Publishing overview.
- [ ] Verify `CSE101`, `CSE202`, and `CSE306` materials in the web & mobile app (`pdfrx` rendering, dark-mode invert, offline pinning).
- [x] Tighten textbook exclusions (`deisenroth` in `INT254`, `Python_Machine_Learning.pdf` in `INT354`).
- [ ] Optional: add Ghostscript `/screen` pass for >8 MB scanned PDFs (`CSE310` `Unit_1` / `Unit_2` ~16 MB).
- [x] Parallelize `r2Put` in `tools/scrape_materials/upload_materials.mjs` (6x concurrency).
- [ ] Push the remaining 37 CSE courses once `CSE101`, `CSE202`, and `CSE306` are verified in the app.
- [ ] Commit & push app + `firestore.rules` changes to `main` so GitHub Actions deploys Firestore rules and the updated Flutter Web PWA with in-app notifications.

## Next — Unit / Subfolder Support in App
- [ ] Add optional `unit`, `unitTitle`, and/or `folder` fields to `MaterialItem`, `types.ts`, and `firestore.rules` (via `firestore-rules-author`).
- [ ] Group materials by Unit 1–6 / `PYQ` / `Lab` / `General` inside `CourseDetailScreen` instead of a flat list.
- [ ] Add optional Unit selector to `UploadScreen`.

## Later — Format Conversion & Non-CSE Expansion
- [ ] Add offline LibreOffice (`.ppt`/`.pptx`/`.docx` → PDF) + image-bundling pipeline for non-PDF materials.
- [ ] Expand curated material sourcing beyond `school_cse` (`MTH*`, `ECE*`, `PHY*`, `CHE*`, `MEC*`, `CAP*`, `PEA/PEL/PES/PEV`).
