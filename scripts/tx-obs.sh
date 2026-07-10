#!/usr/bin/env bash
# Broadcast a LIVE OBS feed as NTSC-M on the HackRF (US UHF ch 14).
#
# Pipeline:  OBS --(MPEG-TS over local UDP)--> hacktv --(NTSC-M RF)--> HackRF
#
# hacktv reads its input through ffmpeg, so it can open a live UDP stream just
# like a file. This script starts hacktv listening on a local UDP port and
# transmitting whatever arrives. Start THIS first, then start OBS output.
#
# Usage: tx-obs.sh [--port N] [--gain N] [--amp]
#   --port  UDP port to listen on. Default: 1234.
#   --gain  HackRF TX VGA gain 0-47 dB. Default: 20.
#   --amp   Enable the TX RF amplifier. Off by default.
#
# ── OBS setup (Settings → Output, Output Mode: Advanced → "Recording" tab) ──
#   Type:               Custom Output (FFmpeg)
#   FFmpeg Output Type: Output to URL
#   File path or URL:   udp://127.0.0.1:1234?pkt_size=1316
#   Container Format:   mpegts
#   Video Encoder:      mpeg2video   (h264 also works)
#   Video Bitrate:      ~4000 Kbps
#   Keyframe interval:  30            (~1 s, so hacktv locks fast)
#   Audio Encoder:      mp2 (or aac)   Bitrate: 192
#   Rescale Output:     640x480  (or 720x480)
#   Settings → Video:   Output (Scaled) Resolution 640x480, FPS = 30000/1001 (29.97)
# Then click "Start Recording" to begin the UDP output. Ctrl-C here to stop.

set -euo pipefail

LO=471250000
RATE=13500000
MODE=m

PORT=1234
GAIN=20
AMP=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --port) PORT=$2; shift 2 ;;
        --gain) GAIN=$2; shift 2 ;;
        --amp)  AMP="--amp"; shift ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

command -v hacktv >/dev/null || { echo "Missing hacktv; run scripts/install-mac.sh" >&2; exit 1; }
if command -v hackrf_info >/dev/null && ! hackrf_info 2>/dev/null | grep -q 'Serial number'; then
    echo "ERROR: no HackRF detected. Plug it in and check with: hackrf_info" >&2
    exit 1
fi

# Receive-side buffering so a momentary OBS hiccup doesn't kill the stream.
INPUT="udp://127.0.0.1:${PORT}?fifo_size=1000000&overrun_nonfatal=1"

cat <<EOF
────────────────────────────────────────────────────────────────
  OBS → HackRF live  ·  NTSC-M on US UHF ch 14 (471.25 MHz)
────────────────────────────────────────────────────────────────
  Listening for OBS on udp://127.0.0.1:${PORT}
  In OBS: Custom Output (FFmpeg) → udp://127.0.0.1:${PORT}?pkt_size=1316
          mpegts / mpeg2video / 640x480 / 29.97 fps, then Start Recording.
  freq=${LO} Hz  rate=${RATE} sps  gain=${GAIN} dB  amp=${AMP:-off}
  Tune the Watchman to UHF ch 14. Ctrl-C to stop.
────────────────────────────────────────────────────────────────
EOF

# hacktv blocks until the first packets arrive, then transmits live.
exec hacktv -o hackrf -f "$LO" -m "$MODE" -s "$RATE" -g "$GAIN" $AMP "$INPUT"
