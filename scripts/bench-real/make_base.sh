#!/bin/sh
# Recreate base/ : the sqlparse tree at the base commit, without git history.
#
#   sh make_base.sh [DIR]          # clone the public repository and export it to DIR (base/)
#   sh make_base.sh --check [DIR]  # only compare an existing DIR with the manifest hash
#
# The export is `git archive` of the commit (no .git directory, so the
# future history is not visible). To hand it to an agent, make a fresh
# repository with one commit:
#   cp -R base work-repo && cd work-repo && git init -q && git add -A &&
#   git commit -qm "sqlparse 0.5.5"
set -eu

REPO_URL="https://github.com/andialbrecht/sqlparse.git"
BASE_SHA="0d240230939bfb3b751b504878b1c7df04a3cab3"   # tag 0.5.5
# sha256 of the sorted "sha256  path" list of every file in the export
MANIFEST_SHA256="287912ade7f461a714da614ac385b068d76a0363fd195b2f61a7326b10762cdf"

here=$(cd "$(dirname "$0")" && pwd)
check=
if [ "${1:-}" = "--check" ]; then check=1; shift; fi
out=${1:-$here/base}

manifest() {
    (cd "$out" && find . -type f | LC_ALL=C sort | while read -r f; do
        shasum -a 256 "$f"
    done) | shasum -a 256 | cut -d' ' -f1
}

if [ -z "$check" ]; then
    if [ -e "$out" ]; then
        echo "$out already exists; remove it first (or use --check)" >&2
        exit 1
    fi
    tmp=$(mktemp -d "${TMPDIR:-/tmp}/make_base.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    git clone -q "$REPO_URL" "$tmp/sqlparse"
    mkdir -p "$out"
    (cd "$tmp/sqlparse" && git archive --format=tar "$BASE_SHA") | tar -x -C "$out"
fi

got=$(manifest)
if [ "$got" = "$MANIFEST_SHA256" ]; then
    echo "$(basename "$out") matches the manifest ($got)"
else
    echo "$out does NOT match the manifest: got $got, want $MANIFEST_SHA256" >&2
    exit 1
fi
