#!/usr/bin/env python3
"""Build a verified flat course + curriculum catalog seed from data/syllabi/.

Zero external Python dependencies (uses stdlib + pdftotext).
Extracts course codes, titles, credits, L-T-P, and subject categories directly
from archived syllabus PDFs, flags header mismatches so mislabeled PDFs are
never seeded silently, and writes:
  - tools/seed_catalog/course_verification_report.json
  - tools/seed_catalog/lpu_catalog_seed.json
  - apps/flutter_app/assets/starter_catalog.json
"""

from __future__ import annotations

import glob
import json
import os
import re
import shutil
import subprocess
from datetime import datetime, timezone
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
COURSES_DIR = REPO_ROOT / "data" / "syllabi" / "courses"
MANIFEST_PATH = REPO_ROOT / "data" / "syllabi" / "manifest.json"
SEED_OUT = REPO_ROOT / "tools" / "seed_catalog" / "lpu_catalog_seed.json"
REPORT_OUT = REPO_ROOT / "tools" / "seed_catalog" / "course_verification_report.json"
ASSET_OUT = REPO_ROOT / "apps" / "flutter_app" / "assets" / "starter_catalog.json"

PREFIX_MAP: dict[str, tuple[str, str]] = {
    # prefix -> (subjectCategory, schoolId)
    "CSE": ("Computer Science (CSE)", "school_cse"),
    "CSC": ("Computer Science (CSE)", "school_cse"),
    "CSD": ("Computer Science (CSE)", "school_cse"),
    "CSG": ("Computer Science (CSE)", "school_cse"),
    "CSR": ("Computer Science (CSE)", "school_cse"),
    "INT": ("IT & Intelligent Systems (INT)", "school_cse"),
    "CAP": ("Computer Applications (CAP)", "school_ca"),
    "ECE": ("Electronics & Electrical (ECE)", "school_ece"),
    "MEC": ("Mechanical Engineering (MEC)", "school_me"),
    "MTH": ("Mathematics (MTH)", "school_sci"),
    "PHY": ("Physics (PHY)", "school_sci"),
    "CHE": ("Chemistry & Environment", "school_sci"),
    "PEA": ("Placement, Comm & Soft Skills", "school_hum"),
    "PEL": ("Placement, Comm & Soft Skills", "school_hum"),
    "PES": ("Placement, Comm & Soft Skills", "school_hum"),
    "PEV": ("Placement, Comm & Soft Skills", "school_hum"),
    "MGN": ("Business & Management", "school_biz"),
    "MKT": ("Business & Management", "school_biz"),
    "ENG": ("Languages & Humanities", "school_hum"),
    "FRN": ("Languages & Humanities", "school_hum"),
    "SPA": ("Languages & Humanities", "school_hum"),
    "PSY": ("Languages & Humanities", "school_hum"),
    "FST": ("Design & Fashion", "school_design"),
    "IXD": ("Design & Fashion", "school_design"),
}

SCHOOLS = [
    {"id": "school_cse", "title": "School of Computer Science & Engineering", "shortName": "CSE & IT", "order": 1},
    {"id": "school_ece", "title": "School of Electronics & Electrical Engineering", "shortName": "ECE & EE", "order": 2},
    {"id": "school_me", "title": "School of Mechanical Engineering", "shortName": "Mechanical", "order": 3},
    {"id": "school_ca", "title": "School of Computer Applications", "shortName": "Computer Apps", "order": 4},
    {"id": "school_biz", "title": "Lovely School of Business & Management", "shortName": "Business", "order": 5},
    {"id": "school_sci", "title": "School of Basic & Applied Sciences", "shortName": "Sciences", "order": 6},
    {"id": "school_design", "title": "School of Design & Architecture", "shortName": "Design & Fashion", "order": 7},
    {"id": "school_hum", "title": "School of Humanities, Languages & Skills", "shortName": "Skills & Humanities", "order": 8},
]

