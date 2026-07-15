#!/usr/bin/env bash
# macOS toolchain installer for the cyclic-playback demo.
#
# Installs: ffmpeg, coreutils (gtimeout/gtruncate), libiio v0.26 (iio_info /
# iio_attr / iio_writedev), and hacktv — all via Homebrew + source builds.
#
# On macOS the ADALM-PLUTO enumerates as a USB-ethernet gadget, so libiio talks
# to it over ip:192.168.2.1 directly — no usbipd-win/WSL passthrough needed.
# The scripts default PLUTO_URI to ip:192.168.2.1 on Darwin automatically.
#
# Idempotent: re-running is safe; already-installed pieces are skipped.
#
# Requires: Homebrew (https://brew.sh). Apple Silicon or Intel.

set -euo pipefail

LIBIIO_VER="v0.26"
LIBIIO_SRC="${LIBIIO_SRC_DIR:-$HOME/src/libiio}"
HACKTV_SRC="${HACKTV_SRC_DIR:-$HOME/src/hacktv}"

command -v brew >/dev/null || { echo "Homebrew not found. Install it from https://brew.sh first." >&2; exit 1; }
BREW_PREFIX=$(brew --prefix)

echo "=== [1/4] brew install deps ==="
# ffmpeg: hacktv links its libav* + provides the ffmpeg CLI for trimming.
# hackrf: libhackrf so hacktv builds real-time HackRF TX support (+ hackrf_info).
# coreutils: gtimeout / gtruncate (scripts resolve these automatically).
# cmake/libusb/libxml2/pkg-config: to build libiio (optional Pluto path).
brew install ffmpeg hackrf coreutils cmake libusb libxml2 pkg-config

# hackrf pkgconfig MUST be visible when hacktv builds, or it links without
# HackRF support and `-o hackrf` won't exist.
export PKG_CONFIG_PATH="$(brew --prefix libxml2)/lib/pkgconfig:$BREW_PREFIX/lib/pkgconfig:$(brew --prefix ffmpeg)/lib/pkgconfig:$(brew --prefix hackrf)/lib/pkgconfig"

echo "=== [2/4] build + install libiio $LIBIIO_VER ==="
if [[ ! -d "$LIBIIO_SRC/.git" ]]; then
    mkdir -p "$(dirname "$LIBIIO_SRC")"
    git clone --depth 1 --branch "$LIBIIO_VER" https://github.com/analogdevicesinc/libiio.git "$LIBIIO_SRC"
fi
mkdir -p "$LIBIIO_SRC/build"
# OSX_FRAMEWORK/OSX_PACKAGE default ON, which makes `make install` a no-op (it
# only builds a .pkg). Turn both OFF for a normal Unix install into the prefix.
cmake -S "$LIBIIO_SRC" -B "$LIBIIO_SRC/build" \
    -DCMAKE_INSTALL_PREFIX="$BREW_PREFIX" \
    -DOSX_FRAMEWORK=OFF -DOSX_PACKAGE=OFF \
    -DWITH_TESTS=ON -DWITH_USB_BACKEND=ON -DWITH_NETWORK_BACKEND=ON \
    -DWITH_LOCAL_BACKEND=OFF -DWITH_SERIAL_BACKEND=OFF \
    -DHAVE_DNS_SD=OFF -DWITH_DOC=OFF -DWITH_IIOD=OFF
cmake --build "$LIBIIO_SRC/build" -j"$(sysctl -n hw.ncpu)"
cmake --install "$LIBIIO_SRC/build"

# The installed utils reference @rpath/libiio.0.dylib but ship without a usable
# LC_RPATH; point them at the install lib dir so they load the dylib.
for b in iio_info iio_attr iio_writedev iio_readdev iio_reg iio_genxml iio_stresstest; do
    if [[ -f "$BREW_PREFIX/bin/$b" ]]; then
        install_name_tool -add_rpath "$BREW_PREFIX/lib" "$BREW_PREFIX/bin/$b" 2>/dev/null || true
    fi
done

echo "=== [3/4] build + install hacktv ==="
if [[ ! -d "$HACKTV_SRC/.git" ]]; then
    mkdir -p "$(dirname "$HACKTV_SRC")"
    git clone --depth 1 https://codeberg.org/fsphil/hacktv.git "$HACKTV_SRC"
fi
# Clean first: an incremental build won't re-link in HackRF support if hacktv
# was previously built without libhackrf on the pkg-config path.
make -C "$HACKTV_SRC/src" clean >/dev/null 2>&1 || true
make -C "$HACKTV_SRC/src" -j"$(sysctl -n hw.ncpu)"
cp "$HACKTV_SRC/src/hacktv" "$BREW_PREFIX/bin/hacktv"

echo "=== [4/4] sanity check ==="
hash -r
FAIL=0
for t in ffmpeg hacktv hackrf_info iio_info iio_attr iio_writedev; do
    if command -v "$t" >/dev/null; then
        printf "  ok   %-14s %s\n" "$t" "$(command -v "$t")"
    else
        printf "  MISS %-14s\n" "$t"; FAIL=1
    fi
done
# hacktv must have HackRF output compiled in (the whole point on this host):
if hacktv --help 2>&1 | grep -q 'output hackrf'; then
    echo "  ok   hacktv has HackRF (-o hackrf) support"
else
    echo "  MISS hacktv built WITHOUT HackRF support — is 'hackrf' installed? re-run this script"; FAIL=1
fi
# gtimeout/gtruncate resolution used by the render scripts:
command -v timeout gtimeout >/dev/null 2>&1 || true
iio_info --version >/dev/null 2>&1 || { echo "  iio_info failed to run (dylib/rpath issue)"; FAIL=1; }

if (( FAIL )); then
    echo; echo "Setup incomplete — see MISS lines above." >&2; exit 1
fi

cat <<EOF

All set.

HackRF (recommended — real-time, any-length video):
    hackrf_info                                # confirm the board is seen
    ./demo-hackrf.sh                           # bars, or media/channel/*.mp4
    scripts/tx-hackrf.sh <video.mp4>           # loop one video

Pluto (optional — cyclic ≤2 s clips, appears as ip:192.168.2.1 on macOS):
    ./demo.sh

Tune the Sony Watchman FDL-22 to UHF channel 14 (471.25 MHz).
EOF
