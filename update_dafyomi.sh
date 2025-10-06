#!/usr/bin/env bash
#
# 🕍 update_dafyomi.sh — Fetch and insert Daf Yomi texts into teachings.db
# Author: Jeremy Franklin (iamrichmack111)
# Description:
#   Fetches English Daf Yomi texts from Sefaria (via .text field)
#   Inserts each tractate as its own table into the SQLite database.
#   Skips any that already exist. Automatically reindexes after all inserts.
# License: For private study use (verify Sefaria license per text)

set -e

DB="teachings.db"
INSERT_SCRIPT="./insert_sayings.sh"
API_URL="https://www.sefaria.org/api/texts"
REINDEX_URL="http://localhost:8000/reindex"

# --- Dependency check ---
for cmd in curl jq sqlite3; do
  command -v "$cmd" >/dev/null 2>&1 || {
    echo "❌ Missing dependency: $cmd"
    exit 1
  }
done

# --- Verify environment ---
if [ ! -f "$DB" ]; then
  echo "❌ Database not found: $DB"
  exit 1
fi
if [ ! -x "$INSERT_SCRIPT" ]; then
  echo "❌ insert_sayings.sh not found or not executable"
  exit 1
fi

# --- Daf Yomi tractates & page ranges ---
declare -A DAFS=(
  ["Berakhot"]="2a-10a"
  ["Shabbat"]="21b-23a"
  ["Eruvin"]="45a-47a"
  ["Pesachim"]="2a-5a"
  ["Megillah"]="3a-4a"
)

# --- Loop over all tractates ---
for tractate in "${!DAFS[@]}"; do
  range="${DAFS[$tractate]}"
  table_name="daf_yomi_${tractate,,}_${range//-/_}"   # lowercase, underscores
  json_file="${table_name}.json"

  # Check if table already exists
  if sqlite3 "$DB" "SELECT name FROM sqlite_master WHERE type='table' AND name='$table_name';" | grep -q "$table_name"; then
    echo "⚠️  Table '$table_name' already exists — skipping."
    continue
  fi

  echo "📖 Fetching ${tractate} ${range} ..."
  response=$(curl -s "${API_URL}/${tractate}.${range}?lang=english&context=0&commentary=0")

  # Extract the .text array using jq safely
  echo "$response" | jq -r '.text[]' > tmp.txt || {
    echo "⚠️  Could not parse JSON for ${tractate} ${range} — skipping."
    continue
  }

  if [ ! -s tmp.txt ]; then
    echo "⚠️  No text found for ${tractate} ${range}, skipping."
    continue
  fi

  jq -R -s -c 'split("\n") | map(select(length>0))' tmp.txt > "$json_file"
  echo "✅ Created $json_file"

  echo "📥 Inserting '$table_name' into database..."
  $INSERT_SCRIPT "$json_file" >/dev/null 2>&1 || {
    echo "❌ Insert failed for $json_file"
    continue
  }

  echo "🧩 Table '$table_name' inserted successfully."
  echo
done

# --- Reindex after all inserts ---
echo "🔄 Rebuilding FTS index..."
curl -s "$REINDEX_URL" >/dev/null && echo "✅ FTS index rebuilt successfully."

# --- Summary ---
echo "🎉 Finished updating Daf Yomi texts in $DB!"

