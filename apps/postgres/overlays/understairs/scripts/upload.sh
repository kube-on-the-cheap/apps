#!/bin/sh
# Copies the dumps to the NAS, then offsite. Old dumps are pruned, and the
# success marker written, only when every step of the night worked.
set -u

[ -e "$WORK_DIR/failed" ] && failed=1 || failed=0

rclone copy "$WORK_DIR/dumps" "$NAS_DIR" || failed=1
rclone copy "$WORK_DIR/dumps" "$OFFSITE" --transfers 1 --bwlimit "$BWLIMIT" || failed=1

if [ "$failed" -ne 0 ]; then
  echo "backup incomplete: nothing pruned, no success marker"
  exit 1
fi

for dest in "$NAS_DIR" "$OFFSITE"; do
  for rule in $RETENTION; do
    rclone delete "$dest/${rule%%:*}" --min-age "${rule##*:}" --use-server-modtime || exit 1
  done
done

date -u | rclone rcat "$OFFSITE/last-success" || exit 1
echo "backup complete"
