#!/usr/bin/env bash
# Runs jactionlint at a pinned version on the workflows of this repository.
# The release archive is checked against the sha256 sums below, which come from
# jactionlint_2.7.2_checksums.txt of the release (whose archives carry a GitHub
# artifact attestation from jdx/jactionlint at refs/tags/v2.7.2).
# Usage: scripts/jactionlint.sh [jactionlint arguments...]
set -euo pipefail

VERSION="2.7.2"
REPO="jdx/arbitre" # formerly jdx/jactionlint; v2 keeps the jactionlint name

case "$(uname -s)-$(uname -m)" in
  Linux-x86_64) PLATFORM="linux_amd64"; SHA256="6b5a37621126f35ff232f1f05fe1967e737e54365f1e76dd57a6016df1dd55fa" ;;
  Linux-aarch64 | Linux-arm64) PLATFORM="linux_arm64"; SHA256="f12a21e1cee09c399eb74be4f949c046efe8a4662af872e2ef95e432611eaf0f" ;;
  Darwin-x86_64) PLATFORM="darwin_amd64"; SHA256="2e9052986882cdb738c82835ad55ae1f960099efc8c455d8bb659e6a53565742" ;;
  Darwin-arm64) PLATFORM="darwin_arm64"; SHA256="f7bc3de68558806d455a986b453a5c8a00181320199aff81e1888b2baddb6f08" ;;
  *) echo "jactionlint.sh: unsupported platform $(uname -s)-$(uname -m)" >&2; exit 2 ;;
esac

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIR="$ROOT/.cache/jactionlint/$VERSION-$PLATFORM"
BIN="$DIR/jactionlint"

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

if [ ! -x "$BIN" ]; then
  ARCHIVE="jactionlint_${VERSION}_${PLATFORM}.tar.gz"
  TMP="$(mktemp -d)"
  trap 'rm -rf "$TMP"' EXIT
  curl -fsSL --proto '=https' --tlsv1.2 --retry 3 -o "$TMP/$ARCHIVE" \
    "https://github.com/$REPO/releases/download/v$VERSION/$ARCHIVE"
  ACTUAL="$(sha256 "$TMP/$ARCHIVE")"
  if [ "$ACTUAL" != "$SHA256" ]; then
    echo "jactionlint.sh: checksum mismatch for $ARCHIVE: expected $SHA256, got $ACTUAL" >&2
    exit 2
  fi
  mkdir -p "$DIR"
  tar -xzf "$TMP/$ARCHIVE" -C "$TMP" jactionlint
  mv "$TMP/jactionlint" "$BIN"
  chmod +x "$BIN"
fi

cd "$ROOT"
exec "$BIN" "$@"
