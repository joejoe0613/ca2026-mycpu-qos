#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/../../.." && pwd)"
out="$root/build/qos/ref/write"
mkdir -p "$out"
cd "$root/externals/axi_rt"
[[ "$(git rev-parse HEAD)" == 50153a346b753dc2bc7723c446656a43db35d02d ]] || {
    echo "Expected AXI-RT v0.0.0-alpha.10" >&2
    exit 1
}
bender script flist-plus -t rtl -t verilator > "$out/files_all.f"
grep -v 'src/deprecated/pad_functional[.]sv' "$out/files_all.f" > "$out/files.f"
verilator --binary --timing --trace --assert -Wno-fatal -j 2 \
    --top-module tb_splitter_write --Mdir "$out/obj" -f "$out/files.f" \
    "$root/tools/qos/ref/tb_splitter_write.sv" > "$out/build.log" 2>&1 || {
    tail -60 "$out/build.log" >&2
    exit 1
}
cd "$out"
echo "Compiler diagnostics: $out/build.log"
./obj/Vtb_splitter_write | tee splitter_write.log
grep -q '^PASS 4/4 directed write cases' splitter_write.log
