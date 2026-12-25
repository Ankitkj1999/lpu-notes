#!/usr/bin/env python3
"""Classify local CSE PDF materials into syllabus units and flag/quarantine clutter.

Reads each course's syllabus PDF from data/syllabi/courses/<CODE>/ using pdftotext,
extracts Unit I..VI (or Unit 1..N) titles and keywords, inspects each material's
repoPath + filename + first 3 pages of text, quarantines remaining commercial
textbooks into data/materials/excluded/, and organizes course materials into:
  data/materials/courses/<CODE>/
    Unit_01_<slug>/
    Unit_02_<slug>/
    ...
    General/
    PYQ/
    Lab/

Updates data/materials/manifest.json and data/materials/INDEX.md.

Usage:
  python3 tools/scrape_materials/classify_by_syllabus.py
"""

from __future__ import annotations

import json
from pathlib import Path
import re
import shutil
import subprocess

REPO_ROOT = Path(__file__).resolve().parents[2]
SYLLABI_DIR = REPO_ROOT / "data" / "syllabi" / "courses"
MAT_ROOT = REPO_ROOT / "data" / "materials"
COURSES_DIR = MAT_ROOT / "courses"
EXCLUDED_DIR = MAT_ROOT / "excluded"
SEED_PATH = REPO_ROOT / "tools" / "seed_catalog" / "lpu_catalog_seed.json"

EXTRA_BOOK_PATTERNS = (
    "korth",
    "morris_mano",
    "mano_prentice",
    "prentice_hall",
    "klp",
    "k.l.p",
    "mishra",
    "kamthane",
    "kanetkar",
    "let_us_c",
    "pdfdrive",
    "fundamentals_of_python_first_programs",
    "computer_algorithms_introduction",
    "database_system_concepts",
    "theory_of_computer_science",
    "computer_system_architecture",
    "operating_system_concepts",
    "silberschatz",
    "galvin",
    "hopcroft",
    "sipser",
    "sommerville",
    "pressman",
    "herbert_schildt",
    "schildt",
    "bjarne",
    "stroustrup",
    "forouzan",
    "tanenbaum",
    "kurose",
    "stallings",
    "cormen",
    "deisenroth",
    "python_machine_learning",
)

ROMAN_MAP = {
    "I": 1,
    "II": 2,
    "III": 3,
    "IV": 4,
    "V": 5,
    "VI": 6,
    "VII": 7,
    "VIII": 8,
}

STOPWORDS = {
    "and", "the", "of", "in", "to", "for", "with", "on", "a", "an", "as", "by",
    "or", "is", "are", "using", "introduction", "basics", "concepts", "overview",
    "types", "system", "systems", "data", "programming", "computer", "unit",
    "part", "lecture", "notes", "session", "cse", "int", "lpu", "page",
}


def pdftotext(path: Path, max_pages: int | None = None) -> str:
    cmd = ["pdftotext"]
    if max_pages is not None:
        cmd.extend(["-f", "1", "-l", str(max_pages)])
    cmd.extend([str(path), "-"])
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    if res.returncode != 0:
        return ""
    return res.stdout.decode("utf-8", "ignore")


def slugify(text: str, max_len: int = 36) -> str:
    s = re.sub(r"[^A-Za-z0-9]+", "_", text).strip("_")
    return s[:max_len].strip("_") or "Unit"


def pick_syllabus_pdf(code: str) -> Path | None:
    d = SYLLABI_DIR / code
    if not d.exists():
        return None
    pdfs = sorted(d.glob("*.pdf"))
    if not pdfs:
        return None
    for pref in ("lpuverto", "LPU-Org", "Rakesh9100"):
        for p in pdfs:
            if pref in p.name:
                return p
    return pdfs[0]


