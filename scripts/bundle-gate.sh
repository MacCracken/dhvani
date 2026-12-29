#!/usr/bin/env bash
# bundle-gate.sh -- dist/ is current, and dist/dhvani-core.cyr works for a program that has abaco and no other sibling.
#
#   bash scripts/bundle-gate.sh            # everything
#   bash scripts/bundle-gate.sh x86_64     # some parts: current lists x86_64 aarch64 win
#
# `cyrius test` can't show the second: in this repo it puts every [deps] bundle in front of a suite. So this builds
# tests/bundle_core.tcyr in a folder of its own, as a consumer does, for each target:
#   - with abaco alone. Any warning fails, and all of the suite's checks have to pass;
#   - beside hisab, goonj, naad, sankoch, shravan, ghurni and garjan, the libraries of a game's sound. The core may
#     add no warning to those that they give without it, and the checks have to pass there as well.
# `lists` compares [lib.core] with [lib]: the same modules in the same order, less the nine of WITHOUT.
# `current` is `cyrius distlib --check`, and it is the slowest part.
#
# The parts run at the same time. aarch64 needs qemu-aarch64 and win needs wine to run what they build. Without them they
# compile it all the same, and say by name that nothing ran.
set -u
cd "$(dirname "$0")/.." || exit 2
ROOT=$PWD
WITHOUT="synthesis sampler voice_synth g2p creature environment mechanical acoustics playback"
SOUND="hisab goonj naad sankoch shravan ghurni garjan"
export WINEDEBUG=-all
WORK=$(mktemp -d) || exit 2
trap 'rm -rf "$WORK"' EXIT

bad() { echo "FAILED: $*"; exit 1; }

part_current() {
    cyrius distlib --check > "$WORK/current.log" 2>&1 || { tail -5 "$WORK/current.log"; bad "dist/ is stale: run cyrius distlib --all"; }
    echo "both bundles are current"
}

# The modules of a [lib] table, in order, one a line.
modules() { awk -v table="[$1]" '$0 == table { on = 1; next } /^\]/ { on = 0 } on && match($0, /src\/[a-z0-9_]+\.cyr/) { print substr($0, RSTART + 4, RLENGTH - 8) }' cyrius.cyml; }
# A bundle's lines, each behind the name of its module, without the blank ones.
lines() { awk '/^# --- .*\.cyr ---$/ { name = $3 } name != "" && NF { print name "\t" $0 }' "$1"; }
part_lists() {
    local n
    diff <(modules lib | grep -vxF "$(tr ' ' '\n' <<< "$WITHOUT")") <(modules lib.core) \
        || bad "[lib.core] is not [lib] less: $WITHOUT"
    n=$(modules lib.core | wc -l)
    [ "$n" -gt 0 ] || bad "[lib.core] names no module"
    # Each module's text is the same in both, so what the core computes is what the full bundle computes.
    lines dist/dhvani-core.cyr > "$WORK/core.txt"
    lines dist/dhvani.cyr | grep -vE "^($(tr ' ' '|' <<< "$WITHOUT"))\.cyr" > "$WORK/full.txt"
    cmp "$WORK/core.txt" "$WORK/full.txt" || bad "a module differs between the two bundles"
    echo "$n modules, each as in dist/dhvani.cyr"
}

