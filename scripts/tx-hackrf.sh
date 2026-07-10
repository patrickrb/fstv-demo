#!/usr/bin/env bash
# Real-time NTSC-M transmit to a HackRF One on US UHF channel 14
# (visual carrier 471.25 MHz). Unlike the Pluto cyclic path, the HackRF streams
# live over USB — hacktv decodes the video with ffmpeg and modulates NTSC-M VSB
# straight to the radio. No IQ pre-render, no DDR loop cap, full-length video.
#
# Usage:
#   tx-hackrf.sh [input ...] [--gain N] [--amp]
#
#   input   One or more video files (mp4/mkv/…) played in sequence and looped
#           forever. Omit (or pass "bars") to transmit colour bars.
#   --gain  HackRF TX VGA/IF gain, 0-47 dB. Default: 20.
#   --amp   Enable the +~11 dB TX RF amplifier. OFF by default (keep power low).
#
# Examples:
#   tx-hackrf.sh                              # colour bars, gain 20
#   tx-hackrf.sh media/bbb-trailer.mp4        # loop one video
#   tx-hackrf.sh media/channel/*.mp4          # rotate a playlist, loop forever
#   tx-hackrf.sh clip.mp4 --gain 30 --amp     # more output
#
# Tune the Sony Watchman FDL-22 to UHF ch 14. Ctrl-C stops.

set -euo pipefail

LO=471250000        # NTSC-M visual carrier, US UHF ch 14
RATE=13500000       # exact NTSC-M pixel rate for hacktv (no timing warning); fits the 6 MHz VSB signal
MODE=m              # NTSC-M: 525-line, AM video, 4.5 MHz FM audio (complex/RF)

GAIN=20
AMP=""
INPUTS=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        --gain) GAIN=$2; shift 2 ;;
        --amp)  AMP="--amp"; shift ;;
        bars)   shift ;;                 # explicit request for the test pattern
        -*)     echo "Unknown option: $1" >&2; exit 1 ;;
        *)      INPUTS+=("$1"); shift ;;
    esac
done

command -v hacktv >/dev/null || { echo "Missing hacktv; run scripts/install-mac.sh (macOS) or scripts/install-linux.sh (Linux)" >&2; exit 1; }

# Default source: colour bars.
if (( ${#INPUTS[@]} == 0 )); then
    INPUTS=(test:colourbars)
    echo "[src] no input given — transmitting colour bars"
else
    for f in "${INPUTS[@]}"; do
        [[ "$f" == test:* || -f "$f" ]] || { echo "Input not found: $f" >&2; exit 1; }
    done
    echo "[src] ${#INPUTS[@]} input(s): ${INPUTS[*]}"
fi

# HackRF present? (checked last so filename errors surface even with no board attached)
if command -v hackrf_info >/dev/null && ! hackrf_info 2>/dev/null | grep -q 'Serial number'; then
    echo "ERROR: no HackRF detected. Plug it in (TX via ANT port) and check with: hackrf_info" >&2
    exit 1
fi

echo
echo "NTSC-M -> HackRF (real-time)"
printf "  freq=%d Hz  rate=%d sps  mode=%s  gain=%s dB  amp=%s\n" \
       "$LO" "$RATE" "$MODE" "$GAIN" "${AMP:-off}"
echo "  Tune Watchman to UHF ch 14 (471.25 MHz). Ctrl-C to stop."
echo

# -r repeats the whole input list forever (bars are already infinite).
exec hacktv -o hackrf -f "$LO" -m "$MODE" -s "$RATE" -g "$GAIN" $AMP -r "${INPUTS[@]}"
