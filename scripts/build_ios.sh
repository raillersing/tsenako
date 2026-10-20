#!/usr/bin/env bash
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "La compilation iOS nécessite macOS et Xcode. Aucun IPA n'a été produit." >&2
  exit 1
fi

TASK_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$TASK_ROOT"
command -v flutter >/dev/null || { echo "Installez Flutter et ajoutez-le au PATH." >&2; exit 1; }
command -v xcodebuild >/dev/null || { echo "Installez Xcode." >&2; exit 1; }
xcodebuild -version
flutter pub get

case "${1:-simulator}" in
  simulator) flutter build ios --simulator --debug ;;
  device) flutter build ios --release --no-codesign ;;
  ipa) flutter build ipa --release ;;
  *) echo "Usage : $0 [simulator|device|ipa]" >&2; exit 2 ;;
esac
