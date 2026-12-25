#!/usr/bin/env python3
"""Aggregate & optionally optimize public CSE PDF study materials locally.

Collects non-syllabus, non-textbook PDFs for `school_cse` courses listed in
tools/seed_catalog/lpu_catalog_seed.json from verified public LPU GitHub repos,
deduplicates by Git blob SHA & file SHA-256, classifies each into StudyMaterialType
(`pyq`, `lab`, `cheatsheet`, `notes`), and optionally optimizes oversized PDFs
with Ghostscript (`-dPDFSETTINGS=/ebook`).

Usage:
  python3 tools/scrape_materials/aggregate_cse_pdfs.py
  python3 tools/scrape_materials/aggregate_cse_pdfs.py --optimize --optimize-min-kb 500
"""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import urllib.parse

REPO_ROOT = Path(__file__).resolve().parents[2]
SEED_PATH = REPO_ROOT / "tools" / "seed_catalog" / "lpu_catalog_seed.json"
OUT_ROOT = REPO_ROOT / "data" / "materials"
COURSES_DIR = OUT_ROOT / "courses"
TMP_DIR = OUT_ROOT / "_tmp"

MAX_UPLOAD_BYTES = 25 * 1024 * 1024
USER_AGENT = "lpu-notes-material-aggregator/1.0"

REPOS = [
    ("LPU-Org/BTECH_CSE", "LPU-Org"),
    ("Rakesh9100/B.Tech-Study-Materials-LPU---Batch--2020-2024", "Rakesh9100"),
    ("SauravHathi/lpu-cse", "SauravHathi"),
    ("ShreyGrg03/LPU_STUDY_MATERIAL", "ShreyGrg03"),
]

BOOK_EXCLUSION_KEYWORDS = (
    "z-lib",
    "tanenbaum",
    "forouzan",
    "grewal",
    "thareja",
    "thareje",
    "balagurusamy",
    "lafore",
    "liang",
    "lambert",
    "stallings",
    "kurose",
    "cormen",
    "ullman",
    "silberschatz",
    "galvin",
    "pressman",
    "sommerville",
    "textbook",
    "text_book",
    "text book",
    "ref_book",
    "ref book",
    "referencebook",
    "reference book",
    "handbook",
    "edition",
    "/books/",
    "(books)",
    "(book)",
    "for dummies",
    "bible",
    "bpb publications",
    "packt",
    "pearson",
    "mcgraw",
    "oxford",
    "cengage",
    "wiley",
    "springer",
)


def run_curl(url: str, dest: Path | None = None, timeout: int = 45) -> bytes | None:
    cmd = [
        "curl",
        "-fsSL",
        "--retry",
        "2",
        "--retry-delay",
        "1",
        "-m",
        str(timeout),
        "-A",
        USER_AGENT,
        url,
    ]
    if dest is not None:
        dest.parent.mkdir(parents=True, exist_ok=True)
        cmd.extend(["-o", str(dest)])
        res = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        return b"" if res.returncode == 0 else None
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return res.stdout if res.returncode == 0 else None


def load_cse_courses() -> dict[str, str]:
    data = json.loads(SEED_PATH.read_text(encoding="utf-8"))
    return {
        c["code"]: c.get("title", c["code"])
        for c in data.get("courses", [])
        if c.get("schoolId") == "school_cse" and c.get("code")
    }


def normalize_course_code(raw: str) -> str | None:
    m = re.search(r"\b([A-Z]{2,5})[-_\s]?(\d{3})\b", raw.upper())
    if not m:
        return None
    prefix, num = m.group(1), m.group(2)
    if prefix == "MATH":
        prefix = "MTH"
    return f"{prefix}{num}"


