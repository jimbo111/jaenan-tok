#!/bin/bash
# Regenerates the whole App Store set from the current tree: raw captures
# and recordings, composed frames, preview videos, zips, galleries and
# README.txt. Arguments go to compose.py.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
"$here/capture.sh"
"$here/compose.py" "$@"
"$here/preview.py"
