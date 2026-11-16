#!/usr/bin/env bash
# Jibri finalize hook: called with the recording directory once a recording stops.
# Uploads it to Tigris and removes the local copy on success.
# Needs AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, AWS_ENDPOINT_URL_S3, BUCKET_NAME (fly secrets).
set -euo pipefail

RECORDING_DIR="${1:?usage: $0 <recording dir>}"
LOG=/storage/logs/finalize.log
mkdir -p "$(dirname "$LOG")"
exec >>"$LOG" 2>&1

export RCLONE_CONFIG_TIGRIS_TYPE=s3
export RCLONE_CONFIG_TIGRIS_PROVIDER=Other
export RCLONE_CONFIG_TIGRIS_ENV_AUTH=true
export RCLONE_CONFIG_TIGRIS_ENDPOINT="${AWS_ENDPOINT_URL_S3:-https://fly.storage.tigris.dev}"
export RCLONE_CONFIG_TIGRIS_REGION="${AWS_REGION:-auto}"
export RCLONE_CONFIG_TIGRIS_NO_CHECK_BUCKET=true

DEST="tigris:${BUCKET_NAME:?BUCKET_NAME not set}/recordings/$(basename "$RECORDING_DIR")"

echo "$(date -Is) uploading $RECORDING_DIR -> $DEST"
if rclone copy --retries 5 "$RECORDING_DIR" "$DEST"; then
    echo "$(date -Is) upload ok, removing $RECORDING_DIR"
    rm -rf -- "$RECORDING_DIR"
else
    echo "$(date -Is) upload FAILED, keeping $RECORDING_DIR"
    exit 1
fi
