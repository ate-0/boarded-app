#!/usr/bin/env bash
# Stops a release whose text is still an older version's (0.6.3 went out with
# the text of 0.5.0): the first line of release-notes.md must name the version.
#   bash packaging/check-release-notes.sh 0.7.0
set -euo pipefail
notes="$(dirname "$0")/release-notes.md"
if ! head -n 1 "$notes" | grep -qwF -- "$1"; then
  echo "::error::packaging/release-notes.md is not the text for $1. Its first line is: $(head -n 1 "$notes" | cut -c 1-80)"
  exit 1
fi
