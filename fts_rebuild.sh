#!/usr/bin/env bash
set -euo pipefail

DB="${JEW_DB:-teachings.db}"
FTS_TABLE="all_texts_fts"

command -v sqlite3 >/dev/null 2>&1 || {
  echo "sqlite3 is required" >&2
  exit 1
}

if [[ ! -f "$DB" ]]; then
  echo "Database not found: $DB" >&2
  exit 1
fi

echo "Rebuilding FTS5 index in $DB ..."

tables=$(sqlite3 "$DB" "
SELECT name FROM sqlite_master
WHERE type='table'
  AND name NOT LIKE 'sqlite_%'
  AND name NOT LIKE '${FTS_TABLE}%';
" | while IFS= read -r table; do
  count=$(sqlite3 "$DB" "SELECT COUNT(*) FROM \"$table\";" 2>/dev/null || echo 0)
  if [[ "$count" -gt 0 ]]; then
    printf '%s\n' "$table"
  fi
done)

sqlite3 "$DB" <<SQL
DROP TABLE IF EXISTS $FTS_TABLE;
CREATE VIRTUAL TABLE $FTS_TABLE
USING fts5(table_name, doc_id UNINDEXED, text, tokenize='porter');
SQL

indexed_tables=0
while IFS= read -r table; do
  [[ -z "$table" ]] && continue
  echo "Adding table: $table"
  if sqlite3 "$DB" "
    INSERT INTO $FTS_TABLE (table_name, doc_id, text)
    SELECT '$table', id, text FROM \"$table\";
  " 2>/dev/null; then
    indexed_tables=$((indexed_tables + 1))
  else
    echo "Skipped $table (missing id/text columns)"
  fi
done <<< "$tables"

count=$(sqlite3 "$DB" "SELECT COUNT(*) FROM $FTS_TABLE;")
echo "Done. Indexed $count entries from $indexed_tables tables."
