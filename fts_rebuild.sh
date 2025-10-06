#!/usr/bin/env bash
# 🔍 Rebuilds FTS5 search index for all non-empty, user-created tables

DB="teachings.db"
FTS_TABLE="all_texts_fts"

echo "⚙️  Rebuilding FTS5 index in $DB ..."

# 1️⃣ Collect non-empty, valid tables only
tables=$(sqlite3 "$DB" "
SELECT name FROM sqlite_master
WHERE type='table'
  AND name NOT LIKE 'sqlite_%'
  AND name NOT LIKE '${FTS_TABLE}%';
" | while read -r t; do
  c=$(sqlite3 "$DB" "SELECT COUNT(*) FROM \"$t\";" 2>/dev/null || echo 0)
  if [ "$c" -gt 0 ]; then
    echo "$t"
  fi
done)

# 2️⃣ Drop and recreate FTS table
sqlite3 "$DB" <<SQL
DROP TABLE IF EXISTS $FTS_TABLE;
CREATE VIRTUAL TABLE $FTS_TABLE
USING fts5(table_name, doc_id UNINDEXED, text, tokenize='porter');
SQL

# 3️⃣ Insert from valid tables
for t in $tables; do
  echo "📘 Adding table: $t"
  sqlite3 "$DB" "INSERT INTO $FTS_TABLE (table_name, doc_id, text)
                 SELECT '$t', id, text FROM '$t';" 2>/dev/null || echo "⚠️ Skipped $t (no id/text columns)"
done

# 4️⃣ Verify
count=$(sqlite3 "$DB" "SELECT COUNT(*) FROM $FTS_TABLE;")
echo "✅ Done! Indexed $count total entries from $(echo "$tables" | wc -w) tables."