def parse_syllabus_units(syllabus_pdf: Path) -> list[dict]:
    """Parse Unit I..VI / Unit 1..6 headings and topic keywords from syllabus PDF."""
    text = pdftotext(syllabus_pdf)
    if not text.strip():
        return []

    # Stop before List of Practicals / Text Books / References
    text = re.split(
        r"\n\s*(?:List of Practicals|Text Books|References|Course Outcomes)\b(?=\s*:|\s*\n)",
        text,
        flags=re.I,
    )
    # Keep portion starting from first Unit heading if present
    joined = "\n".join(text)
    unit_pattern = re.compile(
        r"(?im)^\s*Unit\s+(I{1,3}|IV|VI{0,3}|[1-8])\b\s*[:\-]?\s*(.*)$"
    )
    matches = list(unit_pattern.finditer(joined))
    if not matches:
        return []

    units: list[dict] = []
    for idx, m in enumerate(matches):
        raw_num = m.group(1).upper()
        unit_num = ROMAN_MAP.get(raw_num) or int(raw_num)
        start = m.end()
        end = matches[idx + 1].start() if idx + 1 < len(matches) else len(joined)
        body = (m.group(2) + "\n" + joined[start:end]).strip()
        # Trim trailing textbook/practical sections from last unit
        body = re.split(
            r"\n\s*(?:List of Practicals|Text\s*Books|Reference\s*Books|Recommended)\b",
            body,
            maxsplit=1,
            flags=re.I,
        )[0].strip()

        first_line = next((ln.strip() for ln in body.splitlines() if ln.strip()), f"Unit {unit_num}")
        title = first_line.split(":", 1)[0].strip(" :.-")
        if len(title) > 60 or len(title) < 3:
            title = f"Unit {unit_num}"

        tokens = re.findall(r"[a-zA-Z][a-zA-Z0-9+#]{2,}", body.lower())
        keywords = {t for t in tokens if t not in STOPWORDS}
        units.append(
            {
                "unit": unit_num,
                "title": title,
                "slug": slugify(title),
                "keywords": keywords,
            }
        )

    # Deduplicate by unit number keeping first occurrence
    seen: set[int] = set()
    unique_units: list[dict] = []
    for u in units:
        if u["unit"] not in seen:
            seen.add(u["unit"])
            unique_units.append(u)
    return sorted(unique_units, key=lambda u: u["unit"])


def detect_explicit_unit(repo_path: str, filename: str, header_text: str) -> int | None:
    """Detect explicit Unit 1..8 mention in path/filename/page-1 header."""
    for source in (repo_path, filename, header_text[:600]):
        m = re.search(
            r"\bunit[-_\s]*(IV|VIII|VII|VI|III|II|I|[1-8])\b",
            source,
            re.I,
        )
        if m:
            tok = m.group(1).upper()
            return ROMAN_MAP.get(tok) or int(tok)
    return None


def classify_unit_by_keywords(
    repo_path: str,
    filename: str,
    body_text: str,
    units: list[dict],
) -> tuple[int | None, int]:
    """Score material text against syllabus unit keywords. Returns (unit_num, score)."""
    if not units:
        return None, 0

    haystack = f"{repo_path} {filename} {body_text[:4000]}".lower()
    tokens = set(re.findall(r"[a-zA-Z][a-zA-Z0-9+#]{2,}", haystack))

    best_unit: int | None = None
    best_score = 0
    second_score = 0

    for u in units:
        overlap = tokens & u["keywords"]
        # Give extra weight to filename/path matches
        name_tokens = set(re.findall(r"[a-zA-Z][a-zA-Z0-9+#]{2,}", f"{repo_path} {filename}".lower()))
        score = len(overlap) + 3 * len(name_tokens & u["keywords"])
        if score > best_score:
            second_score = best_score
            best_score = score
            best_unit = u["unit"]
        elif score > second_score:
            second_score = score

    # Require meaningful signal so generic multi-unit docs stay in General
    if best_score < 4:
        return None, best_score
    if second_score > 0 and best_score - second_score < 2 and best_score < 8:
        return None, best_score
    return best_unit, best_score


def is_textbook_clutter(record: dict) -> bool:
    hay = f"{record.get('repoPath', '')} {record.get('localPath', '')}".lower()
    return any(pat in hay for pat in EXTRA_BOOK_PATTERNS)


