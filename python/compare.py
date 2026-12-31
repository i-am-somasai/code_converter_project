#!/usr/bin/env python3
"""Compare RTL output CSV against Python golden vector CSV."""

import csv
import sys


def load_csv(path: str) -> list[tuple[str, str, str]]:
    rows = []
    with open(path, "r", newline="") as f:
        reader = csv.DictReader(f)
        for row in reader:
            rows.append((
                row["mode"].strip().lower(),
                row["in_hex"].strip().lower(),
                row["out_hex"].strip().lower(),
            ))
    return rows


def main(argv: list[str]) -> int:
    if len(argv) != 3:
        print("Usage: python3 python/compare.py <golden.csv> <rtl.csv>", file=sys.stderr)
        return 2
    golden = load_csv(argv[1])
    rtl = load_csv(argv[2])
    if len(golden) != len(rtl):
        print(
            f"FAIL: vector count mismatch: golden={len(golden)}, rtl={len(rtl)}",
            file=sys.stderr,
        )
        return 1
    mismatches = 0
    for idx, (g_row, r_row) in enumerate(zip(golden, rtl)):
        if g_row != r_row:
            mismatches += 1
            print(
                f"FAIL[{idx}]: golden={g_row} vs rtl={r_row}",
                file=sys.stderr,
            )
    if mismatches:
        print(f"COMPARE FAILED: {mismatches} mismatch(es) out of {len(golden)}", file=sys.stderr)
        return 1
    print(f"COMPARE PASSED: {len(golden)}/512 RTL vectors match Python golden model")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
