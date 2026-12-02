#!/usr/bin/env python3
"""Generate Lean certificates for arXiv:2611.24958v1, Table 1.

Run from the repository root after fetching the pinned source with
python3 scripts/fetch-arxiv.py 2611.24958v1. Use --check to compare the generated
modules with the tracked copies. The build reads those copies without network
access or the arXiv download.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import io
from itertools import combinations
from pathlib import Path
import sys


ROOT = Path(__file__).resolve().parents[1]
ANCILLARY = ROOT / ".arxiv" / "2611.24958v1" / "source" / "anc"
OUTPUT = ROOT / "ThirteenImprovedBinary" / "Certificates"
MANIFEST_SHA256 = "a86f68d18f1918f5c80dd252500ead199676a9e8be85c340032bb2632e50e7a9"
ROWS_PER_CHECK = 64
FIELDS_PER_BLOCK = 32
FIELD_BITS = 64


def verified_bytes(path: Path, checksum: str) -> bytes:
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != checksum:
        raise ValueError(f"Checksum mismatch for {path.name}")
    return data


def insert_record(table: dict[int, int], key: int, value: int) -> None:
    if table.setdefault(key, value) != value:
        raise ValueError(f"Conflicting values for certificate key {key}")


def seed_certificate(row: dict[str, str]) -> tuple[list, dict[int, int], dict[int, int]]:
    n, d, w, size, q = (int(row[key]) for key in ("n", "d", "w", "M", "order"))
    blocks = list(map(int, row["blocks"].split()))
    b = blocks.count(q)
    expected_blocks = [q] * b + [1] * (n - q * b)
    if not (1 < q <= n <= FIELD_BITS and blocks == expected_blocks and d % 2 == 0):
        raise ValueError(f"Unsupported cycle layout or distance for ({n}, {d}, {w})")
    t = w - d // 2 + 1
    if not n - q * b < t <= w:
        raise ValueError(f"Cannot normalize every checked subset for ({n}, {d}, {w})")

    def mask(word: list[int] | tuple[int, ...], j: int) -> int:
        def shift(i: int) -> int:
            block, offset = divmod(i, q)
            return q * block + (offset + j) % q if block < b else i

        return sum(1 << shift(i) for i in word)

    def anchors(word: list[int] | tuple[int, ...]) -> set[int]:
        return {(-i) % q for i in word if i // q < b}

    filename = f"reps/A{n}_{d}_{w}_{size}_reps.txt"
    if row["rep_file"] != filename:
        raise ValueError(f"Unexpected representative file for ({n}, {d}, {w})")
    words = verified_bytes(ANCILLARY / filename, row["rep_sha256"]).decode("ascii").splitlines()
    if len(words) != int(row["rep_count"]):
        raise ValueError(f"Wrong number of representatives in {filename}")

    representatives: list[tuple[int, list[int]]] = []
    owners: dict[int, int] = {}
    distances: dict[int, int] = {}
    for index, bits in enumerate(words):
        if len(bits) != n or set(bits) - {"0", "1"} or bits.count("1") != w:
            raise ValueError(f"Malformed word {index} in {filename}")
        support = [i for i, bit in enumerate(bits) if bit == "1"]
        original = mask(support, 0)
        period = next(j for j in range(1, q + 1) if mask(support, j) == original)
        representatives.append((period, support))
        for j in anchors(support):
            insert_record(owners, mask(support, j), index)
        for subset in combinations(support, t):
            for j in anchors(subset):
                insert_record(distances, mask(subset, j), mask(support, j))

    if sum(period for period, _ in representatives) != size:
        raise ValueError(f"Wrong total orbit size for ({n}, {d}, {w})")
    return representatives, owners, distances


def render_table(out: io.StringIO, name: str, table: dict[int, int]) -> None:
    def packed(values: tuple[int, ...]) -> int:
        return sum(value << (FIELD_BITS * index) for index, value in enumerate(values))

    def render(entries: list[tuple[int, int]]) -> str:
        if len(entries) <= FIELDS_PER_BLOCK:
            keys, values = zip(*entries)
            part = f"{name}Part{next(part_numbers)}"
            print(f"private def {part} : Table :=", file=out)
            print(f"  .block {len(entries)} 0x{packed(keys):x} 0x{packed(values):x}\n", file=out)
            return part
        mid = len(entries) // 2
        before = render(entries[:mid])
        after = render(entries[mid:])
        return f"(.split {entries[mid][0]} {before} {after})"

    part_numbers = iter(range(len(table)))
    root = render(sorted(table.items()))
    print(f"private def {name} : Table :=\n  {root}\n", file=out)


def render_module(row: dict[str, str], module_name: str) -> str:
    representatives, owners, distances = seed_certificate(row)
    n, d, w, size, q = (int(row[key]) for key in ("n", "d", "w", "M", "order"))
    b = row["blocks"].split().count(str(q))
    t = w - d // 2 + 1
    out = io.StringIO()
    out.write(f"""module