def classify_material(path: str) -> str:
    pl = path.lower()
    if any(
        k in pl
        for k in (
            "pyq",
            "ete",
            "mte",
            "ca-",
            "ca1",
            "ca2",
            "ca3",
            "ca_",
            "mcq",
            "question",
            "answer key",
            "ans.",
            "codetantra ans",
            "sample paper",
            "practice",
            "quiz",
        )
    ):
        return "pyq"
    if any(k in pl for k in ("lab", "practical", "manual", "experiment", "worksheet")):
        return "lab"
    if any(k in pl for k in ("cheatsheet", "cheat sheet", "formula", "summary", "quick")):
        return "cheatsheet"
    return "notes"


def sanitize_filename(name: str) -> str:
    stem = re.sub(r"[^A-Za-z0-9._-]+", "_", Path(name).stem).strip("._-")
    return (stem[:80] or "material") + ".pdf"


def pdf_info(path: Path) -> tuple[bool, int | None]:
    try:
        with path.open("rb") as f:
            if f.read(5) != b"%PDF-":
                return False, None
    except OSError:
        return False, None
    res = subprocess.run(
        ["pdfinfo", str(path)],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
    )
    if res.returncode != 0:
        return False, None
    m = re.search(r"^Pages:\s+(\d+)", res.stdout, re.M)
    return True, (int(m.group(1)) if m else None)


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def discover_cse_pdfs(cse_codes: set[str], max_per_course: int | None = None) -> list[dict]:
    seen_git_blobs: set[tuple[str, str]] = set()
    per_course_counts: dict[str, int] = {}
    candidates: list[dict] = []

    for repo, tag in REPOS:
        raw = run_curl(f"https://api.github.com/repos/{repo}/git/trees/HEAD?recursive=1", timeout=30)
        if not raw:
            print(f"[WARN] Failed to fetch tree for {repo}", file=sys.stderr)
            continue
        tree = json.loads(raw.decode("utf-8")).get("tree", [])
        for entry in tree:
            if entry.get("type") != "blob":
                continue
            path = entry["path"]
            pl = path.lower()
            if not pl.endswith(".pdf"):
                continue
            if "syllab" in pl or "sallybous" in pl or "curriculum" in pl or "instruction plan" in pl or "/ip/" in pl:
                continue
            if any(bw in pl for bw in BOOK_EXCLUSION_KEYWORDS):
                continue
            size = entry.get("size", 0)
            if size < 1024 or size > MAX_UPLOAD_BYTES:
                continue
            code = normalize_course_code(path)
            if code not in cse_codes:
                continue
            blob_sha = entry.get("sha", "")
            if (code, blob_sha) in seen_git_blobs:
                continue
            if max_per_course and per_course_counts.get(code, 0) >= max_per_course:
                continue
            seen_git_blobs.add((code, blob_sha))
            per_course_counts[code] = per_course_counts.get(code, 0) + 1
            quoted = urllib.parse.quote(path, safe="/")
            candidates.append(
                {
                    "courseCode": code,
                    "materialType": classify_material(path),
                    "source": f"github:{repo}",
                    "sourceTag": tag,
                    "repoPath": path,
                    "url": f"https://raw.githubusercontent.com/{repo}/HEAD/{quoted}",
                    "expectedSize": size,
                }
            )
    return candidates


