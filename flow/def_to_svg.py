#!/usr/bin/env python3
"""Render a clean SVG layout view from build/openroad/route.def (stdlib only).

NOTE: This draws the die, core, placed standard-cell bounding boxes, I/O pins,
PDN stripes, and routed wires straight from the OpenROAD DEF file — it is NOT
a transistor-level GDS render.
"""

import html
import os
import re
import sys

# Orientation transform: cell master dimensions are usually fetched from LEF;
# when LEF is available we parse exact SIZE w BY h, else fall back to 1 site x 1 row.
DEF_DEFAULT = "build/openroad/route.def"
OUT_DEFAULT = "reports/layout.svg"

LAYER_COLORS = {
    "met1": ("#2b6cb0", 0.72),
    "met2": ("#c53030", 0.75),
    "met3": ("#2f855a", 0.80),
    "met4": ("#b7791f", 0.45),
    "met5": ("#6b46c1", 0.40),
}


def resolve_cell_lef() -> str:
    pdk_root = os.environ.get("PDK_ROOT", "")
    candidates = []
    if pdk_root:
        candidates.append(os.path.join(pdk_root, "sky130A/libs.ref/sky130_fd_sc_hd/lef/sky130_fd_sc_hd.lef"))
        candidates.append(os.path.join(pdk_root, "libs.ref/sky130_fd_sc_hd/lef/sky130_fd_sc_hd.lef"))
    home = os.path.expanduser("~")
    volare_root = os.path.join(home, ".volare/volare/sky130/versions")
    if os.path.isdir(volare_root):
        for v in sorted(os.listdir(volare_root)):
            candidates.append(
                os.path.join(volare_root, v, "sky130A/libs.ref/sky130_fd_sc_hd/lef/sky130_fd_sc_hd.lef")
            )
    for c in candidates:
        if os.path.isfile(c):
            return c
    return ""


def parse_lef_sizes(lef_path: str) -> dict[str, tuple[float, float]]:
    sizes: dict[str, tuple[float, float]] = {}
    if not lef_path or not os.path.isfile(lef_path):
        return sizes
    cur = None
    with open(lef_path, "r") as f:
        for line in f:
            s = line.strip()
            if s.startswith("MACRO "):
                cur = s.split()[1]
            elif cur and s.startswith("SIZE "):
                m = re.match(r"SIZE\s+([0-9.]+)\s+BY\s+([0-9.]+)", s)
                if m:
                    sizes[cur] = (float(m.group(1)), float(m.group(2)))
            elif s.startswith("END ") and cur and s.split()[1] == cur:
                cur = None
    return sizes