public import ThirteenImprovedBinary.Lemmas.Construction

public section

/-!
Generated with tools/generate_certificates.py from the publicly released
mathematical witnesses of Peter Rafat Adel Iskandar, arXiv:2611.24958v1.
-/

set_option maxRecDepth 100000
set_option maxHeartbeats 0

namespace ThirteenImprovedBinary.Certificates.{module_name}

open ThirteenImprovedBinary.Certificate

""")
    render_table(out, "owners", owners)
    render_table(out, "distances", distances)
    check = f"checkRows {q} {b} {n} {w} {t} owners distances"
    chunks, passes, lengths = [], [], []
    for start in range(0, len(representatives), ROWS_PER_CHECK):
        index = start // ROWS_PER_CHECK
        chunk = representatives[start:start + ROWS_PER_CHECK]
        chunk_name = f"rows{index}"
        pass_name = f"checked{index}"
        chunks.append(chunk_name)
        passes.append(pass_name)
        print(f"private def {chunk_name} : List (Nat × List Nat) := [", file=out)
        print(",\n".join(f"  ({period}, {support})" for period, support in chunk), file=out)
        print("]\n", file=out)
        print(f"private theorem {pass_name} : {check} {start} {chunk_name} = true := by", file=out)
        print("  decide +kernel\n", file=out)
        if start + ROWS_PER_CHECK < len(representatives):
            length_name = f"{chunk_name}Length"
            lengths.append(length_name)
            print(f"private theorem {length_name} : {chunk_name}.length = {len(chunk)} := by", file=out)
            print("  decide +kernel\n", file=out)

    print("private def rows : List (Nat × List Nat) :=\n  " + " ++\n    ".join(chunks) + "\n", file=out)
    print(f"private theorem checked : {check} 0 rows = true := by", file=out)
    lemmas = ["rows", "checkRows_append", "Nat.reduceAdd", "Bool.and_true"]
    if len(chunks) > 2:
        lemmas.append("List.length_append")
    lemmas += lengths + passes
    groups = [", ".join(lemmas[i:i + 7]) for i in range(0, len(lemmas), 7)]
    print("  simp only [" + ",\n    ".join(groups) + "]\n", file=out)
    print(f"private theorem size : (rows.map Prod.fst).sum = {size} := by", file=out)
    print("  decide +kernel\n", file=out)
    print(f"theorem bound : HasCode {n} {d} {w} {size} :=", file=out)
    print("  code_of_checkRows (by decide) (by decide) (by decide) (by decide) checked size\n", file=out)
    print(f"end ThirteenImprovedBinary.Certificates.{module_name}", file=out)
    return out.getvalue()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Check the tracked outputs without writing")
    args = parser.parse_args()
    try:
        manifest = verified_bytes(ANCILLARY / "ORBIT_MANIFEST.csv", MANIFEST_SHA256)
        rows = csv.DictReader(io.StringIO(manifest.decode("ascii")))
        files = {}
        for row in rows:
            name = f"Code{int(row['n'])}d{int(row['d'])}"
            files[OUTPUT / f"{name}.lean"] = render_module(row, name).encode("utf-8")
        if len(files) != 13:
            raise ValueError("Expected thirteen distinct rows")
        if args.check:
            stale = set(OUTPUT.glob("Code*d*.lean")) - files.keys()
            stale.update(path for path, contents in files.items() if not path.is_file() or path.read_bytes() != contents)
            if stale:
                raise ValueError("Certificate files differ: " + ", ".join(path.name for path in sorted(stale)))
        else:
            OUTPUT.mkdir(parents=True, exist_ok=True)
            for path, contents in files.items():
                path.write_bytes(contents)
    except (OSError, ValueError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    print(f"{'Verified' if args.check else 'Generated'} {len(files)} certificate modules.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
