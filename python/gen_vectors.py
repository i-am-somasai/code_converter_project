#!/usr/bin/env python3
"""Generate exhaustive 8-bit Binary <-> Gray golden test vectors as CSV."""

import csv
import os
import sys

from golden_model import bin_to_gray, gray_to_bin


def main(argv: list[str]) -> int:
    out_path = argv[1] if len(argv) > 1 else "build/golden_vectors.csv"
    parent = os.path.dirname(out_path)
    if parent:
        os.makedirs(parent, exist_ok=True)
    with open(out_path, "w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["mode", "in_hex", "out_hex"])
        for n in range(256):
            writer.writerow(["b2g", f"{n:02x}", f"{bin_to_gray(n):02x}"])
        for n in range(256):
            writer.writerow(["g2b", f"{n:02x}", f"{gray_to_bin(n):02x}"])
    print(f"Wrote 512 golden vectors to {out_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
