#!/usr/bin/env bash
# Vendors the Ethiopic fonts into assets/fonts/ (if missing) and verifies their
# SHA-256 checksums so builds never silently ship tofu-prone fallbacks.
set -euo pipefail
cd "$(dirname "$0")/../assets/fonts"

NOTO_BASE="https://raw.githubusercontent.com/notofonts/notofonts.github.io/main/fonts/NotoSansEthiopic/hinted/ttf"
ABYSSINICA_ZIP="https://github.com/silnrsi/font-abyssinica/releases/download/v2.300/AbyssinicaSIL-2.300.zip"

for weight in Regular Bold; do
  f="NotoSansEthiopic-${weight}.ttf"
  [[ -f "$f" ]] || curl -fsSL -o "$f" "${NOTO_BASE}/${f}"
done
if [[ ! -f AbyssinicaSIL-Regular.ttf ]]; then
  tmp="$(mktemp -d)"
  curl -fsSL -o "$tmp/a.zip" "$ABYSSINICA_ZIP"
  unzip -q -j "$tmp/a.zip" '*/AbyssinicaSIL-Regular.ttf' -d .
  rm -rf "$tmp"
fi
sha256sum -c SHA256SUMS
