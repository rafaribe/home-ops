#!/bin/sh
set -eu
set -o pipefail

if ! grep -Fxq docmost "$POSTGRES_DB_FILE"; then
    exec /backup.sh
fi

# Keep the normal rotation independent of Docmost's damaged pg_trgm catalog.
grep -Fxv docmost "$POSTGRES_DB_FILE" > /config/regular
POSTGRES_DB_FILE=/config/regular /backup.sh

export PGHOST="$POSTGRES_HOST" PGPORT="$POSTGRES_PORT" PGUSER="$POSTGRES_USER"
export PGPASSWORD="$POSTGRES_PASSWORD" PGDATABASE=docmost
umask 077
dir=/backups/docmost-recovery
mkdir -p "$dir"
tmp=$(mktemp "$dir/.partial.XXXXXX")
trap 'rm -f "$tmp"' EXIT

# Table selection skips broken extension objects. Supply application functions
# before triggers, deferring validation until their tables exist.
cat > /config/preamble.sql <<'SQL'
CREATE EXTENSION IF NOT EXISTS unaccent WITH SCHEMA public;
CREATE EXTENSION IF NOT EXISTS pg_trgm WITH SCHEMA public;
SET check_function_bodies = false;
SQL
psql -XAt -v ON_ERROR_STOP=1 >> /config/preamble.sql <<'SQL'
SELECT pg_get_functiondef(p.oid) || ';'
FROM pg_proc p
WHERE pronamespace = 'public'::regnamespace
  AND prokind IN ('f', 'p')
  AND NOT EXISTS (
    SELECT FROM pg_depend WHERE classid = 'pg_proc'::regclass
      AND objid = p.oid AND deptype = 'e'
  )
ORDER BY p.oid;
SQL
pg_dump --table='public.*' --blobs | cat /config/preamble.sql - | gzip -9 > "$tmp"
gzip -t "$tmp"
mv "$tmp" "$dir/docmost-$(date -u +%F).sql.gz"
find "$dir" -name 'docmost-????-??-??.sql.gz' -type f -mtime +30 -delete
echo "Docmost recovery export complete. pg_trgm catalog repair still required."
