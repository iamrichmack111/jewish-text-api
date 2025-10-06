#!/usr/bin/env bash
# ✡️ craft_outline.sh — export themed lesson texts from teachings.db
# Usage: ./craft_outline.sh "charity" "repentance" "creation"

DB="teachings.db"
OUTDIR="courses"
mkdir -p "$OUTDIR"

for term in "$@"; do
  file="${OUTDIR}/${term// /_}.txt"
  echo "📖 Extracting $term..."
  sqlite3 -noheader -separator "|" "$DB" \
    "SELECT name || ' | ' || text FROM sqlite_master JOIN pragma_table_info(name)
     WHERE type='table' AND name NOT LIKE 'sqlite_%';" >/dev/null 2>&1

  sqlite3 -noheader -separator "|" "$DB" \
    "SELECT t.name, x.text
     FROM sqlite_master t
     JOIN pragma_table_info(t.name) p
     JOIN (SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%') tables
     JOIN (SELECT rowid, text FROM all_texts_fts WHERE text MATCH '$term') x;" \
    2>/dev/null | tee "$file"

  echo "✅ Saved lesson source: $file"
done

