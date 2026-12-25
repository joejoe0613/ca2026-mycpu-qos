#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
mode=${1:-unit}
[[ "$mode" == unit || "$mode" == budget || "$mode" == integrated ]] || exit 2
out="$root/build/qos/ref/$mode"
mkdir -p "$out"
cd "$root/externals/axi_rt"
check_rev() {
    local got
    got=$(git -C "$1" rev-parse HEAD)
    if [[ "$got" != "$2" ]]; then
        echo "Unexpected revision at $1: $got (expected $2)" >&2
        exit 1
    fi
}
check_rev . 50153a346b753dc2bc7723c446656a43db35d02d
check_rev "$(bender path axi)" fccffb5953ec8564218ba05e20adbedec845e014
check_rev "$(bender path common_cells)" 2bd027cb87eaa9bf7d17196ec5f69864b35b630f
check_rev "$(bender path register_interface)" d7693be4aef1fc7e7eb2b00b41c42e87d959866c
bender script flist-plus -t rtl -t verilator > "$out/files_all.f"
grep -v 'src/deprecated/pad_functional[.]sv' "$out/files_all.f" > "$out/files.f"
verilator --binary --timing --assert --trace -Wno-fatal -j 2 \
  -I"$here" --top-module tb_ref --Mdir "$out/obj" -f "$out/files.f" \
  "$here/tb_ref.sv" > "$out/build.log" 2>&1 || {
  grep -m12 '^%Error' "$out/build.log" || tail -40 "$out/build.log"
  exit 1
}
cd "$out"
if [[ "$mode" == integrated ]]; then
  ./obj/Vtb_ref +integrated | tee integrated.log
  grep -q "^DONE D1-D4" integrated.log
  python3 "$here/check_integrated.py" integrated.csv | tee -a integrated.log
  echo "Output: $out/{integrated.csv,integrated.vcd,integrated.log,build.log}"
  exit 0
fi
if [[ "$mode" == budget ]]; then
  ./obj/Vtb_ref +budget | tee budget.log
  grep -q '^DONE B1-B4' budget.log
  python3 "$here/check_budget.py" budget.csv | tee -a budget.log
  echo "Output: $out/{budget.csv,budget.vcd,budget.log,build.log}"
  exit 0
fi
./obj/Vtb_ref | tee unit_smoke.log
grep -q '^PASS 5/5 integrated smoke cases' unit_smoke.log
echo "Output: $out/{unit_smoke.csv,unit_smoke.vcd,unit_smoke.log,build.log}"