def main() -> int:
    manifest_path = MAT_ROOT / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    files = manifest["files"]

    seed = json.loads(SEED_PATH.read_text(encoding="utf-8"))
    course_titles = {c["code"]: c.get("title", c["code"]) for c in seed.get("courses", [])}

    # Parse all available CSE syllabi
    syllabus_units: dict[str, list[dict]] = {}
    for code in sorted({f["courseCode"] for f in files}):
        spdf = pick_syllabus_pdf(code)
        if spdf:
            syllabus_units[code] = parse_syllabus_units(spdf)
        else:
            syllabus_units[code] = []

    kept: list[dict] = []
    excluded: list[dict] = []

    for rec in files:
        src_path = REPO_ROOT / rec["localPath"]
        if not src_path.exists():
            continue

        code = rec["courseCode"]
        if is_textbook_clutter(rec):
            ex_dir = EXCLUDED_DIR / code
            ex_dir.mkdir(parents=True, exist_ok=True)
            ex_dest = ex_dir / src_path.name
            shutil.move(str(src_path), str(ex_dest))
            rec["excludedReason"] = "commercial_textbook"
            rec["localPath"] = str(ex_dest.relative_to(REPO_ROOT))
            excluded.append(rec)
            continue

        units = syllabus_units.get(code, [])
        unit_map = {u["unit"]: u for u in units}
        mtype = rec["materialType"]

        text_sample = pdftotext(src_path, max_pages=3)
        explicit_u = detect_explicit_unit(rec.get("repoPath", ""), src_path.name, text_sample)
        if explicit_u and explicit_u in unit_map:
            matched_unit = explicit_u
            match_method = "explicit"
        else:
            matched_unit, _score = classify_unit_by_keywords(
                rec.get("repoPath", ""), src_path.name, text_sample, units
            )
            match_method = "keywords" if matched_unit else "unmatched"

        # Determine organized subfolder
        if mtype == "pyq":
            folder_name = "PYQ"
        elif mtype == "lab":
            folder_name = "Lab"
        elif matched_unit and matched_unit in unit_map:
            u = unit_map[matched_unit]
            folder_name = f"Unit_{matched_unit:02d}_{u['slug']}"
        else:
            folder_name = "General"

        dest_dir = COURSES_DIR / code / folder_name
        dest_dir.mkdir(parents=True, exist_ok=True)
        dest_path = dest_dir / src_path.name
        if src_path != dest_path:
            if dest_path.exists():
                dest_path = dest_dir / f"{src_path.stem}_dup{src_path.suffix}"
            shutil.move(str(src_path), str(dest_path))

        rec["unit"] = matched_unit
        rec["unitTitle"] = unit_map[matched_unit]["title"] if matched_unit in unit_map else None
        rec["unitMatchMethod"] = match_method
        rec["folder"] = folder_name
        rec["localPath"] = str(dest_path.relative_to(REPO_ROOT))
        kept.append(rec)

    # Remove empty legacy type directories (notes/pyq/lab/cheatsheet)
    for code_dir in COURSES_DIR.iterdir():
        if not code_dir.is_dir():
            continue
        for sub in list(code_dir.iterdir()):
            if sub.is_dir() and not any(sub.iterdir()):
                sub.rmdir()

    kept.sort(key=lambda r: (r["courseCode"], r["folder"], r["localPath"]))
    raw_total = sum(r["rawBytes"] for r in kept)
    final_total = sum(r["sizeBytes"] for r in kept)
    excluded_total = sum(r["sizeBytes"] for r in excluded)

    new_manifest = {
        "totalFiles": len(kept),
        "uniqueCourses": len({r["courseCode"] for r in kept}),
        "rawBytes": raw_total,
        "finalBytes": final_total,
        "excludedCount": len(excluded),
        "excludedBytes": excluded_total,
        "coursesWithParsedSyllabus": sum(1 for v in syllabus_units.values() if v),
        "files": kept,
    }
    manifest_path.write_text(json.dumps(new_manifest, indent=2) + "\n", encoding="utf-8")
    (MAT_ROOT / "excluded_manifest.json").write_text(
        json.dumps({"count": len(excluded), "bytes": excluded_total, "files": excluded}, indent=2) + "\n",
        encoding="utf-8",
    )

    # Write updated INDEX.md
    by_course: dict[str, list[dict]] = {}
    for r in kept:
        by_course.setdefault(r["courseCode"], []).append(r)

    unit_assigned = sum(1 for r in kept if r.get("unit") is not None)
    lines = [
        "# Local CSE Study Materials Archive (Syllabus-Classified)",
        "",
        f"- **Kept unique PDFs:** {len(kept)} across **{len(by_course)}** CSE courses ({final_total / (1024 * 1024):.2f} MB)",
        f"- **Excluded textbooks/clutter:** {len(excluded)} files ({excluded_total / (1024 * 1024):.2f} MB moved to `data/materials/excluded/`)",
        f"- **Unit-matched PDFs:** {unit_assigned}/{len(kept)} ({unit_assigned / len(kept) * 100:.1f}%) mapped to a syllabus Unit 1–6",
        "",
        "## Coverage by Course",
        "",
        "| Code | Title | Kept | Unit-Matched | General | PYQ | Lab | Final MB |",
        "| :--- | :--- | :---: | :---: | :---: | :---: | :---: | ---: |",
    ]
    for code in sorted(by_course):
        items = by_course[code]
        u_cnt = sum(1 for i in items if i.get("unit") is not None and i["materialType"] not in ("pyq", "lab"))
        g_cnt = sum(1 for i in items if i["folder"] == "General")
        p_cnt = sum(1 for i in items if i["folder"] == "PYQ")
        l_cnt = sum(1 for i in items if i["folder"] == "Lab")
        fmb = sum(i["sizeBytes"] for i in items) / (1024 * 1024)
        lines.append(
            f"| `{code}` | {course_titles.get(code, code)} | {len(items)} | {u_cnt} | {g_cnt} | {p_cnt} | {l_cnt} | {fmb:.2f} |"
        )
    (MAT_ROOT / "INDEX.md").write_text("\n".join(lines) + "\n", encoding="utf-8")

    print(
        f"Classified {len(kept)} kept PDFs ({final_total / (1024 * 1024):.2f} MB), "
        f"excluded {len(excluded)} textbooks ({excluded_total / (1024 * 1024):.2f} MB), "
        f"unit-matched {unit_assigned}/{len(kept)} PDFs."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
