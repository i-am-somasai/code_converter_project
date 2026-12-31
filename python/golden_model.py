#!/usr/bin/env python3
"""Independent 8-bit Binary <-> Gray code golden model."""

import sys


def _check_byte(value: int) -> int:
    if not isinstance(value, int) or isinstance(value, bool):
        raise ValueError(f"Expected integer, got {type(value).__name__}")
    if value < 0 or value > 0xFF:
        raise ValueError(f"Value {value} out of 8-bit range (0x00..0xFF)")
    return value


def bin_to_gray(val: int) -> int:
    """Convert an 8-bit unsigned binary integer to Gray code."""
    b = _check_byte(val)
    return b ^ (b >> 1)


def gray_to_bin(val: int) -> int:
    """Convert an 8-bit Gray code integer to unsigned binary."""
    g = _check_byte(val)
    b = g & 0x80
    for i in range(6, -1, -1):
        prev_bit = (b >> (i + 1)) & 1
        cur_gray = (g >> i) & 1
        b |= (prev_bit ^ cur_gray) << i
    return b


def parse_value(text: str) -> int:
    """Parse an 8-bit integer from 0x.., 0b.., or decimal/plain hex string."""
    s = text.strip()
    if not s:
        raise ValueError("Empty value")
    if s.startswith(("0b", "0B")):
        bits = s[2:]
        if not bits or any(c not in "01" for c in bits):
            raise ValueError(f"Invalid binary value: {text!r}")
        if len(bits) > 8:
            raise ValueError(f"Binary value exceeds 8 bits: {text!r}")
        return _check_byte(int(bits, 2))
    if s.startswith(("0x", "0X")):
        hexd = s[2:]
        if not hexd or any(c not in "0123456789abcdefABCDEF" for c in hexd):
            raise ValueError(f"Invalid hex value: {text!r}")
        return _check_byte(int(hexd, 16))
    # Accept plain hex only if strictly hex digits and within 8 bits
    try:
        return _check_byte(int(s, 0))
    except ValueError as exc:
        raise ValueError(
            f"Invalid value {text!r}; use 0xHH, 0bBBBBBBBB, or 0..255"
        ) from exc


def self_test() -> int:
    """Verify round-trip and Gray adjacency across all 256 8-bit values."""
    for n in range(256):
        g = bin_to_gray(n)
        b = gray_to_bin(g)
        if b != n:
            raise AssertionError(f"Round-trip failed for 0x{n:02X}: g=0x{g:02X}, b=0x{b:02X}")
        g_next = bin_to_gray((n + 1) & 0xFF)
        diff = g ^ g_next
        if diff.bit_count() != 1:
            raise AssertionError(
                f"Adjacency failed for {n} -> {(n + 1) & 0xFF}: "
                f"0x{g:02X} vs 0x{g_next:02X}"
            )
    print("Python golden model self-test PASSED (256 round-trips, 256 adjacencies)")
    return 0


def main(argv: list[str]) -> int:
    if len(argv) == 2 and argv[1] == "--self-test":
        return self_test()
    if len(argv) != 3:
        print(
            "Usage: python3 python/golden_model.py <b2g|g2b> <value>\n"
            "       python3 python/golden_model.py --self-test",
            file=sys.stderr,
        )
        return 2
    mode = argv[1].lower()
    if mode not in ("b2g", "g2b"):
        print(f"Error: invalid mode {argv[1]!r}; expected 'b2g' or 'g2b'", file=sys.stderr)
        return 2
    try:
        val = parse_value(argv[2])
    except ValueError as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 2
    out = bin_to_gray(val) if mode == "b2g" else gray_to_bin(val)
    print(f"MODE={mode} IN=0x{val:02X} ({val:08b}) OUT=0x{out:02X} ({out:08b})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