def optimize_pdf_gs(src: Path, dst: Path) -> bool:
    """Compress PDF with Ghostscript /ebook preset; returns True if valid & smaller."""
    res = subprocess.run(
        [
            "gs",
            "-sDEVICE=pdfwrite",
            "-dCompatibilityLevel=1.4",
            "-dPDFSETTINGS=/ebook",
            "-dNOPAUSE",
            "-dBATCH",
            "-dQUIET",
            "-dSAFER",
            f"-sOutputFile={dst}",
            str(src),
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        timeout=90,
    )
    if res.returncode != 0 or not dst.exists():
        return False
    ok, _ = pdf_info(dst)
    if not ok:
        return False
    return dst.stat().st_size < src.stat().st_size


def process_candidates(
    candidates: list[dict],
    optimize: bool,
    optimize_min_bytes: int,
) -> list[dict]:
    TMP_DIR.mkdir(parents=True, exist_ok=True)
    has_gs = shutil.which("gs") is not None

    def worker(idx: int, item: dict) -> tuple[int, dict, Path | None]:
        tmp_raw = TMP_DIR / f"raw_{idx}.pdf"
        if run_curl(item["url"], dest=tmp_raw, timeout=45) is None:
            tmp_raw.unlink(missing_ok=True)
            return idx, item, None
        ok, pages = pdf_info(tmp_raw)
        if not ok:
            tmp_raw.unlink(missing_ok=True)
            return idx, item, None

        raw_bytes = tmp_raw.stat().st_size
        final_file = tmp_raw
        opt_applied = False

        if optimize and has_gs and raw_bytes >= optimize_min_bytes:
            tmp_opt = TMP_DIR / f"opt_{idx}.pdf"
            try:
                if optimize_pdf_gs(tmp_raw, tmp_opt):
                    final_file = tmp_opt
                    opt_applied = True
                    tmp_raw.unlink(missing_ok=True)
                else:
                    tmp_opt.unlink(missing_ok=True)
            except subprocess.TimeoutExpired:
                tmp_opt.unlink(missing_ok=True)

        final_bytes = final_file.stat().st_size
        _, final_pages = pdf_info(final_file) if opt_applied else (True, pages)
        out = dict(item)
        out["rawBytes"] = raw_bytes
        out["sizeBytes"] = final_bytes
        out["optimized"] = opt_applied
        out["pageCount"] = final_pages or pages
        out["sha256"] = sha256_file(final_file)
        return idx, out, final_file

    seen_hashes: dict[tuple[str, str], dict] = {}
    used_paths: set[Path] = set()
    records: list[dict] = []

    with ThreadPoolExecutor(max_workers=8) as pool:
        futures = [pool.submit(worker, i, c) for i, c in enumerate(candidates)]
        done_count = 0
        for fut in as_completed(futures):
            done_count += 1
            if done_count % 100 == 0 or done_count == len(candidates):
                print(f"  Processed {done_count}/{len(candidates)} PDFs...")
            _, item, tmp_file = fut.result()
            if tmp_file is None:
                continue

            code = item["courseCode"]
            key = (code, item["sha256"])
            if key in seen_hashes:
                seen_hashes[key]["mirrors"].append(
                    {"source": item["source"], "url": item["url"]}
                )
                tmp_file.unlink(missing_ok=True)
                continue

            dest_dir = COURSES_DIR / code / item["materialType"]
            dest_dir.mkdir(parents=True, exist_ok=True)
            clean_name = sanitize_filename(item["repoPath"])
            dest_path = dest_dir / f"{item['sourceTag']}__{clean_name}"
            suffix = 2
            while dest_path in used_paths or dest_path.exists():
                dest_path = dest_dir / f"{item['sourceTag']}__{Path(clean_name).stem}_{suffix}.pdf"
                suffix += 1
            used_paths.add(dest_path)
            shutil.move(str(tmp_file), str(dest_path))

            record = {
                "courseCode": code,
                "materialType": item["materialType"],
                "source": item["source"],
                "sourceTag": item["sourceTag"],
                "repoPath": item["repoPath"],
                "url": item["url"],
                "mirrors": [],
                "localPath": str(dest_path.relative_to(REPO_ROOT)),
                "sha256": item["sha256"],
                "rawBytes": item["rawBytes"],
                "sizeBytes": item["sizeBytes"],
                "optimized": item["optimized"],
                "pageCount": item["pageCount"],
            }
            seen_hashes[key] = record
            records.append(record)

    return records


def write_index(records: list[dict], cse_courses: dict[str, str]) -> None:
    raw_total = sum(r["rawBytes"] for r in records)
    opt_total = sum(r["sizeBytes"] for r in records)
    saved_total = raw_total - opt_total
    pct = (saved_total / raw_total * 100) if raw_total else 0.0

    by_type: dict[str, list[dict]] = {}
    by_course: dict[str, list[dict]] = {}
    for r in records:
        by_type.setdefault(r["materialType"], []).append(r)
        by_course.setdefault(r["courseCode"], []).append(r)

    lines = [
        "# Local CSE Study Materials Archive (PDFs Only)",
        "",
        f"- **Total unique PDFs:** {len(records)} across **{len(by_course)}** CSE courses",
        f"- **Raw size:** {raw_total / (1024 * 1024):.2f} MB",
        f"- **Final size:** {opt_total / (1024 * 1024):.2f} MB (saved {saved_total / (1024 * 1024):.2f} MB / {pct:.1f}%)",
        "",
        "## Breakdown by Material Type",
        "",
        "| Type | Files | Raw MB | Final MB |",
        "| :--- | :---: | ---: | ---: |",
    ]
    for mtype in ("pyq", "notes", "lab", "cheatsheet"):
        items = by_type.get(mtype, [])
        rmb = sum(i["rawBytes"] for i in items) / (1024 * 1024)
        fmb = sum(i["sizeBytes"] for i in items) / (1024 * 1024)
        lines.append(f"| `{mtype}` | {len(items)} | {rmb:.2f} | {fmb:.2f} |")

    lines.extend(
        [
            "",
            "## Coverage by Course",
            "",
            "| Code | Title | Files | PYQ | Notes | Lab | Cheatsheet | Final MB |",
            "| :--- | :--- | :---: | :---: | :---: | :---: | :---: | ---: |",
        ]
    )
    for code in sorted(by_course):
        items = by_course[code]
        t_counts = {t: sum(1 for i in items if i["materialType"] == t) for t in ("pyq", "notes", "lab", "cheatsheet")}
        fmb = sum(i["sizeBytes"] for i in items) / (1024 * 1024)
        title = cse_courses.get(code, code)
        lines.append(
            f"| `{code}` | {title} | {len(items)} | {t_counts['pyq']} | {t_counts['notes']} | {t_counts['lab']} | {t_counts['cheatsheet']} | {fmb:.2f} |"
        )

    (OUT_ROOT / "INDEX.md").write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description="Aggregate & optimize CSE PDF materials locally.")
    parser.add_argument("--optimize", action="store_true", help="Compress PDFs >= --optimize-min-kb using Ghostscript.")
    parser.add_argument("--optimize-min-kb", type=int, default=500, help="Minimum PDF size (KB) to optimize (default: 500).")
    parser.add_argument("--max-per-course", type=int, default=None, help="Optional cap per course for quick test runs.")
    args = parser.parse_args()

    cse_courses = load_cse_courses()
    cse_codes = set(cse_courses.keys())
    print(f"Loaded {len(cse_codes)} school_cse courses from catalog.")

    if COURSES_DIR.exists():
        shutil.rmtree(COURSES_DIR)
    shutil.rmtree(TMP_DIR, ignore_errors=True)

    print("Discovering clean CSE PDF materials from GitHub...")
    candidates = discover_cse_pdfs(cse_codes, max_per_course=args.max_per_course)
    print(
        f"Found {len(candidates)} candidate PDFs "
        f"({sum(c['expectedSize'] for c in candidates) / (1024 * 1024):.1f} MB raw)"
    )

    records = process_candidates(
        candidates,
        optimize=args.optimize,
        optimize_min_bytes=args.optimize_min_kb * 1024,
    )
    shutil.rmtree(TMP_DIR, ignore_errors=True)

    records.sort(key=lambda r: (r["courseCode"], r["materialType"], r["localPath"]))
    raw_total = sum(r["rawBytes"] for r in records)
    opt_total = sum(r["sizeBytes"] for r in records)
    manifest = {
        "totalFiles": len(records),
        "uniqueCourses": len({r["courseCode"] for r in records}),
        "rawBytes": raw_total,
        "finalBytes": opt_total,
        "files": records,
    }
    (OUT_ROOT / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    write_index(records, cse_courses)

    print(
        f"Done! Saved {manifest['totalFiles']} unique CSE PDFs across {manifest['uniqueCourses']} courses: "
        f"{raw_total / (1024 * 1024):.2f} MB -> {opt_total / (1024 * 1024):.2f} MB in data/materials/"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
