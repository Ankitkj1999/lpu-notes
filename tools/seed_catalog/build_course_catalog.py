#!/usr/bin/env python3
"""Build a verified flat course + curriculum catalog seed from:
  1. data/syllabi/courses/* (verified PDF headers & metadata)
  2. data/course_code.json (legacy reference course codes)

Excludes MGN101 (distance-ed equiv) and any mismatched PDF headers (e.g. INT432).
Writes:
  - tools/seed_catalog/course_verification_report.json
  - tools/seed_catalog/lpu_catalog_seed.json
  - apps/flutter_app/assets/starter_catalog.json
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from datetime import datetime, timezone
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
COURSES_DIR = REPO_ROOT / "data" / "syllabi" / "courses"
MANIFEST_PATH = REPO_ROOT / "data" / "syllabi" / "manifest.json"
REF_CODES_PATH = REPO_ROOT / "data" / "course_code.json"
SEED_OUT = REPO_ROOT / "tools" / "seed_catalog" / "lpu_catalog_seed.json"
REPORT_OUT = REPO_ROOT / "tools" / "seed_catalog" / "course_verification_report.json"
ASSET_OUT = REPO_ROOT / "apps" / "flutter_app" / "assets" / "starter_catalog.json"

EXCLUDED_CODES = {"MGN101"}

PREFIX_MAP: dict[str, tuple[str, str]] = {
    "CSE": ("Computer Science (CSE)", "school_cse"),
    "CSC": ("Computer Science (CSE)", "school_cse"),
    "CSD": ("Computer Science (CSE)", "school_cse"),
    "CSG": ("Computer Science (CSE)", "school_cse"),
    "CSR": ("Computer Science (CSE)", "school_cse"),
    "INT": ("IT & Intelligent Systems (INT)", "school_cse"),
    "CAP": ("Computer Applications (CAP)", "school_ca"),
    "ECE": ("Electronics & Electrical (ECE)", "school_ece"),
    "MEC": ("Mechanical Engineering (MEC)", "school_me"),
    "CIV": ("Civil Engineering (CIV)", "school_ce"),
    "MTH": ("Mathematics (MTH)", "school_sci"),
    "PHY": ("Physics (PHY)", "school_sci"),
    "CHE": ("Chemistry & Environment", "school_sci"),
    "BOT": ("Bioengineering & Biosciences", "school_bio"),
    "BTY": ("Bioengineering & Biosciences", "school_bio"),
    "FOT": ("Bioengineering & Biosciences", "school_bio"),
    "AGR": ("Agriculture & Forestry", "school_agri"),
    "ENT": ("Agriculture & Forestry", "school_agri"),
    "GPB": ("Agriculture & Forestry", "school_agri"),
    "HRT": ("Agriculture & Forestry", "school_agri"),
    "PTH": ("Agriculture & Forestry", "school_agri"),
    "SOL": ("Agriculture & Forestry", "school_agri"),
    "PEA": ("Placement, Comm & Soft Skills", "school_hum"),
    "PEL": ("Placement, Comm & Soft Skills", "school_hum"),
    "PES": ("Placement, Comm & Soft Skills", "school_hum"),
    "PEV": ("Placement, Comm & Soft Skills", "school_hum"),
    "MGN": ("Business & Management", "school_biz"),
    "MKT": ("Business & Management", "school_biz"),
    "ECO": ("Business & Management", "school_biz"),
    "FIN": ("Business & Management", "school_biz"),
    "HRM": ("Business & Management", "school_biz"),
    "OPR": ("Business & Management", "school_biz"),
    "BSL": ("Law & Governance", "school_law"),
    "LAW": ("Law & Governance", "school_law"),
    "PBA": ("Law & Governance", "school_law"),
    "ENG": ("Languages & Humanities", "school_hum"),
    "FRN": ("Languages & Humanities", "school_hum"),
    "SPA": ("Languages & Humanities", "school_hum"),
    "PSY": ("Languages & Humanities", "school_hum"),
    "FST": ("Design & Architecture", "school_design"),
    "IXD": ("Design & Architecture", "school_design"),
    "IFD": ("Design & Architecture", "school_design"),
    "URP": ("Design & Architecture", "school_design"),
}

SCHOOLS = [
    {"id": "school_cse", "title": "School of Computer Science & Engineering", "shortName": "CSE & IT", "order": 1},
    {"id": "school_ece", "title": "School of Electronics & Electrical Engineering", "shortName": "ECE & EE", "order": 2},
    {"id": "school_me", "title": "School of Mechanical Engineering", "shortName": "Mechanical", "order": 3},
    {"id": "school_ce", "title": "School of Civil Engineering", "shortName": "Civil", "order": 4},
    {"id": "school_ca", "title": "School of Computer Applications", "shortName": "Computer Apps", "order": 5},
    {"id": "school_biz", "title": "Lovely School of Business & Management", "shortName": "Business", "order": 6},
    {"id": "school_sci", "title": "School of Basic & Applied Sciences", "shortName": "Sciences", "order": 7},
    {"id": "school_agri", "title": "School of Agriculture", "shortName": "Agriculture", "order": 8},
    {"id": "school_bio", "title": "School of Bioengineering & Biosciences", "shortName": "Bio & Food", "order": 9},
    {"id": "school_law", "title": "School of Law & Public Policy", "shortName": "Law", "order": 10},
    {"id": "school_design", "title": "School of Design & Architecture", "shortName": "Design & Arch", "order": 11},
    {"id": "school_hum", "title": "School of Humanities, Languages & Skills", "shortName": "Skills & Humanities", "order": 12},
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
    "RF": "RF",
    "RPA": "RPA",
    "SAP": "SAP",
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
    "lpuverto_26271": (100, "2026-27"),
    "theillogicalraaj_2024_2027": (85, "2024-27"),
    "LPU-Org_BTECH_CSE": (80, "2022-24"),
    "ShreyGrg03_2022": (70, "2022"),
    "SauravHathi_lpu_cse": (60, "2021-24"),
    "Rakesh9100_2020_2024": (50, "2020-24"),
}


def smart_title(raw: str) -> str:
    cleaned = re.sub(r"\s+", " ", raw.strip())
    cleaned = cleaned.replace("UPPERINTERMEDIATE", "UPPER INTERMEDIATE")
    cleaned = re.sub(r"ADVANCED\s*-\s*VERBAL", "ADVANCED VERBAL", cleaned, flags=re.I)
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


def extract_pdf_meta(pdf_path: Path) -> dict:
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
        "textLength": len(" ".join(lines)),
    }


def score_source(filename: str) -> tuple[int, str, str]:
    for tag, (score, term) in SOURCE_PRIORITY.items():
        if tag in filename:
            return score, tag, term
    return 0, "unknown", ""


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

    courses_by_code: dict[str, dict] = {}
    report_items: list[dict] = []
    flagged: list[dict] = []

    for cdir in sorted(p for p in COURSES_DIR.iterdir() if p.is_dir()):
        code = cdir.name.upper()
        if code in EXCLUDED_CODES:
            flagged.append({"code": code, "status": "excluded_by_policy", "flags": ["EXCLUDED_EQUIV"]})
            continue

        prefix_m = re.match(r"^([A-Z]+)", code)
        prefix = prefix_m.group(1) if prefix_m else "OTHER"
        category, school_id = PREFIX_MAP.get(prefix, ("General / Other", "school_hum"))

        pdfs = sorted(cdir.glob("*.pdf"))
        pdfs_scored = sorted(
            pdfs,
            key=lambda p: score_source(p.name)[0],
            reverse=True,
        )

        # Pick highest-priority PDF whose header code matches dir code and has selectable text
        best_meta = None
        best_pdf = None
        for pdf in pdfs_scored:
            meta = extract_pdf_meta(pdf)
            if meta["headerCode"] == code and meta["textLength"] >= 120:
                best_meta = meta
                best_pdf = pdf
                break

        if best_meta is None:
            for pdf in pdfs_scored:
                meta = extract_pdf_meta(pdf)
                if meta["headerCode"] == code:
                    best_meta = meta
                    best_pdf = pdf
                    break

        if best_meta is None and pdfs_scored:
            best_pdf = pdfs_scored[0]
            best_meta = extract_pdf_meta(best_pdf)

        if best_meta and best_meta["headerCode"] and best_meta["headerCode"] != code:
            entry = {
                "code": code,
                "status": "excluded_needs_review",
                "prefix": prefix,
                "subjectCategory": category,
                "schoolId": school_id,
                "headerCode": best_meta["headerCode"],
                "rawTitle": best_meta["rawTitle"],
                "pdf": str(best_pdf.relative_to(REPO_ROOT)) if best_pdf else None,
                "flags": [f"HEADER_MISMATCH: dir={code}, pdf_header={best_meta['headerCode']}"],
            }
            flagged.append(entry)
            report_items.append(entry)
            continue

        title = smart_title(best_meta["rawTitle"]) if best_meta and best_meta["rawTitle"] else code
        _, source_tag, term = score_source(best_pdf.name) if best_pdf else (0, "unknown", "")
        sem_hints = sorted(
            {
                e.get("semester")
                for e in manifest_map.get(code, [])
                if e.get("semester")
            }
        )

        manifest_entry = next(
            (
                e
                for e in manifest_map.get(code, [])
                if best_pdf and e.get("localPath") == str(best_pdf.relative_to(REPO_ROOT))
            ),
            {},
        )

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
        courses_by_code[code] = course_record
        report_items.append(
            {
                **course_record,
                "status": "verified",
                "term": term,
                "primaryPdf": str(best_pdf.relative_to(REPO_ROOT)) if best_pdf else None,
                "sha256": manifest_entry.get("sha256"),
                "sizeBytes": manifest_entry.get("sizeBytes") or (best_pdf.stat().st_size if best_pdf else 0),
                "pageCount": manifest_entry.get("pageCount") or 1,
            }
        )

    # Merge additional legacy reference courses from data/course_code.json (without syllabi yet)
    added_from_ref = 0
    missing_syllabi: list[dict] = []
    if REF_CODES_PATH.exists():
        ref_rows = json.loads(REF_CODES_PATH.read_text(encoding="utf-8"))
        seen_ref: set[str] = set()
        for row in ref_rows:
            code = row["code"].strip().upper()
            if code in EXCLUDED_CODES or code in seen_ref:
                continue
            seen_ref.add(code)
            if code in courses_by_code:
                continue
            prefix_m = re.match(r"^([A-Z]+)", code)
            prefix = prefix_m.group(1) if prefix_m else "OTHER"
            category, school_id = PREFIX_MAP.get(prefix, ("General / Other", "school_hum"))
            title = smart_title(row["name"])
            courses_by_code[code] = {
                "code": code,
                "title": title,
                "prefix": prefix,
                "subjectCategory": category,
                "schoolId": school_id,
                "credits": None,
                "ltp": None,
                "semesterHint": None,
                "syllabusPdfCount": 0,
                "syllabusSourceTag": None,
                "isVisible": True,
                "materialCount": 0,
            }
            missing_syllabi.append({"code": code, "title": title, "subjectCategory": category})
            added_from_ref += 1

    verified_courses = sorted(courses_by_code.values(), key=lambda c: c["code"])
    verified_codes = set(courses_by_code.keys())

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
                {"semester": 1, "label": "Semester 1", "courseCodes": pick("INT108", "MTH174", "CSE111", "CSE101", "ECE249", "PHY110", "PEL121", "PEL125")},
                {"semester": 2, "label": "Semester 2", "courseCodes": pick("CSE202", "CSE205", "CSE211", "CHE110", "ECE279", "MEC135", "MTH166", "PEL130")},
                {"semester": 3, "label": "Semester 3", "courseCodes": pick("CSE306", "CSE307", "CSE310", "CSE316", "CSE320", "INT219", "MTH302", "PEA305")},
                {"semester": 4, "label": "Semester 4", "courseCodes": pick("CSE322", "CSE325", "CSE326", "CSE332", "CSE408", "INT306", "MTH401", "PEA306")},
                {"semester": 5, "label": "Semester 5", "courseCodes": pick("CSE329", "CSE330", "INT217", "INT222", "INT252", "INT331", "PEA307", "PES318")},
                {"semester": 6, "label": "Semester 6", "courseCodes": pick("CSE423", "CSE427", "INT234", "INT244", "INT250", "INT344", "INT404", "PEA308")},
            ],
        },
        {
            "id": "btech-cse-ai-data",
            "title": "B.Tech CSE — AI, ML & Data Science",
            "programCode": "P132-AI",
            "schoolId": "school_cse",
            "scheme": "Specialization Track",
            "semesters": [
                {"semester": 1, "label": "Core Foundations", "courseCodes": pick("INT108", "MTH174", "CSG202", "CSR101", "INT213")},
                {"semester": 2, "label": "Data & ML Track", "courseCodes": pick("INT217", "INT232", "INT233", "INT234", "INT254", "INT344", "INT354", "INT417")},
                {"semester": 3, "label": "Cloud, Web & Security", "courseCodes": pick("CSC301", "CSC302", "CSC303", "CSC307", "INT244", "INT250", "INT330", "INT331")},
            ],
        },
        {
            "id": "btech-ece",
            "title": "B.Tech Electronics & Communication Engineering",
            "programCode": "P133",
            "schoolId": "school_ece",
            "scheme": "Core Track",
            "semesters": [
                {"semester": 1, "label": "Foundation Courses", "courseCodes": pick("ECE120", "ECE128", "ECE131", "ECE140", "ECE181", "ECE183", "INT108")},
                {"semester": 2, "label": "Core Electronics", "courseCodes": pick("ECE206", "ECE207", "ECE213", "ECE216", "ECE220", "ECE237", "ECE244", "ECE245", "ECE246", "ECE249", "ECE279", "ECE303", "ECE305", "ECE308", "ECE310")},
            ],
        },
        {
            "id": "btech-me-ce",
            "title": "Mechanical & Civil Engineering",
            "programCode": "P135/P137",
            "schoolId": "school_me",
            "scheme": "Core Courses",
            "semesters": [
                {"semester": 1, "label": "Mechanical Engineering", "courseCodes": pick("MEC103", "MEC106", "MEC107", "MEC113", "MEC135", "MEC136", "MEC201", "MEC202", "MEC203", "MEC207", "MEC208", "MEC301", "MEC303")},
                {"semester": 2, "label": "Civil Engineering", "courseCodes": pick("CIV107", "CIV108", "CIV218", "CIV220", "CIV234", "CIV238", "CIV282", "CIV325", "CIV329", "CIV341", "CIV342", "CIV356", "CIV473")},
            ],
        },
        {
            "id": "bsc-agriculture",
            "title": "B.Sc (Hons.) Agriculture & Biosciences",
            "programCode": "P151",
            "schoolId": "school_agri",
            "scheme": "Core Courses",
            "semesters": [
                {"semester": 1, "label": "Agronomy & Soil", "courseCodes": pick("AGR105", "AGR114", "AGR206", "AGR207", "AGR220", "AGR223", "AGR254", "AGR312", "AGR313", "SOL114", "SOL123", "SOL214", "SOL220", "SOL314", "SOL315")},
                {"semester": 2, "label": "Horticulture, Genetics & Pathology", "courseCodes": pick("GPB101", "GPB201", "GPB202", "GPB251", "GPB301", "HRT141", "HRT142", "HRT241", "HRT242", "HRT340", "HRT341", "HRT342", "HRT350", "PTH213", "PTH223", "PTH313", "PTH323")},
            ],
        },
        {
            "id": "skills-placement",
            "title": "Placement, Communication & Verbal Skills",
            "programCode": "PEV/PEA",
            "schoolId": "school_hum",
            "scheme": "Common Across Programs",
            "semesters": [
                {"semester": 1, "label": "Analytical Skills", "courseCodes": pick("PEA305", "PEA306", "PEA307", "PEA308", "PEA515", "PEA516")},
                {"semester": 2, "label": "Communication & Soft Skills", "courseCodes": pick("PEL121", "PEL125", "PEL130", "PEL131", "PEL132", "PEL134", "PEL136", "PES314", "PES318", "PES319", "PES390")},
                {"semester": 3, "label": "Verbal Ability", "courseCodes": pick("PEV106", "PEV107", "PEV113", "PEV114", "PEV301")},
            ],
        },
        {
            "id": "business-design-electives",
            "title": "Management, Design & Open Electives",
            "programCode": "OPEN",
            "schoolId": "school_biz",
            "scheme": "Cross-School Electives",
            "semesters": [
                {"semester": 1, "label": "Management, Finance & Marketing", "courseCodes": pick("ECO515", "FIN501", "HRM501", "MGN223", "MGN232", "MGN313", "MGN504", "MGN514", "MGN538", "MGN904", "MGN911", "MKT202", "MKT309", "MKT501", "MKT903", "OPR602")},
                {"semester": 2, "label": "Design, Law & Humanities", "courseCodes": pick("CAP806", "CAP807", "FST801", "FST803", "IXD801", "IFD701", "URP821", "BSL902", "LAW899", "PBA397", "ENG608", "ENG889", "FRN602", "SPA107", "PSY293", "PSY802")},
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
            "syllabus PDF headers and reference course codes."
        ),
        "schools": SCHOOLS,
        "courses": verified_courses,
        "curricula": curricula,
    }

    report = {
        "generatedAt": now_iso,
        "syllabiVerifiedCount": len([r for r in report_items if r["status"] == "verified"]),
        "addedFromCourseCodeJson": added_from_ref,
        "totalCourses": len(verified_courses),
        "flaggedCount": len(flagged),
        "flagged": flagged,
        "missingSyllabiFromRef": missing_syllabi,
        "items": report_items,
    }

    SEED_OUT.write_text(json.dumps(seed, indent=2) + "\n", encoding="utf-8")
    REPORT_OUT.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    shutil.copyfile(SEED_OUT, ASSET_OUT)

    print(
        f"Built catalog seed: {len(verified_courses)} total courses "
        f"({len(report_items) - len([r for r in report_items if r['status'] != 'verified'])} with verified syllabus PDFs + "
        f"{added_from_ref} from course_code.json), {len(curricula)} curricula, {len(SCHOOLS)} schools."
    )
    print(f"Excluded/flagged: {len(flagged)}")


if __name__ == "__main__":
    main()
