#!/usr/bin/env python3
"""Fetch a pinned arXiv paper's metadata and LaTeX source into .arxiv/ (gitignored).

Requires an explicit version suffix (e.g. 2601.12345v1) so formalization.yaml
and .zenodo.json always pin the exact arXiv version audited.
"""
import gzip
import io
import json
import pathlib
import re
import shutil
import sys
import tarfile
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET
import zlib

ARXIV_ID_RE = re.compile(r"^\d{4}\.\d{4,5}v\d+$")
NS = {"atom": "http://www.w3.org/2005/Atom"}

COMMENT_RE = re.compile(r"(?<!\\)((?:\\\\)*)%.*")
TEX_WRAP_RE = re.compile(r"\\(?:texttt|text|mathrm|textrm|emph|url)\{([^{}]+)\}")
BRACE_EMAIL_RE = re.compile(
    r"\\?\{([A-Za-z0-9._%+-]+(?:\s*,\s*[A-Za-z0-9._%+-]+)+)\\?\}@([A-Za-z0-9.-]+\.[A-Za-z]{2,})"
)
EMAIL_RE = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")


def fetch_url(url: str, timeout: int) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "palomar-agent-template/1.0"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.read()
    except urllib.error.HTTPError as exc:
        raise RuntimeError(f"HTTP {exc.code} fetching {url}: {exc.reason}") from exc
    except urllib.error.URLError as exc:
        raise RuntimeError(f"network error fetching {url}: {exc.reason}") from exc
    except (TimeoutError, OSError) as exc:
        raise RuntimeError(f"request failed for {url}: {exc}") from exc


def extract_tar(data: bytes, src_dir: pathlib.Path) -> list[pathlib.Path]:
    renamed_lean: list[pathlib.Path] = []
    src_root = src_dir.resolve()
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:*") as tf:
        for member in tf.getmembers():
            if member.issym() or member.islnk():
                continue
            target = (src_root / member.name).resolve()
            if not target.is_relative_to(src_root) or target == src_root:
                continue
            if member.isfile():
                if target.suffix.lower() == ".lean":
                    target = target.with_name(target.name + ".txt")
                    renamed_lean.append(target)
                target.parent.mkdir(parents=True, exist_ok=True)
                extracted = tf.extractfile(member)
                if extracted is not None:
                    target.write_bytes(extracted.read())
    return renamed_lean


def extract_source(raw: bytes, src_dir: pathlib.Path, arxiv_id: str) -> list[pathlib.Path]:
    if raw.startswith(b"%PDF"):
        raise ValueError("no TeX source for this version (arXiv returned a PDF)")

    payload = raw
    if raw.startswith(b"\x1f\x8b"):
        try:
            payload = gzip.decompress(raw)
        except (OSError, EOFError, zlib.error) as exc:
            raise ValueError(f"corrupt gzip payload from arXiv: {exc}") from exc
        if payload.startswith(b"%PDF"):
            raise ValueError("no TeX source for this version (arXiv returned a gzipped PDF)")

    if src_dir.exists():
        shutil.rmtree(src_dir)
    src_dir.mkdir(parents=True, exist_ok=True)

    try:
        return extract_tar(payload, src_dir)
    except tarfile.TarError:
        (src_dir / f"{arxiv_id}.tex").write_bytes(payload)
        return []