# project <dir> <bundle>... : a consumer's project whose entry includes the bundles in order
project() {
    local dir=$1 b
    shift
    mkdir -p "$dir/build" "$dir/dist" "$dir/tests" "$dir/lib"
    cp dist/dhvani-core.cyr "$dir/dist/"
    cp tests/bundle_core.tcyr tests/bundle_surface.cyr "$dir/tests/"
    cat > "$dir/cyrius.cyml" << TOML
[package]
name = "consumer"
version = "0.0.0"
$(grep '^cyrius = ' cyrius.cyml)
[build]
entry = "empty.cyr"
output = "build/empty"
[deps]
stdlib = ["syscalls", "string", "alloc", "str", "fmt", "vec", "io", "args", "math", "ganita", "result", "tagged", "fnptr", "hashmap", "chrono", "sakshi", "bayan", "mmap", "thread", "thread_local", "simd", "freelist", "assert"]
TOML
    for b in "$@"; do echo "include \"lib/$b.cyr\""; done > "$dir/siblings.cyr"
    { cat "$dir/siblings.cyr"; printf 'fn main(): i64 { return 0; }\nvar r = main();\nsys_exit_group(r);\n'; } > "$dir/empty.cyr"
    # The suite includes abaco itself, so the others go in front of it.
    { grep -v '"lib/abaco.cyr"' "$dir/siblings.cyr"; cat "$dir/tests/bundle_core.tcyr"; } > "$dir/suite.cyr"
    (cd "$dir" && cyrius deps > deps.log 2>&1) || { tail -5 "$dir/deps.log"; bad "the stdlib of a consumer"; }
    for b in "$@"; do cp "$ROOT/lib/$b.cyr" "$dir/lib/"; done
}
# build <dir> <what> [flag] : compiles <what>.cyr; its log is <what>.log and its warnings <what>.warn. The compiler's advice
# on the static data of a whole program carries a count of bytes, which differs from program to program: without it.
build() {
    local dir=$1 what=$2
    shift 2
    (cd "$dir" && cyrius build "$@" "$what.cyr" "build/$what$EXE" > "$what.log" 2>&1) || { tail -8 "$dir/$what.log"; bad "$what.cyr does not compile in $(basename "$dir")"; }
    grep -E 'warn(ing)?:' "$dir/$what.log" | sed -E 's/^warning:<source>:[0-9:]+ //; s/\([0-9]+ bytes\)/(N bytes)/' | sort > "$dir/$what.warn"
}
# Runs the suite; the last line has to say that every check passed.
run() {
    local dir=$1 out
    if [ -n "$HOW" ] && ! command -v "$HOW" > /dev/null; then echo "$TARGET: SKIPPED the run, no $HOW"; return; fi
    out=$(cd "$dir" && $HOW "./build/suite$EXE" 2>&1 | tr -d '\r')
    out=$(grep -E '^[0-9]+ passed, 0 failed' <<< "$out") || bad "the suite on $TARGET in $(basename "$dir")"
    [ "${out%% *}" -gt 0 ] || bad "the suite on $TARGET checked nothing"
    echo "$TARGET, $2: $out, no warning of dhvani's"
}
target() { # target <name> <how to run> <suffix> [flag]
    local alone="$WORK/$1-alone" beside="$WORK/$1-beside"
    TARGET=$1 HOW=$2 EXE=$3
    shift 3
    project "$alone" abaco
    build "$alone" suite "$@"
    [ ! -s "$alone/suite.warn" ] || { head -20 "$alone/suite.warn"; bad "warnings on $TARGET with abaco alone"; }
    run "$alone" "with abaco alone"
    # shellcheck disable=SC2086 # a list of names
    project "$beside" $SOUND abaco
    build "$beside" empty "$@"
    build "$beside" suite "$@"
    comm -13 "$beside/empty.warn" "$beside/suite.warn" > "$beside/new.warn"
    [ ! -s "$beside/new.warn" ] || { head -20 "$beside/new.warn"; bad "the core adds warnings on $TARGET beside: $SOUND"; }
    run "$beside" "beside a game's sound libraries"
}
part_x86_64() { target x86_64 "" ""; }
part_aarch64() { target aarch64 qemu-aarch64 "" --aarch64; }
part_win() { target win wine .exe --win; }

[ $# -gt 0 ] || set -- current lists x86_64 aarch64 win
jobs=()
for part in "$@"; do
    declare -F "part_$part" > /dev/null || { echo "no such part: $part"; exit 2; }
    (trap - EXIT; "part_$part") > "$WORK/$part.out" 2>&1 & jobs+=($!)
done
failed=0 i=0
for part in "$@"; do
    wait "${jobs[$i]}" && word=ok || { word=FAILED; failed=1; }
    echo "$part: $word"
    sed 's/^/  /' "$WORK/$part.out"
    i=$((i + 1))
done
exit $failed
