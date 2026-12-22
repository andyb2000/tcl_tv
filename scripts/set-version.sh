#!/usr/bin/env bash
# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Set the project version everywhere: VERSION, and the "tcl_tv vX.Y.Z" token in every tracked script and document header/footer.
# Usage: scripts/set-version.sh <new-version>     e.g. scripts/set-version.sh 0.2.0
# Then review with `git diff` and commit.
set -euo pipefail

new="${1:?usage: scripts/set-version.sh <MAJOR.MINOR.PATCH>}"
[[ "$new" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Version must be MAJOR.MINOR.PATCH, got '$new'" >&2; exit 1; }

cd "$(dirname "$0")/.."
old=$(cat VERSION)
printf '%s\n' "$new" > VERSION
git grep -l -z -E 'tcl_tv v[0-9]+\.[0-9]+\.[0-9]+' -- . ':!VERSION' \
  | xargs -0 -r sed -i -E "s/tcl_tv v[0-9]+\.[0-9]+\.[0-9]+/tcl_tv v$new/g"
echo "Version $old -> $new. Files still on another version (should be none):"
git grep -n -E 'tcl_tv v[0-9]+\.[0-9]+\.[0-9]+' -- . ':!VERSION' | grep -v -F "tcl_tv v$new" || echo "  none"
