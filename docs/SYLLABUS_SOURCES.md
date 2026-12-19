# LPU Syllabus & Study Material Sources Tracker

This document tracks candidate public sources for LPU course syllabi (PDFs and structured unit outlines), their verification status, coverage against the current catalog in [`tools/seed_catalog/lpu_catalog_seed.json`](../tools/seed_catalog/lpu_catalog_seed.json), and technical/legal constraints.

> **Current Starter Catalog Courses (5 unique `course` nodes + 2 symlinks):**
> - `INT108` — Python Programming (`course_int108`, linked as `link_ece_int108`)
> - `MTH174` — Engineering Mathematics (`course_mth174`)
> - `CSE306` — Computer Networks (`course_cse306`, linked as `link_aiml_cse306`)
> - `CSE202` — Object Oriented Programming (`course_cse202`)
> - `MGN101` — Principles of Management (`course_mgn101`)

---

## Quick Coverage Matrix (Starter Courses)

| Course | Title | Best Direct Syllabus PDF Source(s) | Notes |
| :--- | :--- | :--- | :--- |
| `INT108` | Python Programming | `LPU-Org/BTECH_CSE`, `notes.lpuverto.xyz` (`/notes-syllabus/Sem1/26271/INT108/INT108_Syllabus.pdf`) | Both verified `200 OK` PDFs (~94 KB on GitHub). |
| `MTH174` | Engineering Mathematics | `LPU-Org/BTECH_CSE`, `notes.lpuverto.xyz` (`/notes-syllabus/Sem1/26271/MTH174/MTH174_Syllabus.pdf`) | Both verified `200 OK` PDFs (~88 KB on GitHub). |
| `CSE202` | Object Oriented Programming | `LPU-Org/BTECH_CSE`, `Rakesh9100/...`, `SauravHathi/lpu-cse`, `notes.lpuverto.xyz` (`/notes-syllabus/Sem3/26271/CSE202/CSE202_Syllabus.pdf`) | Verified `200 OK` PDFs (~100–136 KB, 2 pages). |
| `CSE306` | Computer Networks | `LPU-Org/BTECH_CSE`, `Rakesh9100/...`, `notes.lpuverto.xyz` (`/notes-syllabus/Sem3/26271/CSE306/CSE306_Syllabus.pdf`) | Verified `200 OK` PDFs (~85–196 KB; `Rakesh9100` copy verified with `pdftotext`: CO1–CO6 + Units I–VI). |
| `MGN101` | Principles of Management | *(Partial)* `ebooks.lpude.in` (`DCOM102_DMGT101_PRINCIPLES_AND_PRACTICES_OF_MANAGEMENT.pdf`) | ~33 MB full LPUDE SLM booklet (exceeds `AppConfig.maxUploadPdfBytes` = 25 MiB unless syllabus pages are extracted). Distance equivalent (`DMGT101`), not exact on-campus `MGN101` handout. |

---

## 1. Student-Maintained GitHub Repositories (Plausible — High Value)

Direct raw file URLs (`https://raw.githubusercontent.com/<owner>/<repo>/HEAD/<path>`) and GitHub Trees API are publicly accessible without authentication or anti-bot gates.

### Verified Repositories

1. **`LPU-Org/BTECH_CSE`** *(804 entries, 265 PDFs)*
   - **Coverage:** Covers **all 4 B.Tech CSE starter courses** plus 25+ additional courses across 1st–3rd year:
     - `1st_year/INT108-PythonProgramming/Syllabus.pdf` (`200 OK`, ~94 KB)
     - `1st_year/MTH174-EngineeringMathematics/Syllabus.pdf` (`200 OK`, ~88 KB)
     - `2nd_year/Syllabus/CSE202-OOPs.pdf` (`200 OK`, ~100 KB)
     - `2nd_year/Syllabus/CSE306-Computer Networks.pdf` (`200 OK`, ~99 KB)
     - `1st_year/StudyResources/Syllabus_Combined.pdf`
     - Additional syllabi: `CHE110`, `CSE101`, `CSE111`, `CSE205`, `CSE211`, `CSE307`, `CSE310`, `CSE316`, `CSE320`, `CSE322`, `CSE325`, `CSE329`, `CSE330`, `CSE408`, `ECE249`, `ECE279`, `INT219`, `INT220`, `INT222`, `INT252`, `INT306`, `INT426`, `MEC135`, `MKT309`, `MTH302`, `MTH401`, `PEA307`, `PEA308`, `PEL121`, `PEL125`, `PEL130`, `PEL136`, `PEV113`, `PHY110`.
   - **Plausibility:** Excellent primary seed source for B.Tech CSE.

