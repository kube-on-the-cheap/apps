#!/bin/bash
# Dumps every application database of each cluster into $WORK_DIR. One failed
# database does not stop the others; $WORK_DIR/failed tells upload.sh.
set -uo pipefail

stamp=$(date -u +%Y-%m-%dT%H%MZ)

for cluster in $CLUSTERS; do
  export PGHOST="${cluster}${HOST_SUFFIX}"
  mkdir -p "$WORK_DIR/dumps/$cluster"

  if ! databases=$(psql -d postgres -Atc \
    "SELECT datname FROM pg_database WHERE NOT datistemplate AND datname NOT IN ('postgres', 'app') ORDER BY 1"); then
    echo "FAILED: cannot list databases on $cluster"
    touch "$WORK_DIR/failed"
    continue
  fi

  for db in $databases; do
    file="$WORK_DIR/dumps/$cluster/$db-$stamp.dump"
    if pg_dump -Fc -d "$db" -f "$file" && pg_restore --list "$file" >/dev/null; then
      echo "dumped $cluster/$db ($(stat -c %s "$file") bytes)"
    else
      echo "FAILED: $cluster/$db"
      rm -f "$file"
      touch "$WORK_DIR/failed"
    fi
  done
done