ACRONYMS = {
    "AI": "AI",
    "API": "API",
    "AWS": "AWS",
    "BI": "BI",
    "C": "C",
    "CAD": "CAD",
    "CAM": "CAM",
    "CA": "CA",
    "CS": "CS",
    "CSS": "CSS",
    "DBMS": "DBMS",
    "DSA": "DSA",
    "DSP": "DSP",
    "ECE": "ECE",
    "EDA": "EDA",
    "EE": "EE",
    "ERP": "ERP",
    "GIS": "GIS",
    "GUI": "GUI",
    "HTML": "HTML",
    "I": "I",
    "II": "II",
    "III": "III",
    "IV": "IV",
    "V": "V",
    "VI": "VI",
    "ICT": "ICT",
    "IOT": "IoT",
    "IP": "IP",
    "IT": "IT",
    "JS": "JS",
    "LAN": "LAN",
    "ML": "ML",
    "NLP": "NLP",
    "NOSQL": "NoSQL",
    "OO": "OO",
    "OOP": "OOP",
    "OOPS": "OOPs",
    "OS": "OS",
    "PCB": "PCB",
    "PHP": "PHP",
    "PLC": "PLC",
    "R": "R",
    "DBMS": "DBMS",
    "RF": "RF",
    "RPA": "RPA",
    "SDK": "SDK",
    "SEO": "SEO",
    "SOC": "SOC",
    "SQL": "SQL",
    "UI": "UI",
    "UX": "UX",
    "UI/UX": "UI/UX",
    "VLSI": "VLSI",
    "VR": "VR",
    "AR": "AR",
    "XML": "XML",
}

LOWER_WORDS = {"and", "of", "in", "to", "for", "with", "on", "at", "by", "using", "the", "a", "an"}

SOURCE_PRIORITY = {
    "lpuverto_26271": 100,
    "theillogicalraaj_2024_2027": 85,
    "LPU-Org_BTECH_CSE": 80,
    "ShreyGrg03_2022": 70,
    "SauravHathi_lpu_cse": 60,
    "Rakesh9100_2020_2024": 50,
    "lpude": 10,
}

MANUAL_TITLE_OVERRIDES = {
    "MGN101": "Principles of Management",
}


def smart_title(raw: str) -> str:
    cleaned = re.sub(r"\s+", " ", raw.strip())
    # Fix known typos/missing spaces in LPU PDF headers before hyphen normalization
    cleaned = cleaned.replace("UPPERINTERMEDIATE", "UPPER INTERMEDIATE")
    cleaned = re.sub(r"ADVANCED\s*-\s*VERBAL", "ADVANCED VERBAL", cleaned, flags=re.I)
    # Normalize hyphen spacing around roman numerals like "SKILLS -II" -> "SKILLS-II"
    cleaned = re.sub(r"\s*-\s*(I{1,3}|IV|V|VI)\b", r"-\1", cleaned, flags=re.I)
    cleaned = re.sub(r"-\s+", "-", cleaned)
    cleaned = re.sub(r"\s+-", "-", cleaned)

    tokens = cleaned.split(" ")
    out: list[str] = []
    for idx, tok in enumerate(tokens):
        if "-" in tok and len(tok) > 2:
            parts = [smart_word(p, idx == 0 and pi == 0) for pi, p in enumerate(tok.split("-"))]
            out.append("-".join(parts))
        else:
            out.append(smart_word(tok, idx == 0))
    return " ".join(out)


def smart_word(word: str, is_first: bool) -> str:
    # Preserve leading/trailing punctuation
    m = re.match(r"^([^A-Za-z0-9/+]*)(.*?)([^A-Za-z0-9/+]*)$", word)
    if not m:
        return word
    lead, core, trail = m.groups()
    if not core:
        return word
    upper = core.upper()
    if upper in ACRONYMS:
        return f"{lead}{ACRONYMS[upper]}{trail}"
    if "/" in core:
        parts = core.split("/")
        return f"{lead}{'/'.join(ACRONYMS.get(p.upper(), p.capitalize()) for p in parts)}{trail}"
    if not is_first and core.lower() in LOWER_WORDS:
        return f"{lead}{core.lower()}{trail}"
    if upper == "NODE.JS":
        return f"{lead}Node.js{trail}"
    if upper == "ANGULARJS":
        return f"{lead}AngularJS{trail}"
    if upper == "C++":
        return f"{lead}C++{trail}"
    if upper == "PYTHON":
        return f"{lead}Python{trail}"
    return f"{lead}{core.capitalize()}{trail}"


