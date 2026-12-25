#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
verify() {
  node Scripts/check-localization.js "$@"
  node --test Tests/localization-check-test.js
}
case "${1:-}" in
  "") verify ;;
  --extract)
    ./Scripts/sync-strings.sh --check
    node --test Tests/localization-check-test.js
    ;;
  --help)
    echo 'Usage: ./Scripts/check-localization.sh [--extract]'
    echo 'Default: shipped catalogs, all languages, dynamic titles and rendering checks. --extract: also build and compare Xcode extraction.'
    ;;
  *) echo 'Unknown option; use --help.' >&2; exit 2 ;;
esac
