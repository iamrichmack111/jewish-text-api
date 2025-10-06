#!/usr/bin/env bash
set -e

# ---------------------------
# Usage:
#   ./insert_sayings.sh -f berakhot_6b.json -d teachings.db
# ---------------------------

DB="teachings.db"
JSON_FILE=""

# --- Parse flags ---
while getopts "f:d:" opt; do
  case "$opt" in
    f) JSON_FILE="$OPTARG" ;;
    d) DB="$OPTARG" ;;
    *) echo "Usage: $0 -f <json_file> [-d <database>]"; exit 1 ;;
  esac
done

# --- Validate input ---
if [[ -z "$JSON_FILE" ]]; then
  echo "❌ Error: Must specify a JSON file with -f"
  exit 1
fi
if [[ ! -f "$JSON_FILE" ]]; then
  echo "❌ Error: File '$JSON_FILE' not found"
  exit 1
fi

# --- Derive table name from file (remove .json) ---
BASENAME=$(basename "$JSON_FILE" .json)
TABLE="${BASENAME//-/_}"   # Replace hyphens with underscores for SQLite safety

echo "📘 Importing '$JSON_FILE' into '$DB' (table: '$TABLE')"

# --- 1️⃣ Clean tags (<b>, </b>, <br>) in-place ---
sed -i 's/<\/\?b>//g; s/<br>//g' "$JSON_FILE"

# --- 2️⃣ Create table if not exists ---
sqlite3 "$DB" <<SQL
CREATE TABLE IF NOT EXISTS $TABLE (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  text TEXT
);
SQL

# --- 3️⃣ Detect JSON structure (object with .text or plain array) ---
if jq -e '.text' "$JSON_FILE" >/dev/null 2>&1; then
  echo "🧠 Detected object with .text array"
  JQ_QUERY='.text[]'
else
  echo "📄 Detected plain array"
  JQ_QUERY='.[]'
fi

# --- 4️⃣ Insert entries safely ---
jq -r "$JQ_QUERY" "$JSON_FILE" | while IFS= read -r line; do
  esc=$(printf "%s" "$line" | sed "s/'/''/g")
  sqlite3 "$DB" "INSERT INTO $TABLE (text) VALUES ('$esc');"
done

# --- 5️⃣ Summary ---
count=$(sqlite3 "$DB" "SELECT COUNT(*) FROM $TABLE;")
echo "✅ Imported $count rows into table '$TABLE' in database '$DB'"