def extract_pdf_meta(pdf_path: Path, expected_code: str) -> dict:
    proc = subprocess.run(
        ["pdftotext", str(pdf_path), "-"],
        capture_output=True,
        text=True,
    )
    text = proc.stdout or ""
    lines = [l.strip() for l in text.splitlines() if l.strip()]
    header_code = None
    title = None
    credits = None
    ltp = None

    # Parse header code and title allowing optional space in code e.g. "INT 213: ..."
    code_re = re.compile(r"^([A-Z]{2,4})\s*(\d{3})\s*[:\-]\s*(.+)$")
    for line in lines[:8]:
        m = code_re.match(line)
        if m:
            header_code = f"{m.group(1)}{m.group(2)}".upper()
            title = m.group(3).strip()
            break

    head_blob = " ".join(lines[:12])
    cm = re.search(r"Credits\s*[:\-]\s*(\d+)", head_blob, re.I)
    if cm:
        credits = int(cm.group(1))
    lm = re.search(
        r"L\s*[:\-]\s*(\d+)\s*T\s*[:\-]\s*(\d+)\s*P\s*[:\-]\s*(\d+)",
        head_blob,
        re.I,
    )
    if lm:
        ltp = f"{lm.group(1)}-{lm.group(2)}-{lm.group(3)}"

    return {
        "headerCode": header_code,
        "rawTitle": title,
        "credits": credits,
        "ltp": ltp,
        "firstLines": lines[:4],
    }


def score_source(filename: str) -> tuple[int, str]:
    for tag, score in SOURCE_PRIORITY.items():
        if tag in filename:
            return score, tag
    return 0, "unknown"


