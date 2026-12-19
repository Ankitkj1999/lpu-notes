#!/usr/bin/env python3
"""Download and organize publicly available LPU syllabus PDFs locally.

Zero external Python dependencies (uses stdlib + curl + pdfinfo + gs).
Downloads are stored under data/syllabi/ (gitignored) organized by course code
and curricula, alongside manifest.json and INDEX.md.

Usage:
  python3 tools/scrape_syllabi/scrape_syllabi.py
  python3 tools/scrape_syllabi/scrape_syllabi.py --starter-only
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
OUT_ROOT = REPO_ROOT / "data" / "syllabi"
COURSES_DIR = OUT_ROOT / "courses"
CURRICULA_DIR = OUT_ROOT / "curricula"
TMP_DIR = OUT_ROOT / "_tmp"

MAX_UPLOAD_BYTES = 25 * 1024 * 1024  # Matches AppConfig.maxUploadPdfBytes
USER_AGENT = "lpu-notes-syllabus-archiver/1.0"

LPUDE_MANAGEMENT_URL = (
    "https://ebooks.lpude.in/management/bba/term_1/"
    "DCOM102_DMGT101_PRINCIPLES_AND_PRACTICES_OF_MANAGEMENT.pdf"
)


def run_curl(url: str, dest: Path | None = None, timeout: int = 30) -> bytes | None:
    """Fetch URL with curl; returns bytes when dest is None, else writes to dest."""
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


def load_starter_courses() -> dict[str, str]:
    """Load unique course code -> title mapping from lpu_catalog_seed.json."""
    if not SEED_PATH.exists():
        return {}
    data = json.loads(SEED_PATH.read_text(encoding="utf-8"))
    courses: dict[str, str] = {}
    for node in data.get("nodes", []):
        if node.get("kind") == "course" and not node.get("linkTargetId"):
            code = (node.get("code") or "").strip().upper()
            if code:
                courses[code] = node.get("title") or code
    return courses


def normalize_course_code(raw: str) -> str | None:
    """Extract canonical LPU course code like CSE306, INT108, MTH174, PEA305."""
    m = re.search(r"\b([A-Z]{2,5})[-_\s]?(\d{3})\b", raw.upper())
    if not m:
        return None
    prefix, num = m.group(1), m.group(2)
    if prefix == "MATH":
        prefix = "MTH"
    return f"{prefix}{num}"


def github_tree(repo: str) -> list[str]:
    """Fetch recursive file list from GitHub public git/trees API."""
    url = f"https://api.github.com/repos/{repo}/git/trees/HEAD?recursive=1"
    raw = run_curl(url, timeout=30)
    if not raw:
        print(f"[WARN] Failed to fetch GitHub tree for {repo}", file=sys.stderr)
        return []
    payload = json.loads(raw.decode("utf-8"))
    return [
        entry["path"]
        for entry in payload.get("tree", [])
        if entry.get("type") == "blob"
    ]


def raw_github_url(repo: str, path: str) -> str:
    quoted = urllib.parse.quote(path, safe="/")
    return f"https://raw.githubusercontent.com/{repo}/HEAD/{quoted}"


def discover_lpuverto(starter_only: bool, starter_codes: set[str]) -> list[dict]:
    """Discover direct syllabus PDFs from notes.lpuverto.xyz Sem1..Sem8."""
    course_pages: list[tuple[str, str, str]] = []
    for sem in range(1, 9):
        sem_url = f"https://notes.lpuverto.xyz/Sem{sem}"
        html_bytes = run_curl(sem_url, timeout=20)
        if not html_bytes:
            print(f"[WARN] Could not load {sem_url}", file=sys.stderr)
            continue
        html = html_bytes.decode("utf-8", "ignore")
        routes = sorted(
            set(
                re.findall(
                    rf'href=["\'](/Sem{sem}/[A-Za-z0-9_-]+)["\']',
                    html,
                )
            )
        )
        for route in routes:
            code = route.rsplit("/", 1)[-1].upper()
            if starter_only and code not in starter_codes:
                continue
            course_pages.append((f"Sem{sem}", code, f"https://notes.lpuverto.xyz{route}"))

    items: list[dict] = []

    def fetch_course_pdf(entry: tuple[str, str, str]) -> dict | None:
        sem_label, code, page_url = entry
        html_bytes = run_curl(page_url, timeout=20)
        if not html_bytes:
            return None
        html = html_bytes.decode("utf-8", "ignore")
        m = re.search(r'href=["\']([^"\']*Syllabus[^"\']*\.pdf)["\']', html, re.I)
        if not m:
            return None
        href = m.group(1)
        pdf_url = (
            href
            if href.startswith("http")
            else f"https://notes.lpuverto.xyz{href if href.startswith('/') else '/' + href}"
        )
        term_match = re.search(r"/notes-syllabus/Sem\d+/(\d+)/", pdf_url)
        tag = f"lpuverto_{term_match.group(1)}" if term_match else "lpuverto"
        return {
            "kind": "course",
            "courseCode": code,
            "semester": sem_label,
            "source": "notes.lpuverto.xyz",
            "sourceTag": tag,
            "url": pdf_url,
            "sourcePage": page_url,
        }

    with ThreadPoolExecutor(max_workers=8) as pool:
        for res in pool.map(fetch_course_pdf, course_pages):
            if res:
                items.append(res)
    return items


def discover_github_sources(starter_only: bool, starter_codes: set[str]) -> list[dict]:
    """Discover syllabus & curriculum PDFs across verified GitHub LPU repos."""
    items: list[dict] = []

    repo_configs = [
        {
            "repo": "LPU-Org/BTECH_CSE",
            "tag": "LPU-Org_BTECH_CSE",
            "match": lambda p: p.lower().endswith(".pdf")
            and ("syllabus" in p.lower() or "curriculum" in p.lower()),
        },
        {
            "repo": "Rakesh9100/B.Tech-Study-Materials-LPU---Batch--2020-2024",
            "tag": "Rakesh9100_2020_2024",
            "match": lambda p: p.lower().endswith(".pdf") and "/syllabus/" in p.lower(),
        },
        {
            "repo": "SauravHathi/lpu-cse",
            "tag": "SauravHathi_lpu_cse",
            "match": lambda p: p.lower().endswith(".pdf")
            and ("syllab" in p.lower() or "sallybous" in p.lower()),
        },
        {
            "repo": "sauravhathi/lpu.CSE310",
            "tag": "SauravHathi_CSE310",
            "match": lambda p: p.lower().endswith(".pdf") and "syllab" in p.lower(),
        },
        {
            "repo": "sauravhathi/CSE408",
            "tag": "SauravHathi_CSE408",
            "match": lambda p: p.lower().endswith(".pdf") and "syllab" in p.lower(),
        },
        {
            "repo": "ShreyGrg03/LPU_STUDY_MATERIAL",
            "tag": "ShreyGrg03_2022",
            "match": lambda p: p.lower().endswith(".pdf")
            and ("syllabus" in p.lower() or "curriculum" in p.lower()),
        },
        {
            "repo": "theillogicalraaj/B.Tech-Study-Materials-LPU--Batch--2024-2027",
            "tag": "theillogicalraaj_2024_2027",
            "match": lambda p: p.lower().endswith(".pdf") and "syllab" in p.lower(),
        },
    ]

    for cfg in repo_configs:
        repo = cfg["repo"]
        paths = github_tree(repo)
        for p in paths:
            if not cfg["match"](p):
                continue
            url = raw_github_url(repo, p)
            pl = p.lower()
            if "curriculum" in pl or "syllabus_combined" in pl or "engsoftskillsyllabus" in pl:
                if starter_only:
                    continue
                slug = re.sub(r"[^A-Za-z0-9._-]+", "_", Path(p).stem).strip("_")
                items.append(
                    {
                        "kind": "curriculum",
                        "name": f"{slug}__{cfg['tag']}.pdf",
                        "source": f"github:{repo}",
                        "sourceTag": cfg["tag"],
                        "repoPath": p,
                        "url": url,
                    }
                )
                continue

            code = normalize_course_code(p)
            if not code:
                continue
            if starter_only and code not in starter_codes:
                continue
            sem_match = re.search(r"sem(?:ester)?[-_\s]?(\d+)|(\d)(?:st|nd|rd|th)[_\s]+(?:year|semester)", p, re.I)
            sem_label = None
            if sem_match:
                num = sem_match.group(1) or sem_match.group(2)
                sem_label = f"Sem{num}" if "sem" in sem_match.group(0).lower() else f"Year{num}"

            items.append(
                {
                    "kind": "course",
                    "courseCode": code,
                    "semester": sem_label,
                    "source": f"github:{repo}",
                    "sourceTag": cfg["tag"],
                    "repoPath": p,
                    "url": url,
                }
            )

    return items


def pdf_info(path: Path) -> tuple[bool, int | None]:
    """Verify PDF magic header and extract page count with pdfinfo."""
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


def extract_lpude_dmgt101_syllabus(starter_codes: set[str]) -> dict | None:
    """Download LPUDE DCOM102/DMGT101 booklet (if needed) and extract syllabus pages 4-5."""
    if not shutil.which("gs"):
        print("[WARN] Ghostscript (gs) not found; skipping LPUDE DMGT101 extraction.", file=sys.stderr)
        return None

    TMP_DIR.mkdir(parents=True, exist_ok=True)
    booklet = TMP_DIR / "dmgt101.pdf"
    if not booklet.exists() or booklet.stat().st_size < 1_000_000:
        print("Downloading LPUDE DCOM102/DMGT101 booklet to extract syllabus pages...")
        if run_curl(LPUDE_MANAGEMENT_URL, dest=booklet, timeout=120) is None:
            print("[WARN] Failed to download LPUDE DMGT101 PDF.", file=sys.stderr)
            return None

    out_dir = COURSES_DIR / "MGN101"
    out_dir.mkdir(parents=True, exist_ok=True)
    out_pdf = out_dir / "MGN101_equiv_DCOM102_DMGT101__lpude.pdf"
    res = subprocess.run(
        [
            "gs",
            "-sDEVICE=pdfwrite",
            "-dNOPAUSE",
            "-dBATCH",
            "-dSAFER",
            "-dFirstPage=4",
            "-dLastPage=5",
            f"-sOutputFile={out_pdf}",
            str(booklet),
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE,
    )
    if res.returncode != 0:
        print(f"[WARN] gs failed on DMGT101: {res.stderr.decode('utf-8', 'ignore')}", file=sys.stderr)
        return None

    ok, pages = pdf_info(out_pdf)
    if not ok:
        out_pdf.unlink(missing_ok=True)
        return None

    digest = sha256_file(out_pdf)
    size = out_pdf.stat().st_size
    return {
        "kind": "course",
        "courseCode": "MGN101",
        "equivalentTo": ["DCOM102", "DMGT101"],
        "isStarterCourse": "MGN101" in starter_codes,
        "semester": "Sem1",
        "source": "ebooks.lpude.in",
        "sourceTag": "lpude_extracted_p4_5",
        "url": LPUDE_MANAGEMENT_URL,
        "mirrors": [],
        "localPath": str(out_pdf.relative_to(REPO_ROOT)),
        "sha256": digest,
        "sizeBytes": size,
        "pageCount": pages,
        "withinUploadLimit": size <= MAX_UPLOAD_BYTES,
        "note": "Extracted syllabus pages 4-5 (DCOM102/DMGT101 distance equivalent of MGN101) from 33 MB LPUDE SLM.",
    }


def download_all(candidates: list[dict], starter_codes: set[str]) -> list[dict]:
    """Download candidates concurrently, verify PDFs, and deduplicate by (target, sha256)."""
    TMP_DIR.mkdir(parents=True, exist_ok=True)
    results: list[dict] = []

    def fetch_to_tmp(idx: int, item: dict) -> tuple[int, dict, Path | None]:
        tmp_file = TMP_DIR / f"item_{idx}.pdf"
        if run_curl(item["url"], dest=tmp_file, timeout=30) is None:
            tmp_file.unlink(missing_ok=True)
            return idx, item, None
        ok, pages = pdf_info(tmp_file)
        if not ok:
            tmp_file.unlink(missing_ok=True)
            return idx, item, None
        item = dict(item)
        item["pageCount"] = pages
        item["sha256"] = sha256_file(tmp_file)
        item["sizeBytes"] = tmp_file.stat().st_size
        return idx, item, tmp_file

    seen_hashes: dict[tuple[str, str], dict] = {}
    used_paths: set[Path] = set()

    with ThreadPoolExecutor(max_workers=10) as pool:
        futures = [pool.submit(fetch_to_tmp, idx, item) for idx, item in enumerate(candidates)]
        for fut in as_completed(futures):
            idx, item, tmp_file = fut.result()
            if tmp_file is None:
                continue

            if item["kind"] == "curriculum":
                bucket = f"curriculum:{item['name']}"
                target_dir = CURRICULA_DIR
                filename = item["name"]
            else:
                code = item["courseCode"]
                bucket = f"course:{code}"
                target_dir = COURSES_DIR / code
                filename = f"{code}__{item['sourceTag']}.pdf"

            dedupe_key = (bucket, item["sha256"])
            if dedupe_key in seen_hashes:
                seen_hashes[dedupe_key]["mirrors"].append(
                    {"source": item["source"], "url": item["url"]}
                )
                tmp_file.unlink(missing_ok=True)
                continue

            target_dir.mkdir(parents=True, exist_ok=True)
            dest_path = target_dir / filename
            suffix = 2
            while dest_path in used_paths or dest_path.exists():
                stem = Path(filename).stem
                dest_path = target_dir / f"{stem}_{suffix}.pdf"
                suffix += 1
            used_paths.add(dest_path)
            shutil.move(str(tmp_file), str(dest_path))

            record = {
                "kind": item["kind"],
                "courseCode": item.get("courseCode"),
                "isStarterCourse": item.get("courseCode") in starter_codes,
                "semester": item.get("semester"),
                "source": item["source"],
                "sourceTag": item["sourceTag"],
                "url": item["url"],
                "sourcePage": item.get("sourcePage"),
                "repoPath": item.get("repoPath"),
                "mirrors": [],
                "localPath": str(dest_path.relative_to(REPO_ROOT)),
                "sha256": item["sha256"],
                "sizeBytes": item["sizeBytes"],
                "pageCount": item["pageCount"],
                "withinUploadLimit": item["sizeBytes"] <= MAX_UPLOAD_BYTES,
            }
            seen_hashes[dedupe_key] = record
            results.append(record)

    return results


def write_index_markdown(records: list[dict], starter_courses: dict[str, str]) -> None:
    courses = [r for r in records if r["kind"] == "course"]
    curricula = [r for r in records if r["kind"] == "curriculum"]
    unique_codes = sorted({r["courseCode"] for r in courses if r.get("courseCode")})
    total_bytes = sum(r["sizeBytes"] for r in records)

    lines = [
        "# Local LPU Syllabi Archive",
        "",
        f"- **Total PDFs saved:** {len(records)} ({total_bytes / (1024 * 1024):.2f} MB)",
        f"- **Unique course codes:** {len(unique_codes)}",
        f"- **Curricula / combined files:** {len(curricula)}",
        "",
        "## Starter Catalog Courses",
        "",
        "| Code | Subject | Files Saved | Local Paths |",
        "| :--- | :--- | :---: | :--- |",
    ]

    for code, title in starter_courses.items():
        hits = [r for r in courses if r.get("courseCode") == code]
        paths = "<br>".join(f"`{r['localPath']}` ({r['pageCount']}p, {r['sizeBytes'] // 1024} KB)" for r in sorted(hits, key=lambda x: x["localPath"]))
        lines.append(f"| `{code}` | {title} | {len(hits)} | {paths or '—'} |")

    lines.extend(
        [
            "",
            "## All Archived Course Syllabi",
            "",
            "| Course Code | Source | Pages | Size | Local Path |",
            "| :--- | :--- | :---: | ---: | :--- |",
        ]
    )
    for r in sorted(courses, key=lambda x: (x["courseCode"] or "", x["localPath"])):
        size_kb = max(1, r["sizeBytes"] // 1024)
        lines.append(
            f"| `{r['courseCode']}` | {r['source']} | {r['pageCount'] or '?'} | {size_kb} KB | `{r['localPath']}` |"
        )

    if curricula:
        lines.extend(
            [
                "",
                "## Curriculum & Combined Files",
                "",
                "| Source | Pages | Size | Local Path |",
                "| :--- | :---: | ---: | :--- |",
            ]
        )
        for r in sorted(curricula, key=lambda x: x["localPath"]):
            size_kb = max(1, r["sizeBytes"] // 1024)
            lines.append(
                f"| {r['source']} | {r['pageCount'] or '?'} | {size_kb} KB | `{r['localPath']}` |"
            )

    (OUT_ROOT / "INDEX.md").write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description="Download and organize LPU syllabus PDFs locally.")
    parser.add_argument(
        "--starter-only",
        action="store_true",
        help="Download only syllabi matching courses in tools/seed_catalog/lpu_catalog_seed.json.",
    )
    args = parser.parse_args()

    starter_courses = load_starter_courses()
    starter_codes = set(starter_courses.keys())
    print(f"Starter catalog courses: {', '.join(sorted(starter_codes))}")

    # Clean previous organized outputs (except _tmp cache if present) so runs are idempotent
    for d in (COURSES_DIR, CURRICULA_DIR):
        if d.exists():
            shutil.rmtree(d)

    print("Discovering syllabus PDFs from notes.lpuverto.xyz...")
    lpuverto_items = discover_lpuverto(args.starter_only, starter_codes)
    print(f"  Found {len(lpuverto_items)} PDF links on notes.lpuverto.xyz")

    print("Discovering syllabus & curriculum PDFs from GitHub repositories...")
    gh_items = discover_github_sources(args.starter_only, starter_codes)
    print(f"  Found {len(gh_items)} PDF links across GitHub repositories")

    all_candidates = lpuverto_items + gh_items
    print(f"Downloading & verifying {len(all_candidates)} PDFs...")
    records = download_all(all_candidates, starter_codes)

    dmgt_record = extract_lpude_dmgt101_syllabus(starter_codes)
    if dmgt_record:
        records.append(dmgt_record)

    shutil.rmtree(TMP_DIR, ignore_errors=True)

    records.sort(key=lambda r: (r["kind"], r.get("courseCode") or "", r["localPath"]))
    manifest = {
        "totalFiles": len(records),
        "uniqueCourses": len({r["courseCode"] for r in records if r.get("courseCode")}),
        "starterCourses": starter_courses,
        "files": records,
    }
    (OUT_ROOT / "manifest.json").write_text(
        json.dumps(manifest, indent=2) + "\n", encoding="utf-8"
    )
    write_index_markdown(records, starter_courses)

    print(
        f"Done! Saved {manifest['totalFiles']} verified PDFs across "
        f"{manifest['uniqueCourses']} unique courses in {OUT_ROOT.relative_to(REPO_ROOT)}/"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
