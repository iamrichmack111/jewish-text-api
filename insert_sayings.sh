#!/usr/bin/env bash
# 🕍 insert_sayings.sh — Insert JSON text entries into teachings.db
# Author: Jeremy Franklin (iamrichmack111)

set -e

DB="teachings.db"
FILE="$1"

if [ -z "$FILE" ]; then
  echo "Usage: $0 <json_file>"
  exit 1
fi

if [ ! -f "$FILE" ]; then
  echo "❌ File not found: $FILE"
  exit 1
fi

TABLE_NAME=$(basename "$FILE" .json)

echo "📘 Importing $FILE into table '$TABLE_NAME'..."

# Create table if missing
sqlite3 "$DB" "CREATE TABLE IF NOT EXISTS \"$TABLE_NAME\" (id INTEGER PRIMARY KEY AUTOINCREMENT, text TEXT);"

# Insert rows from JSON (.text[] or flat array)
jq -r '
  if has("text") then .text[] else .[] end
' "$FILE" | while read -r line; do
  # Escape single quotes for SQL
  esc=$(printf "%s" "$line" | sed "s/'/''/g")
  if [ -n "$esc" ]; then
    sqlite3 "$DB" "INSERT INTO \"$TABLE_NAME\" (text) VALUES ('$esc');" 2>/dev/null || {
      echo "⚠️  Failed to insert: $line"
    }
  fi
done

# Show count
COUNT=$(sqlite3 "$DB" "SELECT COUNT(*) FROM \"$TABLE_NAME\";")
echo "✅ Inserted $COUNT entries into $TABLE_NAME"