2. **`Rakesh9100/B.Tech-Study-Materials-LPU---Batch--2020-2024`** *(1,746 entries, 1,057 PDFs)*
   - **Coverage:** Semester-organized archive (Semesters 1–6) containing `CSE202` (`2nd Semester/Syllabus/CSE202.pdf`, `Instruction Plan(IP)/CSE202.pdf`) and `CSE306` (`4th Semester/Syllabus/CSE306.pdf`, `Instruction Plan(IP)/CSE306.pdf`), plus ~35+ syllabus PDFs (`CSE101`, `CSE205`, `CSE211`, `CSE307`, `CSE310`, `CSE316`, `CSE320`, `CSE322`, `CSE325`, `CSE326`, `CSE332`, `CSE408`, `CSE423`, `CSE427`, `INT213`, `INT254`, `INT306`, `INT344`, `INT354`, `INT404`, `MTH165`, `MTH166`, `MTH302`, `MTH401`, `CHE110`, `ECE131`, `ECE213`, `ECE216`, `MEC103`, `MEC107`, `PEA305`, `PEA308`, `PEL121`, `PEL131`, `PES318`, `PES319`, `PEV106`, `PEV107`, `PHY109`, `PHY119`, `CAP806`, `CAP807`).
   - **Plausibility:** High. Note that batch 2020–2024 course codes/units may differ slightly from 2025 schemes.

3. **`SauravHathi/lpu-cse`** *(523 PDFs)* + **`sauravhathi/lpu.CSE310`** + **`sauravhathi/CSE408`**
   - **Coverage:** `SauravHathi/lpu-cse` includes `Subjects/CSE202 - OBJECT ORIENTED PROGRAMMING/CSE202 sallybous.pdf` plus ~20+ syllabus PDFs (`CHE110`, `CSE205`, `CSE320`, `CSE322`, `CSE325`, `CSE332`, `CSE408`, `CSE423`, `CSE427`, `INT217`, `INT222`, `INT232`, `INT233`, `INT250`, `INT306`, `INT331`, `INT332`, `INT333`, `MTH165`, `MTH401`, `ECE213`, `PEA305`, `PEA308`, `PES319`, `PEV107`).
   - Per-subject repos verified:
     - `sauravhathi/lpu.CSE310` (`CSE310 syllabus.pdf`)
     - `sauravhathi/CSE408` (`CSE408 Syllabus.pdf`)
   - **Plausibility:** High.

4. **`ShreyGrg03/LPU_STUDY_MATERIAL`** *(6,164 entries, 1,945 PDFs)*
   - **Coverage:** Contains `LPU CSE 2022 (Curriculum).pdf` at root, `INT-108` and `MTH-174` notes/textbooks in `SEM-1 (ALL MATERIAL)/`, and 50+ syllabus PDFs across Semesters 3–5 specializations (Cloud Computing, Cyber Security, Data Science, Full Stack Web Dev, Machine Learning): `MTH_302`, `PEA_305`, `PEA_306`, `PEA_308`, `INT_217`, `INT_219`, `INT_220`, `INT_222`, `INT_232`, `INT_233`, `INT_234`, `INT_242`, `INT_244`, `INT_249`, `INT_250`, `INT_252`, `INT_254`, `INT_330`, `INT_331`, `INT_344`, `INT_354`, `INT_362`, `INT_363`, `INT_364`, `INT_432`, `CSE_224`, `FST_801`, `IXD_801`, `PEV_113`, `PEV_114`.
   - **Plausibility:** High for program-level curriculum mapping (`LPU CSE 2022 (Curriculum).pdf`) and Sem 3–5 specialization syllabi; lacks standalone `INT108`/`MTH174` syllabus PDFs.

