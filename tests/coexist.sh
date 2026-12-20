#!/usr/bin/env bash
# tests/coexist.sh - Buffy and one standalone in one mock client, in both load
# orders (#107, PR B), then the standalone alone for its vendor visit (#149).
# The scenario is tests/coexist.lua.
#
#   bash tests/coexist.sh <name> <host-dir> <buffy-dir> <candidate-lib> <out-dir>
#
# <host-dir> is the standalone (Priestly, Magely or Wildly) and <buffy-dir>
# Buffy, each checked out at its commit in tests/consumers.txt. LIBGLASS and
# WOWTESTKIT are the STANDALONE's own pins (its fetch_external.sh and
# fetch_kit.sh), BUFFY_LIBGLASS Buffy's LibGlass pin (default: LIBGLASS).
# The standalone keeps the library tag its .pkgmeta pins, read from this
# library's tests/fixtures; Buffy carries the candidate. Every path may be
# relative to the caller's directory.
#
# Each order runs in its own process from the standalone's root, so a failure
# in one never hides another. Raw output goes to
# <out-dir>/coexist-<order>.{out,exit}, the Markdown section to
# <out-dir>/coexist.md and stdout. Exits non-zero unless every order ends on
# "N passed, 0 failed" with exit status 0.
set -uo pipefail

if [ $# -ne 5 ]; then
    echo "usage: bash tests/coexist.sh <name> <host-dir> <buffy-dir> <candidate-lib> <out-dir>" >&2
    exit 2
fi
name=$1
LUA=${LUA:-lua5.1}
abspath() { (cd "$1" && { pwd -W 2>/dev/null || pwd; }); }
host=$(abspath "$2") || { echo "no host checkout at $2" >&2; exit 2; }
buffy=$(abspath "$3") || { echo "no Buffy checkout at $3" >&2; exit 2; }
cand=$(abspath "$4") || { echo "no candidate library at $4" >&2; exit 2; }
mkdir -p "$5" || exit 2
out=$(abspath "$5")
here=$(abspath "$(dirname "$0")")
: "${LIBGLASS:?set LIBGLASS to the standalone's LibGlass pin}"
: "${WOWTESTKIT:?set WOWTESTKIT to the standalone's kit pin}"
p=$(abspath "$LIBGLASS") || { echo "no LibGlass checkout at $LIBGLASS" >&2; exit 2; }
LIBGLASS=$p
p=$(abspath "${BUFFY_LIBGLASS:-$LIBGLASS}") || { echo "no LibGlass checkout at $BUFFY_LIBGLASS" >&2; exit 2; }
BUFFY_LIBGLASS=$p
p=$(abspath "$WOWTESTKIT") || { echo "no WowTestKit checkout at $WOWTESTKIT" >&2; exit 2; }
WOWTESTKIT=$p
export LIBGLASS BUFFY_LIBGLASS WOWTESTKIT

# The standalone's library tag: the `tag:` of its Libs/LibGroupBuffs-1.0
# stanza only (its .pkgmeta pins LibGlass the same way).
old=$(tr -d '\r' < "$host/.pkgmeta" | awk '
    /^[[:space:]]*Libs\/LibGroupBuffs-1\.0:/ { f = 1; next }
    f && /^[[:space:]]*Libs\// { exit }
    f && /^[[:space:]]*tag:/ { print $2; exit }')
rev() { git -C "$1" rev-parse HEAD 2>/dev/null || echo "?"; }

{
    echo "#### Coexistence with Buffy"
    echo
    echo "One mock client: $name at \`$(rev "$host")\` keeping its .pkgmeta library tag \`${old:-?}\`,"
    echo "Buffy at \`$(rev "$buffy")\` carrying the candidate \`$(rev "$cand")\`."
    echo "\`standalone-only\` never loads Buffy, so it runs the standalone's own library copy."
    echo
} > "$out/coexist.md"

if [ -z "$old" ] || [ ! -f "$cand/tests/fixtures/LibGroupBuffs-$old.lua" ]; then
    {
        echo "**Infrastructure error:** no frozen release for $name's library tag \`${old:-none found}\`"
        echo "(tests/fixtures/LibGroupBuffs-${old:-?}.lua). Freeze it before bumping a host to it."
    } >> "$out/coexist.md"
    cat "$out/coexist.md"
    exit 1
fi

status=0
orders="standalone-first buffy-first standalone-only"
{ echo "| order | result |"; echo "|---|---|"; } >> "$out/coexist.md"
for order in $orders; do
    (cd "$host" && LIBGROUPBUFFS="$cand" BUFFY="$buffy" COEXIST_HOST="$name" COEXIST_ORDER="$order" \
        COEXIST_OLD="$old" timeout 600 "$LUA" "$here/coexist.lua") > "$out/coexist-$order.out" 2>&1
    code=$?
    echo $code > "$out/coexist-$order.exit"
    last=$(tr -d '\r' < "$out/coexist-$order.out" | awk 'NF { l = $0 } END { print l }')
    if [ $code -eq 0 ] && echo "$last" | grep -Eq ': [0-9]+ passed, 0 failed$'; then
        echo "| $order | ok: ${last##*: } |" >> "$out/coexist.md"
    else
        status=1
        echo "| $order | **FAIL** (exit $code) |" >> "$out/coexist.md"
    fi
done
for order in $orders; do
    if [ "$(cat "$out/coexist-$order.exit")" != 0 ]; then
        { echo; echo "<details><summary>$order output</summary>"; echo; echo '```';
          tr -d '\r' < "$out/coexist-$order.out" | grep -E 'FAIL:|lua.*:|traceback|^[[:space:]]' | head -60
          echo '```'; echo "</details>"; } >> "$out/coexist.md"
    fi
done
cat "$out/coexist.md"
exit $status
