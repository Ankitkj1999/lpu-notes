# Changes Log

- **`docs/SYLLABUS_SOURCES.md` — Track verified LPU syllabus & material sources**
  - *Reason:* Separate directly scrapable sources (`notes.lpuverto.xyz`, GitHub LPU repos, `ebooks.lpude.in`) from gated/entrance-only ones (`lpu.in/nest/`, Scribd, `403` endpoints).
- **`tools/scrape_syllabi/scrape_syllabi.py` — Archive 235 syllabus PDFs (148 courses) locally**
  - *Reason:* Keep verified syllabus PDFs organized under `data/syllabi/` (including extracted `MGN101` pages 4–5 from LPUDE) under the 25 MiB cap.
- **`tools/scrape_materials/aggregate_cse_pdfs.py` — Aggregate & Ghostscript-compress CSE PDFs**
  - *Reason:* Keep PDF-only (in-app `pdfrx` + dark-mode invert work only on PDFs, unlike Office files), exclude commercial textbooks, and compress `>= 500 KB` PDFs with `/ebook` (`1163.66 MB` → `849.98 MB`) to protect the 9.5 GB R2 free tier.
- **`tools/scrape_materials/classify_by_syllabus.py` — Sort CSE PDFs by syllabus Unit 1–6**
  - *Reason:* Quarantine 8 remaining textbooks (`90.46 MB`) and map 805/888 PDFs (`759.52 MB`) into unit folders + `PYQ/` + `Lab/` + `General/` to cut clutter.
- **`.gitignore` — Ignore `data/syllabi/` and `data/materials/`**
  - *Reason:* Keep local binary PDFs out of git history.
- **`tools/scrape_materials/upload_materials.mjs` — Publish CSE PDFs to R2 & Firestore**
  - *Reason:* Upload curated PDFs cleanly with `--courses` / `--dry-run`, 6x parallel `r2Put`, prefix unit-matched titles (`Unit N · ...`), preserve existing syllabi, and update `usage/ledger.json`. Pushed test batch (`CSE101`, `CSE202`, `CSE306`: 118 PDFs / `68.77 MB`).
- **In-app Firestore notifications (`announcements/{id}`)** (`93302e1`) — `backend/firebase/firestore.rules`, `apps/flutter_app/lib/.../announcement*`, `main.dart`, `app_dependencies.dart`, `app_router.dart`, `admin_screen.dart`, `tools/publish_announcement.mjs`, `apps/flutter_app/test/{domain/app_announcement_test.dart,ui/announcement_banner_test.dart}`
  - *Reason:* Let admins/moderators announce new materials, app updates, or feedback requests to all web/mobile users on launch with dismissible banner + bell sheet, without FCM complexity.
  - *Follow-ups:* Dispose dialog controllers / add `maxLength` and deactivate error handling in `admin_screen.dart`; consider `orderBy('createdAt', descending: true)` before `.limit(20)` if >20 active announcements are ever kept at once. Deploy `firestore.rules` and run Flutter CI on push.
- **Firebase Analytics telemetry + Privacy Policy + Android `AD_ID` opt-out (`analytics_service.dart`, `info_pages.dart`, `generate_seo_files.mjs`, `configure_android.mjs`)**
  - *Reason:* Track PII-free screen views (`logRoute`), course views (`course_view`), material opens/downloads/pins/upvotes, debounced searches (`search`), uploads (`material_upload`), and logins (`login`) across Web/Android/iOS/macOS; update Privacy Policy & Delete Account pages; remove `AD_ID` permission on Android since the app has zero ads.