5. **`theillogicalraaj/B.Tech-Study-Materials-LPU--Batch--2024-2027`** *(28 entries, 7 PDFs)*
   - **Coverage:** Newer batch (2024–2027) Sem 5 Cyber Security & Open Minor syllabi (`CSE-322`, `INT-244`, `INT-250`, `PEA-306`, `PEV-301`, `SPA-107`).
   - **Plausibility:** Good for newer-scheme courses as the repo grows.

6. **`Mjrocks3099/MCA-LPU-2SEM`** *(99 PDFs)*
   - **Coverage:** MCA Sem 2 materials (`CAP456`, `CAP457`, `CAP470`, `CAP471`, `CAP615`, `CAP680`, etc. — mostly books, PPTs, and assignments rather than standalone syllabus PDFs in the checked subset).
   - **Plausibility:** Moderate (useful for expanding `prog_mca` materials).

---

## 2. Student-Run Web Portals

1. **`notes.lpuverto.xyz`** *(Plausible — Direct PDFs Verified)*
   - **Important routing quirk:** Routes are **case-sensitive**! Lowercase `https://notes.lpuverto.xyz/sem-3/cse306` returns **HTTP 404**. The live semester routes linked from `https://notes.lpuverto.xyz/` (`200 OK`) are `/Sem1` through `/Sem8` with uppercase course codes.
   - **Verified course pages & "Download Syllabus" PDF links (all `200 OK`, `application/pdf`):**
     - `https://notes.lpuverto.xyz/Sem1/INT108` -> `https://notes.lpuverto.xyz/notes-syllabus/Sem1/26271/INT108/INT108_Syllabus.pdf`
     - `https://notes.lpuverto.xyz/Sem1/MTH174` -> `https://notes.lpuverto.xyz/notes-syllabus/Sem1/26271/MTH174/MTH174_Syllabus.pdf`
     - `https://notes.lpuverto.xyz/Sem3/CSE202` -> `https://notes.lpuverto.xyz/notes-syllabus/Sem3/26271/CSE202/CSE202_Syllabus.pdf`
     - `https://notes.lpuverto.xyz/Sem3/CSE306` -> `https://notes.lpuverto.xyz/notes-syllabus/Sem3/26271/CSE306/CSE306_Syllabus.pdf` (~196 KB)
   - **Additional Sem 3 routes discovered on `/Sem3`:** `/Sem3/CSE205`, `/Sem3/CSE211`, `/Sem3/CSE252`, `/Sem3/CSE253`, `/Sem3/CSE276`, `/Sem3/CSE423`, plus reappear batches (`/Sem3/reappear/25261/...`).
   - **Plausibility:** High — note the `26271` term code in the URL path suggests 2026–27 curriculum files.

2. **`lpunexus.xyz`** *(Partially Plausible — Structured HTML Only)*
   - `https://lpunexus.xyz` returns `200 OK` (Next.js app) with unit-wise syllabus outlines and notes for `INT108`, `MTH174`, `CSE202`, `CSE306`, etc., but does not expose direct `.pdf` links on the homepage. Useful for populating structured `blocks.syllabus.units` JSON rather than scraping PDFs.

3. **`scholix.app`** *(Not Usable for Scraping)*
   - Returned **HTTP 403** (Cloudflare protection). Do not automate/bypass.

---

## 3. Official On-Campus Programme Pages (`lpu.in`)

- **URLs checked:**
  - `https://www.lpu.in/programmes/` (`200 OK`)
  - `https://www.lpu.in/programmes/engineering/b-tech-computer-science` (`200 OK`, ~883 KB HTML)
- **What is actually there:**
  - Lists term/semester structure (`Semester` present), programme overview, short subject titles, outcomes, and institutional NIRF PDFs (`lpu.in/downloads/nirf/2026/...`).
  - **Confirmed gap:** Course codes (e.g., `CSE205`, `MTH174`) and unit-by-unit syllabus PDFs are **not** present on the page (`CSE205` = absent, `MTH174` = absent).
