#!/usr/bin/env python3
"""Track local author outreach state in .palomar/outreach.json (gitignored).

Stores only factual contact dates, recipients, and outcome status — never reply
text. Never opens network connections, never sends email, and never edits
formalization.yaml (only prints the implied author_endorsement value).
"""
from __future__ import annotations

import argparse
import datetime
import json
import os
import pathlib
import re
import subprocess
import sys

PRIMARY_RELATIONSHIPS = {"formalizes", "adapts", "independently-proves"}
OUTCOMES = (
    "none-yet",
    "acknowledged",
    "correction-requested",
    "endorsed",
    "declined",
    "bounced",
)
EMAIL_BASIC_RE = re.compile(r"^[^\s<>\"'`;,]+@[^\s<>\"'`;,]+\.[^\s<>\"'`;,]+$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
RELEASE_RE = re.compile(r"^v\d+\.\d+\.\d+$")
PALOMAR_ID_RE = re.compile(r"^PALOMAR-\d{4}-\d{2}-\d{2}-\d{6}$")


def load_yaml(path: pathlib.Path) -> dict:
    out = subprocess.check_output(
        [
            "ruby",
            "-rdate",
            "-ryaml",
            "-rjson",
            "-e",
            "puts JSON.generate(YAML.safe_load(File.read(ARGV[0]), permitted_classes: [Date], aliases: false))",
            str(path),
        ],
        text=True,
    )
    return json.loads(out)


def format_source_id(raw_id: str) -> str:
    raw_id = raw_id.strip()
    if not raw_id:
        return ""
    for prefix in ("https://doi.org/", "http://doi.org/"):
        if raw_id.startswith(prefix):
            return f"doi:{raw_id[len(prefix):]}"
    if raw_id.lower().startswith("doi:"):
        return f"doi:{raw_id[4:]}"
    for prefix in ("https://arxiv.org/abs/", "http://arxiv.org/abs/"):
        if raw_id.startswith(prefix):
            return f"arXiv:{raw_id[len(prefix):]}"
    return raw_id


def get_primary_source(root: pathlib.Path) -> tuple[str, str]:
    fy_path = root / "formalization.yaml"
    if not fy_path.is_file():
        raise ValueError("formalization.yaml not found")
    fy = load_yaml(fy_path)
    sources = fy.get("sources") or []
    matches = [
        s for s in sources if isinstance(s, dict) and str(s.get("relationship", "")).strip() in PRIMARY_RELATIONSHIPS
    ]
    if len(matches) != 1:
        raise ValueError(
            f"expected exactly 1 source with relationship in {sorted(PRIMARY_RELATIONSHIPS)}, found {len(matches)}"
        )
    primary = matches[0]
    title = str(primary.get("title", "")).strip()
    raw_id = str(primary.get("id", "")).strip()
    if title.startswith("TEMPLATE") or raw_id.startswith("TEMPLATE"):
        raise ValueError("primary source in formalization.yaml still contains TEMPLATE values")
    source_id = format_source_id(raw_id)
    if not source_id or not title:
        raise ValueError("primary source in formalization.yaml must have both id and title")
    return source_id, title


def outreach_path(root: pathlib.Path) -> pathlib.Path:
    return root / ".palomar" / "outreach.json"


def load_records(root: pathlib.Path) -> list[dict]:
    path = outreach_path(root)
    if not path.is_file():
        return []
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise ValueError(f"could not parse {path}: {exc}") from exc
    if isinstance(data, list):
        return [r for r in data if isinstance(r, dict)]
    if isinstance(data, dict):
        return [data]
    raise ValueError(f"unexpected JSON structure in {path} (expected list of records)")


def save_records(root: pathlib.Path, records: list[dict]) -> pathlib.Path:
    pdir = root / ".palomar"
    pdir.mkdir(parents=True, exist_ok=True)
    os.chmod(pdir, 0o700)
    path = outreach_path(root)
    payload = (json.dumps(records, indent=2) + "\n").encode("utf-8")
    fd = os.open(str(path), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    try:
        os.write(fd, payload)
    finally:
        os.close(fd)
    os.chmod(path, 0o600)
    return path


def parse_date(raw: str) -> str:
    raw = raw.strip()
    if not DATE_RE.match(raw):
        raise ValueError(f"invalid date {raw!r} (expected YYYY-MM-DD)")
    datetime.date.fromisoformat(raw)
    return raw


def implied_endorsement(record: dict, today: datetime.date | None = None) -> tuple[str, str]:
    outcome = str(record.get("outcome", "none-yet"))
    if outcome == "none-yet":
        ref_today = today or datetime.date.today()
        sent_on_str = str(record["sent_on"])
        sent_on = datetime.date.fromisoformat(sent_on_str)
        days = (ref_today - sent_on).days
        if days < 30:
            return "other", f"Authors were notified on {sent_on_str}; no reply was requested."
        return "no-response", ""
    if outcome == "acknowledged":
        return "other", "Authors replied; no endorsement was sought or given."
    if outcome == "correction-requested":
        return "other", "Authors asked for a change; made in vX.Y.Z."
    if outcome == "endorsed":
        return "endorsed", ""
    if outcome == "declined":
        return "declined", ""
    if outcome == "bounced":
        return "not-contacted", "Delivery failed."
    return "not-contacted", ""


def cmd_sent(root: pathlib.Path, args: argparse.Namespace) -> int:
    try:
        source_id, source_title = get_primary_source(root)
        records = load_records(root)
    except ValueError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1

    recipients = [a.strip() for a in args.to.split(",") if a.strip()]
    if not recipients or any(not EMAIL_BASIC_RE.match(a) for a in recipients):
        print(f"error: invalid --to address(es): {args.to!r}", file=sys.stderr)
        return 2

    try:
        sent_on = parse_date(args.date) if args.date else datetime.date.today().isoformat()
    except ValueError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2

    release = args.release.strip()
    if release and not RELEASE_RE.match(release):
        print(f"error: invalid --release {release!r} (expected vX.Y.Z)", file=sys.stderr)
        return 2

    palomar_id = args.palomar_id.strip()
    if palomar_id and not PALOMAR_ID_RE.match(palomar_id):
        print(f"error: invalid --palomar-id {palomar_id!r} (expected PALOMAR-YYYY-MM-DD-NNNNNN)", file=sys.stderr)
        return 2

    if any(r.get("source_id") == source_id for r in records):
        print(
            f"error: outreach record already exists for {source_id} (policy: one email per paper, no follow-up nudges).",
            file=sys.stderr,
        )
        return 1

    record = {
        "source_id": source_id,
        "source_title": source_title,
        "sent_on": sent_on,
        "recipients": recipients,
        "release": release,
        "palomar_id": palomar_id,
        "outcome": "none-yet",
        "outcome_on": None,
        "changes_made": "",
    }
    records.append(record)
    path = save_records(root, records)
    print(f"Recorded outreach for {source_id} (sent_on={sent_on}) in {path.relative_to(root)}")
    return 0


def cmd_outcome(root: pathlib.Path, args: argparse.Namespace) -> int:
    if args.status == "endorsed" and not args.confirmed_in_writing:
        print(
            "error: an endorsement is recorded only when the author stated it explicitly in writing "
            "(re-run with --confirmed-in-writing).",
            file=sys.stderr,
        )
        return 2

    try:
        source_id, _ = get_primary_source(root)
        records = load_records(root)
    except ValueError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1

    try:
        outcome_on = (
            None
            if args.status == "none-yet"
            else (parse_date(args.date) if args.date else datetime.date.today().isoformat())
        )
    except ValueError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2

    target = next((r for r in records if r.get("source_id") == source_id), None)
    if target is None:
        print(f"error: no outreach record found for {source_id}; run 'author-contact.py sent' first.", file=sys.stderr)
        return 1

    target["outcome"] = args.status
    target["outcome_on"] = outcome_on
    if args.changes is not None:
        target["changes_made"] = args.changes.strip()

    save_records(root, records)
    val, note = implied_endorsement(target)
    print(f"Updated outreach outcome for {source_id}: {args.status}")
    print(f"Implied formalization.yaml author_endorsement: {val}")
    if note:
        print(f"Suggested note: {note}")
    return 0


def cmd_status(root: pathlib.Path, args: argparse.Namespace) -> int:
    if args.check_yaml:
        if not outreach_path(root).is_file():
            return 0
        try:
            records = load_records(root)
        except ValueError as exc:
            print(f"WARNING: {exc}", file=sys.stderr)
            return 0
        if not records:
            return 0
        fy_path = pathlib.Path(args.check_yaml)
        try:
            fy = load_yaml(fy_path)
        except (OSError, subprocess.CalledProcessError, json.JSONDecodeError) as exc:
            print(f"WARNING: could not parse {fy_path}: {exc}", file=sys.stderr)
            return 0
        for src in fy.get("sources") or []:
            if not isinstance(src, dict) or str(src.get("relationship", "")).strip() not in PRIMARY_RELATIONSHIPS:
                continue
            if str(src.get("author_endorsement", "")).strip() != "not-contacted":
                continue
            sid = format_source_id(str(src.get("id", "")))
            for rec in records:
                if rec.get("source_id") == sid:
                    val, note = implied_endorsement(rec)
                    suffix = f" ({note})" if note else ""
                    print(
                        f"WARNING: local .palomar/outreach.json records an email sent on {rec.get('sent_on')} "
                        f"for {sid} (outcome={rec.get('outcome')}), while formalization.yaml in this commit "
                        f"still says author_endorsement: not-contacted. Implied value: {val}{suffix}",
                        file=sys.stderr,
                    )
        return 0

    try:
        records = load_records(root)
    except ValueError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1

    if not records:
        print("No author contact record found in .palomar/outreach.json.")
        return 0

    for rec in records:
        val, note = implied_endorsement(rec)
        print(f"Source:        {rec.get('source_id', '')} — {rec.get('source_title', '')}")
        print(f"Sent on:       {rec.get('sent_on', '')}")
        if rec.get("release"):
            print(f"Release:       {rec['release']}")
        if rec.get("palomar_id"):
            print(f"Palomar ID:    {rec['palomar_id']}")
        print(f"Outcome:       {rec.get('outcome', 'none-yet')}")
        if rec.get("outcome_on"):
            print(f"Outcome on:    {rec['outcome_on']}")
        if rec.get("changes_made"):
            print(f"Changes made:  {rec['changes_made']}")
        print(f"Implied author_endorsement: {val}")
        if note:
            print(f"Suggested note:             {note}")
        print()
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Manage local author contact records (.palomar/outreach.json).")
    sub = parser.add_subparsers(dest="command", required=True)

    p_sent = sub.add_parser("sent", help="Record that an author notification email was sent.")
    p_sent.add_argument("--to", required=True, help="Comma-separated recipient address(es)")
    p_sent.add_argument("--date", default="", help="Date sent (YYYY-MM-DD; defaults to today)")
    p_sent.add_argument("--release", default="", help="Release tag (e.g. v1.0.0)")
    p_sent.add_argument("--palomar-id", default="", help="Palomar ID (e.g. PALOMAR-YYYY-MM-DD-NNNNNN)")

    p_out = sub.add_parser("outcome", help="Update the outcome of a recorded outreach email.")
    p_out.add_argument("--status", required=True, choices=OUTCOMES, help="Outcome value")
    p_out.add_argument("--date", default="", help="Outcome date (YYYY-MM-DD; defaults to today)")
    p_out.add_argument("--changes", default=None, help="One-line summary of changes made in response")
    p_out.add_argument(
        "--confirmed-in-writing",
        action="store_true",
        help="Required when --status is endorsed",
    )

    p_status = sub.add_parser("status", help="Print recorded outreach status (without email addresses) and implied value.")
    p_status.add_argument(
        "--check-yaml",
        default="",
        help="Warn to stderr if formalization.yaml at this path still says author_endorsement: not-contacted (exit 0)",
    )

    args = parser.parse_args()
    root = pathlib.Path(__file__).resolve().parents[1]

    if args.command == "sent":
        return cmd_sent(root, args)
    if args.command == "outcome":
        return cmd_outcome(root, args)
    return cmd_status(root, args)


if __name__ == "__main__":
    raise SystemExit(main())
