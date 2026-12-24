#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/../../.." && pwd)"
out="$root/build/qos/ref/corner"
mkdir -p "$out"
cd "$root/externals/axi_rt"
[[ "$(git rev-parse HEAD)" == 50153a346b753dc2bc7723c446656a43db35d02d ]] || {
  echo "Expected AXI-RT v0.0.0-alpha.10" >&2
  exit 1
}
bender script flist-plus -t rtl -t verilator > "$out/files_all.f"
grep -v 'src/deprecated/pad_functional[.]sv' "$out/files_all.f" > "$out/files.f"
verilator --binary --timing --trace --assert -Wno-fatal -j 2 \
  --top-module tb_splitter_corner --Mdir "$out/obj" -f "$out/files.f" \
  "$root/tools/qos/ref/tb_splitter_corner.sv" > "$out/build.log" 2>&1 || {
  grep -m10 '^%Error' "$out/build.log" || tail -50 "$out/build.log"
  exit 1
}
cd "$out"
./obj/Vtb_splitter_corner | tee corner.log
grep -q '^DONE C1-C4' corner.log
echo "Inspect $out/corner.csv and $out/corner.vcd"
