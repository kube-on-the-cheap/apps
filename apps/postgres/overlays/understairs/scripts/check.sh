#!/bin/sh
# Alerts when last night's backup left no fresh success marker. This also
# catches jobs that never started, for example because the NAS was down.
set -u

if [ -n "$(rclone lsf "$OFFSITE" --files-only --include /last-success --max-age "$MAX_AGE" --use-server-modtime)" ]; then
  echo "backup is fresh"
  exit 0
fi

echo "no successful backup in the last $MAX_AGE"
wget -q -O /dev/null \
  --header "Authorization: Bearer $NTFY_TOKEN" \
  --header "Title: Postgres backup failed on understairs" \
  --header "Priority: high" \
  --post-data "No complete backup in the last $MAX_AGE. See job postgres-backup in namespace databases." \
  "$NTFY_URL"
exit 1