def extract_unverified_emails(tex_files: list[pathlib.Path], root: pathlib.Path) -> list[dict[str, object]]:
    matches: list[dict[str, object]] = []
    seen: set[str] = set()

    for tf_path in tex_files:
        try:
            lines = tf_path.read_text(encoding="utf-8", errors="ignore").splitlines()
        except OSError:
            continue

        rel_file = str(tf_path.relative_to(root))
        in_atletter = False
        in_bib = False

        for lineno, raw_line in enumerate(lines, 1):
            line = COMMENT_RE.sub(r"\1", raw_line)

            if r"\begin{thebibliography}" in line:
                in_bib = True
                if r"\end{thebibliography}" in line:
                    in_bib = False
                continue
            if in_bib:
                if r"\end{thebibliography}" in line:
                    in_bib = False
                continue

            if r"\makeatletter" in line:
                if r"\makeatother" in line:
                    before, rest = line.split(r"\makeatletter", 1)
                    after = rest.split(r"\makeatother", 1)[1]
                    line = before + " " + after
                else:
                    line = line.split(r"\makeatletter", 1)[0]
                    in_atletter = True
            elif in_atletter:
                if r"\makeatother" in line:
                    line = line.split(r"\makeatother", 1)[1]
                    in_atletter = False
                else:
                    continue

            cleaned = line.replace(r"\_", "_")
            cleaned = TEX_WRAP_RE.sub(r"\1", cleaned)

            found_on_line: list[str] = []

            def _collect_brace(m: re.Match[str]) -> str:
                locals_raw, domain = m.group(1), m.group(2)
                for part in locals_raw.split(","):
                    part = part.strip()
                    if part:
                        found_on_line.append(f"{part}@{domain}")
                return " "

            remainder = BRACE_EMAIL_RE.sub(_collect_brace, cleaned)
            found_on_line.extend(EMAIL_RE.findall(remainder))

            for addr in found_on_line:
                low = addr.lower()
                if (
                    low.startswith("git@")
                    or low.endswith(("@example.com", "@example.edu", "@arxiv.org", ".sty", ".cls"))
                    or low in seen
                ):
                    continue
                seen.add(low)
                matches.append({"email": addr, "file": rel_file, "line": lineno})

    return matches


def main() -> int:
    if len(sys.argv) != 2 or not ARXIV_ID_RE.match(sys.argv[1]):
        print("Usage: scripts/fetch-arxiv.py <arXiv-ID-with-version>  (e.g. 2601.12345v1)", file=sys.stderr)
        return 2

    arxiv_id = sys.argv[1]
    root = pathlib.Path(__file__).resolve().parents[1]

    api_url = f"https://export.arxiv.org/api/query?id_list={arxiv_id}"
    try:
        xml_bytes = fetch_url(api_url, timeout=30)
    except RuntimeError as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1

    try:
        tree = ET.fromstring(xml_bytes)
    except ET.ParseError as exc:
        print(f"FAIL: invalid XML from arXiv API for {arxiv_id}: {exc}", file=sys.stderr)
        return 1

    entry = tree.find("atom:entry", NS)
    if entry is None:
        print(f"FAIL: no arXiv entry found for {arxiv_id}", file=sys.stderr)
        return 1

    src_url = f"https://arxiv.org/e-print/{arxiv_id}"
    try:
        raw = fetch_url(src_url, timeout=60)
    except RuntimeError as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1

    out_dir = root / ".arxiv" / arxiv_id
    src_dir = out_dir / "source"
    try:
        renamed_lean = extract_source(raw, src_dir, arxiv_id)
    except ValueError as exc:
        print(f"FAIL: {arxiv_id}: {exc}", file=sys.stderr)
        return 1

    tex_files = sorted(src_dir.rglob("*.tex"))
    unverified_emails = extract_unverified_emails(tex_files, root)

    meta = {
        "arxiv_id": arxiv_id,
        "url": f"https://arxiv.org/abs/{arxiv_id}",
        "title": " ".join((entry.findtext("atom:title", "", NS) or "").split()),
        "authors": [a.findtext("atom:name", "", NS) for a in entry.findall("atom:author", NS)],
        "published": entry.findtext("atom:published", "", NS),
        "updated": entry.findtext("atom:updated", "", NS),
        "categories": [c.attrib.get("term", "") for c in entry.findall("atom:category", NS)],
        "summary": " ".join((entry.findtext("atom:summary", "", NS) or "").split()),
        "unverified_email_matches": unverified_emails,
    }
    (out_dir / "metadata.json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")

    print(f"Fetched {arxiv_id} -> {out_dir}")
    print(f"Title:   {meta['title']}")
    print(f"Authors: {', '.join(meta['authors'])}")
    print(f"Cats:    {', '.join(meta['categories'])}")
    if renamed_lean:
        print(f"Renamed {len(renamed_lean)} bundled .lean file(s) to .lean.txt so check-lean-sources.py passes.")
    if unverified_emails:
        print("Unverified email matches in TeX source (confirm via arXiv 'view email' link before drafting):")
        for m in unverified_emails:
            print(f"  {m['email']}  ({m['file']}:{m['line']})")
    print("TeX files (pass these explicit paths to statement-auditor; Grep/Glob skip hidden .arxiv/):")
    for tf_path in tex_files:
        print(f"  {tf_path.relative_to(root)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
