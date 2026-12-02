#!/usr/bin/env python3
"""Read-only prior-work check against Palomar's public search index.

Queries https://data.palomar-registry.org/api/v1/results?q=... for the arXiv
identifier (with and without version suffix) and optional title words, then
prints (without running) the complementary GitHub and formal-conjectures
searches for a person to run.

Exit codes:
  0  no matches found
  4  at least one match found
  1  network or API error
"""
from __future__ import annotations

import argparse
import json
import re
import shlex
import sys
import urllib.error
import urllib.parse
import urllib.request

SEARCH_BASE = "https://data.palomar-registry.org/api/v1/results"
USER_AGENT = "palomar-agent-template/1.0"
VERSION_SUFFIX_RE = re.compile(r"v\d+$")


def query_palomar(term: str) -> list[dict]:
    url = f"{SEARCH_BASE}?q={urllib.parse.quote(term)}"
    req = urllib.request.Request(
        url,
        headers={
            "Accept": "application/json",
            "User-Agent": USER_AGENT,
        },
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        payload = json.loads(resp.read().decode("utf-8"))
    entries = payload.get("entries")
    return entries if isinstance(entries, list) else []


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Check Palomar's public registry for existing formalizations of an arXiv paper."
    )
    parser.add_argument("arxiv_id", help="arXiv identifier (e.g. 2601.12345v1 or 2601.12345)")
    parser.add_argument("words", nargs="*", help="Optional title keywords to search as well")
    args = parser.parse_args()

    raw_id = args.arxiv_id.strip().removeprefix("arXiv:").removeprefix("arxiv:")
    bare_id = VERSION_SUFFIX_RE.sub("", raw_id)
    title_query = " ".join(w.strip() for w in args.words if w.strip())

    queries: list[str] = []
    for q in (raw_id, bare_id, title_query):
        if q and q not in queries:
            queries.append(q)

    matches: dict[str, dict] = {}
    for q in queries:
        try:
            entries = query_palomar(q)
        except (urllib.error.HTTPError, urllib.error.URLError, TimeoutError, OSError, json.JSONDecodeError) as exc:
            print(f"error: failed querying Palomar for {q!r}: {exc}", file=sys.stderr)
            return 1
        for entry in entries:
            if not isinstance(entry, dict):
                continue
            eid = str(entry.get("id", "")).strip()
            if eid and eid not in matches:
                matches[eid] = entry

    if matches:
        print(f"Found {len(matches)} potential match(es) in Palomar Registry:")
        for eid, entry in matches.items():
            title = str(entry.get("title", "")).strip()
            status = str(entry.get("status", "")).strip()
            print(f"  - {eid} [{status}]: {title}")
    else:
        print(f"No Palomar Registry matches found for queries: {', '.join(queries)}")

    print()
    print("Also run these searches manually before starting:")
    print(f"  gh search repos {shlex.quote(bare_id)}")
    if title_query:
        print(f"  gh search repos {shlex.quote(title_query + ' lean')}")
    print(f"  gh search code --repo google-deepmind/formal-conjectures {shlex.quote(bare_id)}")
    if title_query:
        print(f"  gh search code --repo google-deepmind/formal-conjectures {shlex.quote(title_query)}")

    return 4 if matches else 0


if __name__ == "__main__":
    raise SystemExit(main())
