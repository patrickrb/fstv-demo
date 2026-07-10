#!/usr/bin/env bash
# One command to run the demo on a HackRF One. From the repo root:
#
#   ./demo-hackrf.sh
#
# What it does:
#   1. Verifies hacktv + a connected HackRF.
#   2. If media/channel/ has video files, streams them in a loop; otherwise
#      transmits colour bars.
#   3. Real-time NTSC-M on US UHF ch 14 (471.25 MHz) — tune the Watchman.
#
# Optional gain override:  ./demo-hackrf.sh 30    (HackRF VGA gain, 0-47 dB)
# Ctrl-C to stop.

set -euo pipefail
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$SCRIPT_DIR"

GAIN=${1:-20}

cat <<'EOF'
────────────────────────────────────────────────────────────────
  fstv-bsides-demo (HackRF)  ·  NTSC-M on US UHF ch 14 (471.25 MHz)
  Tune your Sony Watchman FDL-22 now.    Ctrl-C to stop.
────────────────────────────────────────────────────────────────
EOF

# Collect any videos dropped into media/channel (real-time, so any length).
shopt -s nullglob
CLIPS=(media/channel/*.mp4 media/channel/*.mkv media/channel/*.mov media/channel/*.ts media/channel/*.m4v)

if (( ${#CLIPS[@]} > 0 )); then
    echo "[channel] ${#CLIPS[@]} video(s) in media/channel — streaming on loop"
    exec scripts/tx-hackrf.sh "${CLIPS[@]}" --gain "$GAIN"
else
    echo "[channel] no videos in media/channel — transmitting colour bars"
    echo "[tip]     drop any .mp4 into media/channel/ and re-run to play it"
    exec scripts/tx-hackrf.sh bars --gain "$GAIN"
fi
