#!/usr/bin/env bash
# Restore the official Mantle mainnet reth snapshot into ./data/mainnet-reth.
#
# Stops on any failure (download, checksum, extraction). Extracts into a temporary
# directory next to the target and only moves it into place after extraction succeeds,
# then writes ./data/mainnet-reth/.snapshot-restored. docker-compose-mainnet-reth.yml
# refuses to start op-reth until that marker exists.
#
# Usage (from the repository root):
#   ./mainnet/restore-reth-snapshot.sh            # latest snapshot (current-reth.info)
#   SNAPSHOT_DATE=20261129 ./mainnet/restore-reth-snapshot.sh
# Requires: curl, shasum (or sha256sum), tar, zstd. aria2c is used when available.
set -euo pipefail

BASE_URL="${BASE_URL:-https://s3.ap-southeast-1.amazonaws.com/snapshot.mantle.xyz}"
DATA_DIR="${DATA_DIR:-./data/mainnet-reth}"
WORK_DIR="${WORK_DIR:-./data}"
MARKER="${DATA_DIR}/.snapshot-restored"

die() { echo "ERROR: $*" >&2; exit 1; }

if [ -f "$MARKER" ]; then
  echo "Snapshot already restored ($(cat "$MARKER")). Delete ${DATA_DIR} to restore again."
  exit 0
fi
if [ -d "$DATA_DIR" ] && [ -n "$(ls -A "$DATA_DIR" 2>/dev/null)" ]; then
  die "${DATA_DIR} is not empty but has no ${MARKER##*/} marker (a previous restore did not finish). Remove it and run again."
fi

for c in curl tar zstd; do command -v "$c" >/dev/null || die "missing required command: $c"; done
if command -v sha256sum >/dev/null; then SHA256="sha256sum"; else SHA256="shasum -a 256"; fi

DATE="${SNAPSHOT_DATE:-$(curl -fsSL "${BASE_URL}/current-reth.info" | tr -d '[:space:]')}"
[[ "$DATE" =~ ^[0-9]{8}$ ]] || die "unexpected snapshot date: '${DATE}'"
TARBALL="${DATE}-mainnet-reth.tar.zst"
mkdir -p "$WORK_DIR"
TARBALL_PATH="${WORK_DIR}/${TARBALL}"

echo "==> Downloading ${TARBALL}"
if command -v aria2c >/dev/null; then
  aria2c -x 16 -s 16 -k 100M -c -d "$WORK_DIR" -o "$TARBALL" "${BASE_URL}/${TARBALL}"
else
  curl -fL --retry 5 -C - -o "$TARBALL_PATH" "${BASE_URL}/${TARBALL}"
fi

echo "==> Verifying SHA-256"
EXPECTED="$(curl -fsSL "${BASE_URL}/${TARBALL}.sha256sum" | awk '{print $1}')"
[[ "$EXPECTED" =~ ^[0-9a-f]{64}$ ]] || die "could not fetch a valid checksum for ${TARBALL}"
ACTUAL="$($SHA256 "$TARBALL_PATH" | awk '{print $1}')"
[ "$ACTUAL" = "$EXPECTED" ] || die "checksum mismatch for ${TARBALL}: expected ${EXPECTED}, got ${ACTUAL}. Delete the file and download again."
echo "    OK ${ACTUAL}"

echo "==> Extracting (this takes a while)"
TMP_DIR="$(mktemp -d "${WORK_DIR}/.mainnet-reth.restore.XXXXXX")"
trap 'echo "Extraction did not finish; partial data left in ${TMP_DIR}" >&2' ERR
tar --use-compress-program=unzstd -xf "$TARBALL_PATH" -C "$TMP_DIR"
[ -d "${TMP_DIR}/db" ] || die "archive did not contain a db/ directory"
trap - ERR

mkdir -p "$(dirname "$DATA_DIR")"
rmdir "$DATA_DIR" 2>/dev/null || true
mv "$TMP_DIR" "$DATA_DIR"
echo "${DATE} sha256:${ACTUAL} restored $(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$MARKER"
echo "==> Done: ${DATA_DIR} (marker ${MARKER})"
echo "    You can now delete ${TARBALL_PATH} to free space."
