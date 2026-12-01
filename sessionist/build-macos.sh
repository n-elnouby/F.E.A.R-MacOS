#!/usr/bin/env bash
# Mac build run by Sessionist's Recomp Hub (and usable by hand). Run from anywhere.
# Sets up what tools/package.sh needs, then builds it:
#   Homebrew llvm, lld, sdl3, uv; uv's standalone CPython 3.12; capstone and pefile in port/.pydeps;
#   the official LDC compiler in port/third_party/ldc (pinned, checksum verified).
# Output: port/dist/FEAR Native.app (no game files: it converts your own copy on first launch).
set -euo pipefail
cd "$(dirname "$0")/../port"

LDC_VERSION=1.43.0
LDC_SHA256=5e332349c784d4e0b1c4622284803880f89d97ef1ef97c6b25aa4d6b094c5fed
CAPSTONE=5.0.9
PEFILE=2024.8.26

command -v brew >/dev/null || { echo "[RED] Homebrew is needed: https://brew.sh"; exit 1; }
for f in llvm lld sdl3 uv; do
  brew list --formula "$f" >/dev/null 2>&1 || brew install "$f"
done

# tools/make_toolchain.sh bundles libLLVM.23.1: Homebrew's LLVM must be 23.1.x.
llvm_version=$(brew list --versions llvm | awk '{print $2}')
case "$llvm_version" in
  23.1.*) ;;
  *) echo "[RED] The build expects Homebrew LLVM 23.1.x (found $llvm_version)."; exit 1 ;;
esac

# Standalone CPython 3.12 (bundled into the app's converter by make_toolchain.sh)
if ! ls -d "$HOME"/.local/share/uv/python/cpython-3.12.*-macos-aarch64-none >/dev/null 2>&1; then
  uv python install 3.12
fi
PY="$(ls -d "$HOME"/.local/share/uv/python/cpython-3.12.*-macos-aarch64-none | sort | tail -1)/bin/python3"

# Python packages for the converter, at the versions tools/package.sh copies
if [ ! -d ".pydeps/capstone-$CAPSTONE.dist-info" ] || [ ! -d ".pydeps/pefile-$PEFILE.dist-info" ]; then
  rm -rf .pydeps
  uv pip install --quiet --python "$PY" --target .pydeps "capstone==$CAPSTONE" "pefile==$PEFILE"
fi

# LDC (builds llasm)
if [ ! -x third_party/ldc/bin/ldc2 ] || ! third_party/ldc/bin/ldc2 --version 2>/dev/null | grep -q "$LDC_VERSION"; then
  tmp=$(mktemp -d)
  curl -fsSL -o "$tmp/ldc.tar.xz" \
    "https://github.com/ldc-developers/ldc/releases/download/v$LDC_VERSION/ldc2-$LDC_VERSION-osx-arm64.tar.xz"
  echo "$LDC_SHA256  $tmp/ldc.tar.xz" | shasum -a 256 -c - >/dev/null \
    || { echo "[RED] The LDC download doesn't match its checksum."; rm -rf "$tmp"; exit 1; }
  tar -xf "$tmp/ldc.tar.xz" -C "$tmp"
  rm -rf third_party/ldc
  mv "$tmp/ldc2-$LDC_VERSION-osx-arm64" third_party/ldc
  rm -rf "$tmp"
  xattr -dr com.apple.quarantine third_party/ldc 2>/dev/null || true
fi

tools/package.sh
