#!/usr/bin/env bash
# Magic GDS stream-out, full DRC, SPICE extraction, and Netgen LVS wrapper
# Usage (from repository root): bash flow/gds_lvs.sh
set -euo pipefail

DESIGN_NAME="Code_Converter"
DEF_FILE="build/openroad/route.def"
VERILOG_IN="build/openroad/route_pwr.v"
PORT_CHECK="reports/openroad_port_check.txt"
GDS_OUT="build/magic/${DESIGN_NAME}.gds"
SPICE_OUT="build/magic/${DESIGN_NAME}.spice"
EXT_DIR="build/magic/ext"
DRC_RPT="reports/magic_drc_summary.txt"
LVS_RPT="reports/netgen_lvs_summary.txt"

SKIP_DRC="${SKIP_DRC:-0}"
SKIP_EXT="${SKIP_EXT:-0}"

resolve_sky130_pdk() {
    if [ -n "${PDK_ROOT:-}" ]; then
        if [ -d "$PDK_ROOT/sky130A" ]; then echo "$PDK_ROOT/sky130A"; return; fi
        if [ -d "$PDK_ROOT" ]; then echo "$PDK_ROOT"; return; fi
    fi
    local cand
    cand=$(ls -d "$HOME"/.volare/volare/sky130/versions/*/sky130A 2>/dev/null | sort | tail -n 1 || true)
    if [ -n "$cand" ] && [ -d "$cand" ]; then echo "$cand"; return; fi
    cand=$(ls -d "$HOME"/.ciel/ciel/sky130/versions/*/sky130A 2>/dev/null | sort | tail -n 1 || true)
    if [ -n "$cand" ] && [ -d "$cand" ]; then echo "$cand"; return; fi
    if [ -d "/usr/share/pdk/sky130A" ]; then echo "/usr/share/pdk/sky130A"; return; fi
    echo ""
}

PDK_DIR="$(resolve_sky130_pdk)"
if [ -z "$PDK_DIR" ] || [ ! -d "$PDK_DIR" ]; then
    echo "ERROR: SKY130 PDK not found. Set PDK_ROOT or install sky130A via volare." >&2
    exit 1
fi
for f in "$DEF_FILE" "$VERILOG_IN" "$PORT_CHECK"; do
    if [ ! -f "$f" ]; then
        echo "ERROR: Missing $f. Run 'make pnr' first." >&2
        exit 1
    fi
done

# LVS is only trustworthy when OpenROAD Stage 0 confirmed 0 disconnected top-level pins.
DISC_COUNT=$(awk -F': ' '/Disconnected top-level ports/{print $2}' "$PORT_CHECK")
if [ "$DISC_COUNT" != "0" ]; then
    echo "ERROR: Disconnected top-level ports = ${DISC_COUNT:-unknown} (expected 0). Aborting signoff." >&2
    exit 1
fi
echo "Verified Stage 0 port check: 0 disconnected top-level ports."

command -v magic >/dev/null 2>&1 || { echo "ERROR: magic not found in PATH." >&2; exit 1; }
command -v netgen >/dev/null 2>&1 || { echo "ERROR: netgen not found in PATH." >&2; exit 1; }

mkdir -p build/magic reports "$EXT_DIR"

PDK_ROOT="$(dirname "$PDK_DIR")"
export PDK_ROOT PDK_DIR DESIGN_NAME DEF_FILE GDS_OUT SPICE_OUT DRC_RPT EXT_DIR VERILOG_IN LVS_RPT SKIP_DRC SKIP_EXT

echo "=== Tool versions ==="
echo "magic:  $(magic --version </dev/null)"
NETGEN_OUT="$(netgen -batch quit </dev/null 2>&1 || true)"
echo "netgen: $(printf '%s\n' "$NETGEN_OUT" | sed -n '1p')"

echo "=== Step 1: Magic GDS stream-out / DRC / SPICE extraction ==="
MAGIC_START="$(date +%s)"
magic -noconsole -dnull \
    -rcfile "$PDK_DIR/libs.tech/magic/sky130A.magicrc" \
    flow/magic_gds_drc_ext.tcl
MAGIC_END="$(date +%s)"
echo "Magic elapsed: $((MAGIC_END - MAGIC_START)) s"

if [ -f "$GDS_OUT" ]; then
    echo "GDS size: $(ls -lh "$GDS_OUT" | awk '{print $5}') ($GDS_OUT)"
fi

if [ "$SKIP_DRC" != "1" ] && [ -f "$DRC_RPT" ]; then
    echo "=== Magic DRC summary ==="
    tail -n 5 "$DRC_RPT"
fi

if [ "$SKIP_EXT" != "1" ]; then
    if [ ! -f "$SPICE_OUT" ]; then
        echo "ERROR: Magic did not produce $SPICE_OUT; aborting Netgen LVS." >&2
        exit 1
    fi
    echo "=== Step 2: Netgen LVS ==="
    LVS_START="$(date +%s)"
    SPICE_IN="$SPICE_OUT" MAGIC_EXT_USE_GDS=1 netgen -batch source flow/netgen_lvs.tcl </dev/null
    LVS_END="$(date +%s)"
    echo "Netgen elapsed: $((LVS_END - LVS_START)) s"
    if [ -f "$LVS_RPT" ]; then
        echo "=== Netgen LVS summary ==="
        tail -n 25 "$LVS_RPT"
    fi
fi
