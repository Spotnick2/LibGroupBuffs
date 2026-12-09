#!/usr/bin/env bash
# tests/hosts.sh - run one real host's suite against a candidate library and
# against the library's base, and judge the difference (#107).
#
#   bash tests/hosts.sh <name> <host-dir> <candidate-lib> <base-lib> <out-dir>
#
# <host-dir> is the host checked out at its commit in tests/consumers.txt.
# LIBGLASS and WOWTESTKIT must already point at the host's OWN pins, fetched
# with the host's own tests/fetch_external.sh and tests/fetch_kit.sh: the
# shared stub runs on each host's kit, never this library's. Both runs share
# the host, LibGlass and the kit; only LIBGROUPBUFFS differs. Every path may
# be relative to the caller's directory: the script resolves them all first.
#
# Every host tests/test_*.lua runs in its own process, from the host's root,
# and never stops at the first failure. Raw output goes to
# <out-dir>/{candidate,base}/<file>.{out,exit}; the verdict
# (tests/hosts_compare.lua) to <out-dir>/report.md and stdout. Exits non-zero
# when the candidate made something worse or nothing could be compared.
#
# Works in CI (lua5.1 on PATH) and in Git Bash (set LUA and LUAC to the
# Windows interpreter and compiler).
set -uo pipefail

if [ $# -ne 5 ]; then
    echo "usage: bash tests/hosts.sh <name> <host-dir> <candidate-lib> <base-lib> <out-dir>" >&2
    exit 2
fi
name=$1
LUA=${LUA:-lua5.1}
LUAC=${LUAC:-luac5.1}
# Absolute paths in the form the interpreter reads (Git Bash's pwd -W gives
# C:/..., Linux has no -W).
abspath() { (cd "$1" && { pwd -W 2>/dev/null || pwd; }); }
host=$(abspath "$2") || { echo "no host checkout at $2" >&2; exit 2; }
cand=$(abspath "$3") || { echo "no candidate library at $3" >&2; exit 2; }
base=$(abspath "$4") || { echo "no base library at $4" >&2; exit 2; }
mkdir -p "$5/candidate" "$5/base" || exit 2
out=$(abspath "$5")
here=$(abspath "$(dirname "$0")")
: "${LIBGLASS:?set LIBGLASS to the host's LibGlass pin}"
: "${WOWTESTKIT:?set WOWTESTKIT to the host's kit pin}"
# Absolute before anything reads them: the report records these checkouts and
# the tests run from the host's root, so a relative path would name one
# checkout here and load another (or none) there (#109 review).
p=$(abspath "$LIBGLASS") || { echo "no LibGlass checkout at $LIBGLASS" >&2; exit 2; }
LIBGLASS=$p
p=$(abspath "$WOWTESTKIT") || { echo "no WowTestKit checkout at $WOWTESTKIT" >&2; exit 2; }
WOWTESTKIT=$p
export LIBGLASS WOWTESTKIT

toc="$host/$name.toc"
[ -f "$toc" ] || { echo "$name: no $name.toc in $host" >&2; exit 2; }

rev() { git -C "$1" rev-parse HEAD 2>/dev/null || echo "?"; }
kitbuild=$(sed -n 's/^[[:space:]]*build[[:space:]]*=[[:space:]]*\([0-9]*\).*/\1/p' "$host/tests/kit.pin" | tail -n 1)
{
    echo "### $name"
    echo
    echo "| | revision |"
    echo "|---|---|"
    echo "| host | \`$(rev "$host")\` |"
    echo "| candidate library | \`$(rev "$cand")\`${HEAD_SHA:+ (PR head \`$HEAD_SHA\`)} |"
    echo "| base library | \`$(rev "$base")\` |"
    echo "| LibGlass (host pin) | $(git -C "$LIBGLASS" describe --tags --always 2>/dev/null) \`$(rev "$LIBGLASS")\` |"
    echo "| WowTestKit (host pin) | \`$(rev "$WOWTESTKIT")\`, build ${kitbuild:-?} |"
    echo
} > "$out/report.md"

# The host's own Lua, as its CI checks it: every file its TOC loads.
syntax_ok=1
while IFS= read -r file; do
    file=${file//\\//}
    if ! (cd "$host" && "$LUAC" -p "$file") >> "$out/syntax.log" 2>&1; then syntax_ok=0; fi
done < <(tr -d '\r' < "$toc" | grep -v '^[[:space:]]*#' | grep -E '\.lua[[:space:]]*$' | sed 's/[[:space:]]*$//')
if [ $syntax_ok -ne 1 ]; then
    { echo "**Infrastructure error:** the host's own Lua does not compile:"; echo '```'; cat "$out/syntax.log"; echo '```'; } >> "$out/report.md"
    cat "$out/report.md"
    exit 1
fi

run_side() {
    local lib=$1 dir=$2
    : > "$dir/files.txt"
    local f b
    for f in $(cd "$host" && ls tests/test_*.lua 2>/dev/null | LC_ALL=C sort); do
        b=$(basename "$f")
        echo "$b" >> "$dir/files.txt"
        (cd "$host" && LIBGROUPBUFFS="$lib" FOREVERPROBE_OPTIONAL=1 timeout 600 "$LUA" "$f") > "$dir/$b.out" 2>&1
        echo $? > "$dir/$b.exit"
    done
}
run_side "$cand" "$out/candidate"
run_side "$base" "$out/base"

"$LUA" "$here/hosts_compare.lua" "$out/candidate" "$out/base" "$cand" "$base" >> "$out/report.md"
status=$?
cat "$out/report.md"
exit $status