def main() -> None:
    if not COURSES_DIR.is_dir():
        raise SystemExit(f"Missing {COURSES_DIR}")

    manifest_map: dict[str, list[dict]] = {}
    if MANIFEST_PATH.exists():
        manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
        for entry in manifest.get("files", []):
            code = (entry.get("courseCode") or "").upper()
            if code:
                manifest_map.setdefault(code, []).append(entry)

    verified_courses: list[dict] = []
    report_items: list[dict] = []
    flagged: list[dict] = []

    for cdir in sorted(p for p in COURSES_DIR.iterdir() if p.is_dir()):
        code = cdir.name.upper()
        prefix_m = re.match(r"^([A-Z]+)", code)
        prefix = prefix_m.group(1) if prefix_m else "OTHER"
        category, school_id = PREFIX_MAP.get(prefix, ("General / Other", "school_hum"))

        pdfs = sorted(cdir.glob("*.pdf"))
        pdfs_scored = sorted(
            pdfs,
            key=lambda p: score_source(p.name)[0],
            reverse=True,
        )

        best_meta = None
        best_pdf = None
        flags: list[str] = []

        for pdf in pdfs_scored:
            meta = extract_pdf_meta(pdf, code)
            if meta["headerCode"]:
                best_meta = meta
                best_pdf = pdf
                break

        if best_meta is None and pdfs_scored:
            best_pdf = pdfs_scored[0]
            best_meta = extract_pdf_meta(best_pdf, code)

        if best_meta and best_meta["headerCode"] and best_meta["headerCode"] != code:
            flags.append(
                f"HEADER_MISMATCH: dir={code}, pdf_header={best_meta['headerCode']}"
            )
            # Exclude mislabeled PDFs from auto-seeded catalog so no wrong title enters prod
            entry = {
                "code": code,
                "status": "excluded_needs_review",
                "prefix": prefix,
                "subjectCategory": category,
                "schoolId": school_id,
                "headerCode": best_meta["headerCode"],
                "rawTitle": best_meta["rawTitle"],
                "pdf": str(best_pdf.relative_to(REPO_ROOT)) if best_pdf else None,
                "flags": flags,
            }
            flagged.append(entry)
            report_items.append(entry)
            continue

        if "equiv_" in (best_pdf.name if best_pdf else ""):
            flags.append("EQUIVALENT_SYLLABUS: distance-education equivalent PDF")

        if code in MANUAL_TITLE_OVERRIDES:
            title = MANUAL_TITLE_OVERRIDES[code]
        elif best_meta and best_meta["rawTitle"]:
            title = smart_title(best_meta["rawTitle"])
        else:
            title = code
            flags.append("MISSING_TITLE")

        if best_pdf and code == "INT213" and best_meta and best_meta["headerCode"] == "INT213":
            if any("INT 213" in l for l in best_meta.get("firstLines", [])):
                flags.append("HEADER_SPACE_NORMALIZED")

        source_tag = score_source(best_pdf.name)[1] if best_pdf else "unknown"
        sem_hints = sorted(
            {
                e.get("semester")
                for e in manifest_map.get(code, [])
                if e.get("semester")
            }
        )

        # Build compact display course record for the app snapshot
        course_record = {
            "code": code,
            "title": title,
            "prefix": prefix,
            "subjectCategory": category,
            "schoolId": school_id,
            "credits": best_meta["credits"] if best_meta else None,
            "ltp": best_meta["ltp"] if best_meta else None,
            "semesterHint": sem_hints[0] if sem_hints else None,
            "syllabusPdfCount": len(pdfs),
            "syllabusSourceTag": source_tag,
            "isVisible": True,
            "materialCount": 0,
        }
        verified_courses.append(course_record)

        report_entry = {
            **course_record,
            "status": "verified_with_note" if flags else "verified",
            "headerCode": best_meta["headerCode"] if best_meta else None,
            "primaryPdf": str(best_pdf.relative_to(REPO_ROOT)) if best_pdf else None,
            "flags": flags,
        }
        report_items.append(report_entry)
        if flags:
            flagged.append(report_entry)

    # Filter curricula strictly to course codes that exist in verified_courses
    verified_codes = {c["code"] for c in verified_courses}

    def pick(*codes: str) -> list[str]:
        return [c for c in codes if c in verified_codes]

    curricula = [
        {
            "id": "btech-cse-core",
            "title": "B.Tech Computer Science & Engineering",
            "programCode": "P132",
            "schoolId": "school_cse",
            "scheme": "Core & 2025/2026 Tracks",
            "semesters": [
                {
                    "semester": 1,
                    "label": "Semester 1",
                    "courseCodes": pick("INT108", "MTH174", "CSE111", "CSE101", "ECE249", "PHY110", "PEL121", "PEL125"),
                },
                {
                    "semester": 2,
                    "label": "Semester 2",
                    "courseCodes": pick("CSE202", "CSE205", "CSE211", "CHE110", "ECE279", "MEC135", "MTH166", "PEL130"),
                },
                {
                    "semester": 3,
                    "label": "Semester 3",
                    "courseCodes": pick("CSE306", "CSE307", "CSE310", "CSE316", "CSE320", "INT219", "MTH302", "PEA305"),
                },
                {
                    "semester": 4,
                    "label": "Semester 4",
                    "courseCodes": pick("CSE322", "CSE325", "CSE326", "CSE332", "CSE408", "INT306", "MTH401", "PEA306"),
                },
                {
                    "semester": 5,
                    "label": "Semester 5",
                    "courseCodes": pick("CSE329", "CSE330", "INT217", "INT222", "INT252", "INT331", "PEA307", "PES318"),
                },
                {
                    "semester": 6,
                    "label": "Semester 6",
                    "courseCodes": pick("CSE423", "CSE427", "INT234", "INT244", "INT250", "INT344", "INT404", "PEA308"),
                },
            ],
        },
        {
            "id": "btech-cse-ai-data",
            "title": "B.Tech CSE — AI, ML & Data Science",
            "programCode": "P132-AI",
            "schoolId": "school_cse",
            "scheme": "Specialization Track",
            "semesters": [
                {
                    "semester": 1,
                    "label": "Core Foundations",
                    "courseCodes": pick("INT108", "MTH174", "CSG202", "CSR101", "INT213"),
                },
                {
                    "semester": 2,
                    "label": "Data & ML Track",
                    "courseCodes": pick("INT217", "INT232", "INT233", "INT234", "INT254", "INT344", "INT354"),
                },
                {
                    "semester": 3,
                    "label": "Cloud, Web & Security",
                    "courseCodes": pick("CSC301", "CSC302", "CSC303", "CSC307", "INT244", "INT250", "INT330", "INT331"),
                },
            ],
        },
        {
            "id": "btech-ece",
            "title": "B.Tech Electronics & Communication Engineering",
            "programCode": "P133",
            "schoolId": "school_ece",
            "scheme": "Core Track",
            "semesters": [
                {
                    "semester": 1,
                    "label": "Foundation Courses",
                    "courseCodes": pick("ECE120", "ECE128", "ECE131", "ECE140", "ECE181", "ECE183", "INT108"),
                },
                {
                    "semester": 2,
                    "label": "Core Electronics",
                    "courseCodes": pick("ECE213", "ECE216", "ECE220", "ECE237", "ECE244", "ECE245", "ECE246", "ECE249", "ECE279"),
                },
            ],
        },
        {
            "id": "skills-placement",
            "title": "Placement, Communication & Verbal Skills",
            "programCode": "PEV/PEA",
            "schoolId": "school_hum",
            "scheme": "Common Across Programs",
            "semesters": [
                {
                    "semester": 1,
                    "label": "Analytical Skills",
                    "courseCodes": pick("PEA305", "PEA306", "PEA307", "PEA308"),
                },
                {
                    "semester": 2,
                    "label": "Communication & Soft Skills",
                    "courseCodes": pick("PEL121", "PEL125", "PEL130", "PEL131", "PEL132", "PEL134", "PEL136", "PES318", "PES319", "PES390"),
                },
                {
                    "semester": 3,
                    "label": "Verbal Ability",
                    "courseCodes": pick("PEV106", "PEV107", "PEV113", "PEV114", "PEV301"),
                },
            ],
        },
        {
            "id": "business-design-electives",
            "title": "Management, Design & Open Electives",
            "programCode": "OPEN",
            "schoolId": "school_biz",
            "scheme": "Cross-School Electives",
            "semesters": [
                {
                    "semester": 1,
                    "label": "Management & Marketing",
                    "courseCodes": pick("MGN101", "MKT309"),
                },
                {
                    "semester": 2,
                    "label": "Design & Creative",
                    "courseCodes": pick("CAP806", "CAP807", "FST801", "FST803", "IXD801"),
                },
                {
                    "semester": 3,
                    "label": "Languages & Humanities",
                    "courseCodes": pick("ENG608", "FRN602", "SPA107", "PSY293"),
                },
            ],
        },
    ]

    now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    seed = {
        "version": 2,
        "schema": "flat_courses_v2",
        "updatedAt": now_iso,
        "description": (
            "Simplified flat LPU course & curriculum catalog built from verified "
            "syllabus PDF headers. Courses are keyed by unique uppercase code; "
            "curricula reference course codes without symlinks or subfolders."
        ),
        "schools": SCHOOLS,
        "courses": verified_courses,
        "curricula": curricula,
    }

    report = {
        "generatedAt": now_iso,
        "totalCourseDirs": len(report_items),
        "verifiedCount": len(verified_courses),
        "flaggedCount": len(flagged),
        "flagged": flagged,
        "items": report_items,
    }

    SEED_OUT.write_text(json.dumps(seed, indent=2) + "\n", encoding="utf-8")
    REPORT_OUT.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    shutil.copyfile(SEED_OUT, ASSET_OUT)

    print(
        f"Built catalog seed: {len(verified_courses)} verified courses, "
        f"{len(curricula)} curricula, {len(SCHOOLS)} schools, "
        f"{len(flagged)} flagged item(s)."
    )
    for f in flagged:
        print(f"  FLAG [{f['status']}] {f['code']}: {f['flags']}")


if __name__ == "__main__":
    main()
