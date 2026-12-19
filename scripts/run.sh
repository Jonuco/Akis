#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ -d dist/Akis.app ]] || ./scripts/build.sh
if [[ -n ${1:-${IMAGE:-}} ]]; then
  PHOTO=${1:-$IMAGE}
  [[ "$PHOTO" = /* ]] || PHOTO="$PWD/$PHOTO"
  open -a "$PWD/dist/Akis.app" "$PHOTO"
else
  open "$PWD/dist/Akis.app"
fi
