#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
here=$PWD
root=$(cd ../../.. && pwd)
mode=${1:-smoke}
case "$mode" in
    unit) mode=smoke ;;
    run|smoke|budget|integrated|check-pins) ;;
    *) echo "Unknown ref target: $mode" >&2; exit 2 ;;
esac

while read -r name expected; do
    if [[ ! -e "$name/.git" ]]; then
        echo "Missing $name. Run git submodule update --init -- tools/qos/ref from the repo root." >&2
        exit 1
    fi
    actual=$(git -C "$name" rev-parse HEAD)
    link=$(git ls-files --stage -- "$name")
    if [[ "$actual" != "$expected" || "$link" != "160000 $expected 0"* ]]; then
        echo "Pin mismatch for $name: expected $expected, HEAD $actual, index $link" >&2
        exit 1
    fi
    if ! git -C "$name" diff --quiet HEAD --; then
        echo "Tracked changes in $name. Inspect that submodule before building." >&2
        exit 1
    fi
    echo "PIN $name $actual"
done < refs.lock
if [[ "$mode" == check-pins ]]; then exit 0; fi

base="$root/build/qos/ref"
obj="$base/obj_ref"
mkdir -p "$base"
verilator --version
if ! verilator --binary --timing --assert --trace -Wno-fatal -j 2 \
    --top-module tb_ref --Mdir "$obj" -f files.f > "$base/build.log" 2>&1; then
    grep -m12 '^%Error' "$base/build.log" || tail -40 "$base/build.log"
    exit 1
fi

simulate() (
    local suite=$1 stem=$1
    mkdir -p "$base/$suite"
    cd "$base/$suite"
    if [[ "$suite" == unit ]]; then
        stem=unit_smoke
        "$obj/Vtb_ref" | tee "$stem.log"
        grep -q '^PASS 5/5 integrated smoke cases' "$stem.log"
    else
        "$obj/Vtb_ref" "+$suite" | tee "$stem.log"
        if [[ "$suite" == budget ]]; then
            grep -q '^DONE B1-B4' "$stem.log"
        else
            grep -q '^DONE D1-D4' "$stem.log"
        fi
        python3 "$here/check_$suite.py" "$stem.csv" | tee -a "$stem.log"
    fi
    test -s "$stem.csv" && test -s "$stem.vcd" || exit 1
    echo "Output: $PWD/$stem.{csv,log,vcd}"
)
case "$mode" in
    smoke) simulate unit ;;
    budget|integrated) simulate "$mode" ;;
    run)
        simulate unit
        simulate budget
        simulate integrated
        echo "Level 3 complete: 5 smoke, 4 budget, 4 integrated reference cases"
        ;;
esac
