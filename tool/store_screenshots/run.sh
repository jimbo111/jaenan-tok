#!/bin/bash
# Regenerates the whole App Store set from the current tree: raw captures,
# composed frames, zips and the gallery. Arguments go to compose.py.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
"$here/capture.sh"
"$here/compose.py" "$@"
