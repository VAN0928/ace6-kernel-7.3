# v7.3.11 merged into the ACK (7.3.6). The reconciliation delta
# (patches/7.3.11/merge.patch) was written against the deterministic
# `git merge-tree -Xours` result and is verified by exact tree hashes, so any
# drift in git behaviour or upstream refs fails loudly instead of silently
# merging something else. The tree is the same base the OnePlus 13 7.3.11 port
# uses (02acd9f4); Ace6-specific changes live in patches/ace6/ and are applied
# afterwards by scripts/apply_ace6_patches.sh.
#
# Run from the repository root:  bash scripts/prepare_gki.sh
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD

ACK_MERGE=eeb97cbfb69f326d2a90a3de6db6b4c7a95b3bf7   # ACK android18-7.3-lts (7.3.6)
LINUX_STABLE=5e357b17c0c27529e0b1b9f1cf9abac3050b4d6f # v7.3.11 (stable)
ACK_MERGE_BASE=40e644b33189a8a592e6f3cb6518867a53099b29 # v7.3.6, ACK's second parent
EXPECT_AUTO=8b0543376f1b1620c24ce8e517b2318217ed0f92 # `merge-tree -Xours` before hand reconciliation
EXPECT_RECONCILED=e8f8d2117edbd421733d58027909afcc1d0cadce # merged tree, before icc.patch
EXPECT_TREE=02acd9f48d89ea3de6ece4e01214f010626d5622 # GKI base tree after the icc fix

GIT=${GIT:-git}
$GIT --version >/dev/null || { echo "prepare_gki: git is required" >&2; exit 1; }

mkdir -p src
if [ ! -d src/common/.git ]; then
    $GIT init -q -b ace6-7311 src/common
    $GIT -C src/common remote add origin https://android.googlesource.com/kernel/common
fi
cd src/common
test "$($GIT branch --show-current)" = ace6-7311 || {
    echo "prepare_gki: src/common is not on branch ace6-7311; use a clean checkout" >&2; exit 1; }
test -z "$($GIT status --porcelain)" || { echo "prepare_gki: src/common has local changes" >&2; exit 1; }

if ! $GIT rev-parse --verify -q HEAD >/dev/null; then
    # The ACK lts branch tip IS a merge of v7.3.6 into android18-7.3; the
    # second parent is on the v7.3.y stable lineage (v7.3.6).
    echo "prepare_gki: fetching ACK $ACK_MERGE and Linux $LINUX_STABLE (depth 2)..."
    $GIT fetch -q --depth=2 --no-tags origin \
        "$ACK_MERGE:refs/heads/ack-base" "$LINUX_STABLE:refs/heads/stable-tip"
    $GIT switch -q -c ace6-7311 ack-base
fi

test "$($GIT rev-parse HEAD)" = "$ACK_MERGE" || {
    echo "prepare_gki: HEAD is $($GIT rev-parse HEAD), expected ACK $ACK_MERGE" >&2; exit 1; }
test "$($GIT rev-parse "$ACK_MERGE^2")" = "$ACK_MERGE_BASE" || {
    echo "prepare_gki: ACK second parent is not v7.3.6 ($ACK_MERGE_BASE)" >&2; exit 1; }

# Deterministic merge. -Xours keeps ACK's side for conflicting hunks; the
# reviewed reconciliation patch (shared with OP13) replaces them one by one.
auto=$($GIT merge-tree --write-tree -Xours --merge-base="$ACK_MERGE_BASE" "$ACK_MERGE" "$LINUX_STABLE")
if [ "$auto" != "$EXPECT_AUTO" ]; then
    echo "prepare_gki: merge-tree result $auto != expected $EXPECT_AUTO" >&2; exit 1
fi
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
export GIT_INDEX_FILE="$temp/index"
$GIT read-tree "$auto"
$GIT apply --cached "$ROOT/patches/7.3.11/merge.patch"
result=$($GIT write-tree)
unset GIT_INDEX_FILE
if [ "$result" != "$EXPECT_RECONCILED" ]; then
    echo "prepare_gki: reconciled tree $result != expected $EXPECT_RECONCILED" >&2; exit 1
fi
export GIT_AUTHOR_DATE="$($GIT show -s --format=%cI "$LINUX_STABLE")"
export GIT_COMMITTER_DATE="$GIT_AUTHOR_DATE"
commit=$($GIT -c user.name=ace6-port -c user.email=ace6-port@localhost commit-tree "$result" \
    -p "$ACK_MERGE" -p "$LINUX_STABLE" \
    -m 'Merge Linux v7.3.11 into Android 18 ACK (ace6 7.3.11 base)')
$GIT merge --ff-only "$commit" --quiet

# Upstream interconnects fix for the writable debugfs client the ACK enables.
$GIT -c user.name=ace6-port -c user.email=ace6-port@localhost \
    am -q --committer-date-is-author-date "$ROOT/patches/7.3.11/icc.patch"
test "$($GIT rev-parse HEAD^{tree})" = "$EXPECT_TREE" || {
    echo "prepare_gki: final tree mismatch" >&2; exit 1; }
echo "prepare_gki: base ready: $($GIT show -s --format='%H %s' HEAD)"