def parse_def(def_path: str):
    with open(def_path, "r") as f:
        text = f.read()

    m = re.search(r"DESIGN\s+(\S+)\s*;", text)
    design = m.group(1) if m else "Design"

    m = re.search(r"UNITS DISTANCE MICRONS\s+(\d+)\s*;", text)
    dbu = float(m.group(1)) if m else 1000.0

    m = re.search(r"DIEAREA\s*\(\s*(-?\d+)\s+(-?\d+)\s*\)\s*\(\s*(-?\d+)\s+(-?\d+)\s*\)", text)
    die = tuple(int(m.group(i)) / dbu for i in range(1, 5)) if m else (0.0, 0.0, 100.0, 100.0)

    # Components
    components = []
    comp_sec = re.search(r"COMPONENTS\s+\d+\s*;(.*?)END COMPONENTS", text, re.S)
    if comp_sec:
        for entry in comp_sec.group(1).split(";"):
            entry = " ".join(entry.split())
            cm = re.match(r"-\s+(\S+)\s+(\S+).*?(?:PLACED|FIXED)\s*\(\s*(-?\d+)\s+(-?\d+)\s*\)\s+(\S+)", entry)
            if cm:
                components.append((cm.group(1), cm.group(2), int(cm.group(3)) / dbu, int(cm.group(4)) / dbu, cm.group(5)))

    # Pins
    pins = []
    pin_sec = re.search(r"PINS\s+\d+\s*;(.*?)END PINS", text, re.S)
    if pin_sec:
        for entry in pin_sec.group(1).split(";"):
            entry = " ".join(entry.split())
            pm = re.match(r"-\s+(\S+)\s+\+\s+NET\s+(\S+).*?LAYER\s+(\S+).*?PLACED\s*\(\s*(-?\d+)\s+(-?\d+)\s*\)", entry)
            if not pm:
                pm = re.match(r"-\s+(\S+)\s+\+\s+NET\s+(\S+).*?LAYER\s+(\S+).*?FIXED\s*\(\s*(-?\d+)\s+(-?\d+)\s*\)", entry)
            if pm:
                pins.append((pm.group(1), pm.group(3), int(pm.group(4)) / dbu, int(pm.group(5)) / dbu))

    # Special nets (PDN stripes)
    pdn_segs = []
    snet_sec = re.search(r"SPECIALNETS\s+\d+\s*;(.*?)END SPECIALNETS", text, re.S)
    if snet_sec:
        for entry in snet_sec.group(1).split(";"):
            nm = re.match(r"\s*-\s+(\S+)", entry)
            if not nm:
                continue
            net = nm.group(1)
            for sm in re.finditer(
                r"(?:ROUTED|NEW)\s+(met[1-5])\s+(\d+)(?:\s+\+\s+SHAPE\s+\S+)?\s+\(\s*(-?\d+)\s+(-?\d+)\s*\)\s+\(\s*(\*|-?\d+)\s+(\*|-?\d+)\s*\)",
                entry,
            ):
                layer = sm.group(1)
                width = int(sm.group(2)) / dbu
                x1, y1 = int(sm.group(3)) / dbu, int(sm.group(4)) / dbu
                x2 = x1 if sm.group(5) == "*" else int(sm.group(5)) / dbu
                y2 = y1 if sm.group(6) == "*" else int(sm.group(6)) / dbu
                pdn_segs.append((net, layer, width, x1, y1, x2, y2))

    # Regular routed nets
    wires = []
    net_sec = re.search(r"\nNETS\s+\d+\s*;(.*?)END NETS", text, re.S)
    if net_sec:
        for entry in net_sec.group(1).split(";"):
            for tok in re.finditer(r"(?:ROUTED|NEW)\s+(met[1-5])\s+(.*?)(?=(?:ROUTED|NEW)\s+|$)", entry, re.S):
                layer = tok.group(1)
                body = tok.group(2)
                pts = re.findall(r"\(\s*(\*|-?\d+)\s+(\*|-?\d+)\s*\)", body)
                cur = None
                for px, py in pts:
                    if cur is None:
                        if px != "*" and py != "*":
                            cur = (int(px) / dbu, int(py) / dbu)
                    else:
                        nx = cur[0] if px == "*" else int(px) / dbu
                        ny = cur[1] if py == "*" else int(py) / dbu
                        if (nx, ny) != cur:
                            wires.append((layer, cur[0], cur[1], nx, ny))
                        cur = (nx, ny)

    return design, die, components, pins, pdn_segs, wires


def cell_style(master: str) -> tuple[str, str]:
    if "__fill_" in master:
        return ("#edf2f7", "#cbd5e0")
    if "__tapvpwrvgnd_" in master:
        return ("#feebc8", "#dd6b20")
    if "__decap_" in master:
        return ("#e9d8fd", "#805ad5")
    if "__clkbuf_" in master:
        return ("#fed7d7", "#c53030")
    if "__df" in master:
        return ("#bee3f8", "#2b6cb0")
    return ("#c6f6d5", "#2f855a")


