#!/usr/bin/env python3
"""Validate .zenodo.json and cross-check consistency with CITATION.cff.

Checks:
- Valid JSON / required keys in .zenodo.json
- license == "apache-2.0" (matching working Zenodo deposits)
- bare 16-digit ORCID format + ISO 7064 Mod 11-2 check digit
- related_identifiers arXiv entries (matched by `arXiv:` prefix or `scheme == "arxiv"`)
  use relation "cites" and pinned version (vN)
- version, title, license (and date if present in both) consistency with CITATION.cff
- TEMPLATE sentinel presence (--expect-template) vs absence (derived repos)
"""
import argparse
import json
import pathlib
import re
import sys

ORCID_RE = re.compile(r"^(\d{4})-(\d{4})-(\d{4})-(\d{3}[\dX])$")
ARXIV_VER_RE = re.compile(r"^(?:arXiv:)?\d{4}\.\d{4,5}v\d+$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def valid_orcid(orcid: str) -> bool:
    if not ORCID_RE.match(orcid):
        return False
    digits = orcid.replace("-", "")
    total = 0
    for ch in digits[:-1]:
        total = (total + int(ch)) * 2
    remainder = total % 11
    result = (12 - remainder) % 11
    expected = "X" if result == 10 else str(result)
    return digits[-1] == expected


def find_templates(obj, path="$"):
    hits = []
    if isinstance(obj, dict):
        for k, v in obj.items():
            hits.extend(find_templates(v, f"{path}.{k}"))
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            hits.extend(find_templates(v, f"{path}[{i}]"))
    elif isinstance(obj, str) and obj.lstrip().startswith("TEMPLATE"):
        hits.append(path)
    return hits


def parse_simple_cff(path: pathlib.Path) -> dict:
    """Minimal key extractor for top-level scalar fields in CITATION.cff."""
    out = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line or line.startswith((" ", "\t", "#")):
            continue
        if ":" in line:
            k, v = line.split(":", 1)
            out[k.strip()] = v.strip().strip('"').strip("'")
    return out


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--expect-template", action="store_true")
    parser.add_argument("--tag", default="", help="Optional release tag (e.g. v1.0.0) to check against version")
    args = parser.parse_args()

    root = pathlib.Path(__file__).resolve().parents[1]
    zpath = root / ".zenodo.json"
    cpath = root / "CITATION.cff"

    if not zpath.is_file():
        print("FAIL: .zenodo.json missing", file=sys.stderr)
        return 1

    try:
        zdata = json.loads(zpath.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        print(f"FAIL: invalid JSON in .zenodo.json: {exc}", file=sys.stderr)
        return 1

    errors = []
    if zdata.get("license") != "apache-2.0":
        errors.append(f".zenodo.json license must be 'apache-2.0', got {zdata.get('license')!r}")
    if zdata.get("upload_type") != "software":
        errors.append(f".zenodo.json upload_type must be 'software', got {zdata.get('upload_type')!r}")

    templates = find_templates(zdata)
    if args.expect_template:
        if not templates:
            errors.append("Expected TEMPLATE placeholders in template repo .zenodo.json")
    else:
        if templates:
            errors.append(f".zenodo.json still contains TEMPLATE placeholders: {', '.join(templates)}")
        pub_date = zdata.get("publication_date", "")
        if pub_date and not DATE_RE.match(pub_date):
            errors.append(f".zenodo.json publication_date must be YYYY-MM-DD, got {pub_date!r}")
        for idx, creator in enumerate(zdata.get("creators", [])):
            orcid = creator.get("orcid")
            if orcid is not None:
                if orcid.startswith("http"):
                    errors.append(f"creators[{idx}].orcid must be bare 16-digit ID (not URL): {orcid!r}")
                elif not valid_orcid(orcid):
                    errors.append(f"creators[{idx}].orcid fails format or ISO 7064 Mod 11-2 check digit: {orcid!r}")
        for idx, rel in enumerate(zdata.get("related_identifiers", [])):
            ident = str(rel.get("identifier", ""))
            is_arxiv = rel.get("scheme") == "arxiv" or ident.lower().startswith("arxiv:")
            if is_arxiv:
                if rel.get("relation") != "cites":
                    errors.append(f"related_identifiers[{idx}]: arXiv relation should be 'cites', got {rel.get('relation')!r}")
                if not ARXIV_VER_RE.match(ident):
                    errors.append(f"related_identifiers[{idx}]: pin arXiv version (e.g. arXiv:YYYY.NNNNNv1), got {ident!r}")

    if cpath.is_file():
        cff = parse_simple_cff(cpath)
        if cff.get("version") != zdata.get("version"):
            errors.append(f"Version mismatch: .zenodo.json={zdata.get('version')!r} vs CITATION.cff={cff.get('version')!r}")
        if cff.get("title") != zdata.get("title"):
            errors.append("Title mismatch between .zenodo.json and CITATION.cff")
        if zdata.get("publication_date") and cff.get("date-released") and cff.get("date-released") != zdata.get("publication_date"):
            errors.append(
                f"Date mismatch: .zenodo.json={zdata.get('publication_date')!r} vs CITATION.cff={cff.get('date-released')!r}"
            )
        if cff.get("license", "").lower() != str(zdata.get("license", "")).lower():
            errors.append(f"License mismatch: .zenodo.json={zdata.get('license')!r} vs CITATION.cff={cff.get('license')!r}")
        if not args.expect_template:
            cff_text = cpath.read_text(encoding="utf-8")
            if "TEMPLATE" in cff_text:
                errors.append("CITATION.cff still contains TEMPLATE values")
    else:
        errors.append("CITATION.cff missing")

    if args.tag:
        tag_ver = args.tag.lstrip("v")
        if tag_ver != zdata.get("version"):
            errors.append(f"Release tag {args.tag!r} does not match .zenodo.json version {zdata.get('version')!r}")

    if errors:
        for e in errors:
            print(f"FAIL: {e}", file=sys.stderr)
        return 1

    mode_str = "template sentinels" if args.expect_template else "production metadata"
    print(f"PASS: .zenodo.json and CITATION.cff validated ({mode_str}).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