- **Pitfall — `lpu.in/nest/`:**
  - Verified that links under `lpu.in/nest/` (B.Tech, UG, PG, MBA, Lateral Entry) are **LPUNEST entrance exam syllabi** (Class 11/12 NCERT + aptitude), **not** university semester course syllabi.
- **Plausibility:** Useful **only** for scraping the master hierarchy (`School -> Program -> Semester -> Subject Title`), not course codes or unit syllabus PDFs.

---

## 4. LPU Distance Education (`lpude.in`) & LPU Online (`lpuonline.com`) + Legacy `ums.lpu.in`

| Source | Check Result | Plausibility & Notes |
| :--- | :--- | :--- |
| **`https://ebooks.lpude.in/`** | Root is `200 OK` (minimal shell, no directory listing), **direct PDF URLs work** (`200 OK`, `application/pdf`). | **Plausible for Distance/Management/Arts/CA courses**, e.g. `https://ebooks.lpude.in/management/bba/term_1/DCOM102_DMGT101_PRINCIPLES_AND_PRACTICES_OF_MANAGEMENT.pdf` (~33 MB). Because these are full Self-Learning Material (SLM) textbooks rather than 1–2 page syllabi, only the front syllabus pages should be extracted to stay well under `AppConfig.maxUploadPdfBytes` (25 MiB). |
| **`https://www.lpude.in/en/academics/curriculum`** | Timed out (`curl` exit 28); `https://www.lpude.in/` returns `200 OK` (Next.js app). | **Partially plausible** — may need inspection of the live Next.js routes or browser check if targeting ODL programme schemes. |
| **`https://www.lpuonline.com/centre-for-internal-quality-assurance`** & **`https://assets.lpuonline.com/ciqa/`** | Main `lpuonline.com` page is `200 OK`, **but** `assets.lpuonline.com/ciqa/Report/Part-I/` and `assets.lpuonline.com/pdf/CIQA-Report-2025-26.pdf` returned **HTTP 403** to `curl`. | **Blocked/Restricted for automated scraping** (`403` on `assets.lpuonline.com`). Even when accessible in a browser, ODL/Online codes use `D*` (Distance) and `E*` (Online) prefixes rather than regular on-campus codes. |
| **`https://ums.lpu.in/econnect/IpSyllabusSchemas/`** | Returned **HTTP 403** to `curl`. | **Not directly scrapable** without authorized access; legacy schemas are also outdated for 2025+ schemes. |

---

## 5. Gated / Non-Scrapable Sources (Do Not Scrape)

- **LPU UMS / LPU Touch / LMS:** Official up-to-date on-campus course handouts live behind university student authentication.
- **Scribd (`scribd.com`):** Hosts many user-uploaded LPU syllabi (`INT108`, `MTH174`, `CSE202`, `CSE306`, `MGN101`, `P132`), but is login/paywall-gated.

---

## Technical & Legal Notes for LPU Notes

1. **App Storage Model:** PDFs are not bundled inside the Flutter repo. They are stored in **Cloudflare R2** and indexed in Firestore `materials` with `type: "syllabus"` (see [`MaterialItem`](../apps/flutter_app/lib/domain/models/material_item.dart)), optionally linked from a course node via `blocks.syllabus.syllabusPdfMaterialId` ([`SyllabusBlock`](../apps/flutter_app/lib/domain/models/academic_node.dart)).
2. **Upload Size Cap:** [`AppConfig.maxUploadPdfBytes`](../apps/flutter_app/lib/config/app_config.dart#L33) enforces a `25 MiB` limit per PDF (keep scraped syllabus PDFs compact — most single-course syllabus PDFs are 80–200 KB).
3. **Copyright & Attribution:** University handouts and third-party student-uploaded PDFs may carry university copyright. Prefer:
   - Extracting structured unit breakdowns into `blocks.syllabus.units` in [`lpu_catalog_seed.json`](../tools/seed_catalog/lpu_catalog_seed.json) (which renders cleanly without storing third-party PDFs), and/or
   - Allowing verified students/admins to upload or link approved syllabus documents with clear provenance.