def main(argv: list[str]) -> int:
    def_path = argv[1] if len(argv) > 1 else DEF_DEFAULT
    out_path = argv[2] if len(argv) > 2 else OUT_DEFAULT
    if not os.path.isfile(def_path):
        print(f"ERROR: DEF file not found: {def_path}", file=sys.stderr)
        return 1

    lef_sizes = parse_lef_sizes(resolve_cell_lef())
    design, (dx0, dy0, dx1, dy1), components, pins, pdn_segs, wires = parse_def(def_path)
    dw, dh = dx1 - dx0, dy1 - dy0

    scale = 9.0
    pad_l, pad_r, pad_t, pad_b = 50.0, 210.0, 65.0, 55.0
    svg_w = dw * scale + pad_l + pad_r
    svg_h = dh * scale + pad_t + pad_b

    def sx(x: float) -> float:
        return pad_l + (x - dx0) * scale

    def sy(y: float) -> float:
        return pad_t + (dy1 - y) * scale

    lines = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{svg_w:.1f}" height="{svg_h:.1f}" viewBox="0 0 {svg_w:.1f} {svg_h:.1f}">',
        '<rect width="100%" height="100%" fill="#ffffff"/>',
        f'<text x="{pad_l:.1f}" y="28" font-family="monospace" font-size="16" font-weight="bold" fill="#1a202c">{html.escape(design)} — SKY130 Layout (drawn from route.def)</text>',
        f'<text x="{pad_l:.1f}" y="48" font-family="monospace" font-size="11" fill="#4a5568">Die: {dw:.3f} x {dh:.3f} um | Cells: {len(components)} | Pins: {len(pins)} | Wire segments: {len(wires)} | Not a GDS render</text>',
        # Die outline
        f'<rect x="{sx(dx0):.2f}" y="{sy(dy1):.2f}" width="{dw*scale:.2f}" height="{dh*scale:.2f}" fill="#f7fafc" stroke="#1a202c" stroke-width="2"/>',
        '<g id="cells">',
    ]

    for name, master, x, y, _orient in components:
        w, h = lef_sizes.get(master, (0.46, 2.72))
        fill, stroke = cell_style(master)
        lines.append(
            f'<rect x="{sx(x):.2f}" y="{sy(y+h):.2f}" width="{w*scale:.2f}" height="{h*scale:.2f}" '
            f'fill="{fill}" stroke="{stroke}" stroke-width="0.45"/>'
        )
    lines.append("</g>")

    # PDN met4/met5 stripes (skip thin met1 rails to keep SVG compact and legible)
    lines.append('<g id="pdn" opacity="0.45">')
    for net, layer, width, x1, y1, x2, y2 in pdn_segs:
        if layer not in ("met4", "met5"):
            continue
        color = "#d69e2e" if net == "VDD" else "#5a67d8"
        lines.append(
            f'<line x1="{sx(x1):.2f}" y1="{sy(y1):.2f}" x2="{sx(x2):.2f}" y2="{sy(y2):.2f}" '
            f'stroke="{color}" stroke-width="{max(width*scale, 2.0):.2f}"/>'
        )
    lines.append("</g>")

    # Routed signal & clock wires
    lines.append('<g id="wires" fill="none" stroke-linecap="round">')
    for layer in ("met1", "met2", "met3", "met4", "met5"):
        color, alpha = LAYER_COLORS[layer]
        sw = {"met1": 1.0, "met2": 1.2, "met3": 1.6, "met4": 2.0, "met5": 2.5}[layer]
        for wl, x1, y1, x2, y2 in wires:
            if wl != layer:
                continue
            lines.append(
                f'<line x1="{sx(x1):.2f}" y1="{sy(y1):.2f}" x2="{sx(x2):.2f}" y2="{sy(y2):.2f}" '
                f'stroke="{color}" stroke-opacity="{alpha}" stroke-width="{sw}"/>'
            )
    lines.append("</g>")

    # I/O pins
    lines.append('<g id="pins">')
    for pname, _layer, px, py in pins:
        cx, cy = sx(px), sy(py)
        lines.append(f'<circle cx="{cx:.2f}" cy="{cy:.2f}" r="3.2" fill="#e53e3e" stroke="#fff" stroke-width="0.6"/>')
    lines.append("</g>")

    # Legend
    lx = sx(dx1) + 20
    ly = pad_t + 10
    legend = [
        ("Std cell (comb)", "#c6f6d5", "#2f855a"),
        ("Flip-flop (df*)", "#bee3f8", "#2b6cb0"),
        ("CTS clkbuf", "#fed7d7", "#c53030"),
        ("Tap cell", "#feebc8", "#dd6b20"),
        ("Endcap decap", "#e9d8fd", "#805ad5"),
        ("Filler (fill_*)", "#edf2f7", "#cbd5e0"),
        ("met1 signal", "#2b6cb0", "#2b6cb0"),
        ("met2 signal", "#c53030", "#c53030"),
        ("met3 signal", "#2f855a", "#2f855a"),
        ("PDN VDD (m4/m5)", "#d69e2e", "#d69e2e"),
        ("PDN VSS (m4/m5)", "#5a67d8", "#5a67d8"),
        ("I/O pin", "#e53e3e", "#e53e3e"),
    ]
    lines.append('<g id="legend" font-family="monospace" font-size="11" fill="#2d3748">')
    for i, (label, fill, stroke) in enumerate(legend):
        yy = ly + i * 22
        lines.append(f'<rect x="{lx:.1f}" y="{yy:.1f}" width="14" height="12" fill="{fill}" stroke="{stroke}" stroke-width="0.8"/>')
        lines.append(f'<text x="{lx+22:.1f}" y="{yy+10:.1f}">{html.escape(label)}</text>')
    lines.append("</g>")

    lines.append(
        f'<text x="{pad_l:.1f}" y="{svg_h - 18:.1f}" font-family="monospace" font-size="10" fill="#718096">'
        'Source: build/openroad/route.def (OpenROAD post-route DEF; not a GDS render)</text>'
    )
    lines.append("</svg>\n")

    os.makedirs(os.path.dirname(out_path) or ".", exist_ok=True)
    with open(out_path, "w") as f:
        f.write("\n".join(lines))

    size_kb = os.path.getsize(out_path) / 1024.0
    print(f"Wrote {out_path} ({size_kb:.1f} KB): {len(components)} cells, {len(pins)} pins, {len(pdn_segs)} PDN segs, {len(wires)} wire segs")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
