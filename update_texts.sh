#!/usr/bin/env bash
# 🕍 update_texts.sh — Universal Sefaria importer (English priority, Hebrew fallback)
# Author: Jeremy Franklin (iamrichmack111)

set -euo pipefail

DB="${JEW_DB:-teachings.db}"
REINDEX_URL="${REINDEX_URL:-http://localhost:8001/reindex}"
REINDEX_KEY="${JEW_REINDEX_KEY:-}"
API_BASE="https://www.sefaria.org/api/texts"
UA="JewishTextAPI/1.0 (+https://github.com/iamrichmack111)"
LOG_DIR="logs"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/update_$(date +%Y%m%d_%H%M%S).log"

timestamp(){ date '+%Y-%m-%d %H:%M:%S'; }
log(){ echo "$@" | tee -a "$LOG_FILE"; }

# ---------- deps ----------
for cmd in curl jq sqlite3 sed tr; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "❌ Missing $cmd"; exit 1; }
done
[ -f "$DB" ] || { echo "❌ Database not found: $DB"; exit 1; }

log "🕍 Start import @ $(timestamp)"

# ---------- sources ----------
TEXTS=(
  "Mesillat_Yesharim.1" "Yevamot.62b" "Sotah.17a" "Shaarei_Orah.1"
  "Shulchan_Arukh.Orach_Chaim.1" "Sefer_Yetzirah.1" "Bahir.1" "Zohar.49b"
  "Numbers.6" "Eruvin.45a" "Ben_Sira.1" "Pesachim.2a" "Leviticus.19"
  "Deuteronomy.6" "Pirkei_DeRabbi_Eliezer.1" "Sefer_HaChinukh.1"
  "Tikkunei_Zohar.1" "Sanhedrin.21a" "Legends_of_the_Jews.1"
  "Tur.Orach_Chaim.1" "Tanna_Dvei_Eliyahu.1" "Exodus.20" "Bava_Metzia.59a"
  "Shabbat.21b" "Mishneh_Torah.Sefer_Ahavah.1" "Psalms.23" "Megillah.3a"
  "Avot_D_Rabbi_Natan.1" "Chovot_HaLevavot.1" "Arukh_HaShulchan.1"
  "Avot.1" "Berakhot.2a" "Ecclesiastes.3" "Orchot_Tzadikim.1"
  "Bereshit_Rabbah.1" "Job.1" "Midrash_Tanchuma.Bereshit.1"
  "Proverbs.3" "Kitzur_Shulchan_Arukh.1" "Genesis.1"
)

fetch_and_insert() {
  local ref="$1"
  local safe=$(echo "$ref" | tr '[:upper:]' '[:lower:]' | tr ' .-' '___' | tr -s '_')
  local table="sefaria_${safe}"
  local tmp_json="tmp_${safe}.json"
  local tmp_lines="tmp_${safe}.lines"
  local archive_json="sefaria_${safe}.json"
  local url="${API_BASE}/${ref}?lang=english&context=0&commentary=0"

  # skip existing table
  if sqlite3 "$DB" "SELECT name FROM sqlite_master WHERE type='table' AND name='$table';" | grep -q .; then
    log "⚠️  $table exists — skip"
    return
  fi

  log "📖 Fetch ${ref}"
  if ! curl -fsSL -A "$UA" "$url" -o "$tmp_json" 2>/dev/null; then
    log "⚠️  HTTP fetch failed for ${ref}"
    rm -f "$tmp_json"
    return
  fi

  # ensure JSON is valid
  if ! jq -e . "$tmp_json" >/dev/null 2>&1; then
    log "⚠️  Non-JSON response for ${ref} (possibly HTML). Skipping."
    rm -f "$tmp_json"
    return
  fi

  # extract English (fallback Hebrew) into plain lines, strip HTML
  jq -r '
    if (.text | type) == "array" then .text[]
    elif (.text | type) == "string" then .text
    elif (.versions and (.versions[0].text | type) == "array") then .versions[0].text[]
    elif (.versions and (.versions[0].text | type) == "string") then .versions[0].text
    elif (.versions and (.versions[]?.text?.en? | type) == "array") then .versions[]?.text?.en[]?
    elif (.versions and (.versions[]?.text?.en? | type) == "string") then .versions[]?.text?.en
    elif (.en | type) == "array" then .en[]
    elif (.en | type) == "string" then .en
    elif (.he | type) == "array" then .he[]
    elif (.he | type) == "string" then .he
    elif (.versions and (.versions[0].he | type) == "array") then .versions[0].he[]
    elif (.versions and (.versions[0].he | type) == "string") then .versions[0].he
    else empty end
  ' "$tmp_json" \
  | sed -E 's/<[^>]+>//g' | sed '/^[[:space:]]*$/d' > "$tmp_lines"

  if [ ! -s "$tmp_lines" ]; then
    log "⚠️  No English/Hebrew text for ${ref} — skip"
    rm -f "$tmp_json" "$tmp_lines"
    return
  fi

  # archive JSON array (for records)
  jq -R -s -c 'split("\n") | map(select(length>0))' "$tmp_lines" > "$archive_json"
  log "✅ Saved ${archive_json}"

  # create table and bulk insert from plain lines
  sqlite3 "$DB" "CREATE TABLE IF NOT EXISTS \"$table\" (id INTEGER PRIMARY KEY AUTOINCREMENT, text TEXT);"

  local inserted=0
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    local esc
    esc=$(printf "%s" "$line" | sed "s/'/''/g")
    sqlite3 "$DB" "INSERT INTO \"$table\" (text) VALUES ('$esc');"
    inserted=$((inserted+1))
  done < "$tmp_lines"

  if [ "$inserted" -gt 0 ]; then
    local preview
    preview=$(sqlite3 "$DB" "SELECT text FROM \"$table\" LIMIT 1;" | head -n1)
    log "📥 $table → inserted $inserted rows"
    log "🪶 Preview: ${preview:0:120}"
  else
    log "⚠️  $table inserted 0 rows (will drop in cleanup)"
  fi

  rm -f "$tmp_json" "$tmp_lines"
}

# run
for ref in "${TEXTS[@]}"; do
  fetch_and_insert "$ref"
done

# drop empty tables
log "🧹 Drop empty tables…"
while IFS= read -r t; do
  c=$(sqlite3 "$DB" "SELECT COUNT(*) FROM \"$t\";" 2>/dev/null || echo 0)
  if [ "$c" -eq 0 ]; then
    sqlite3 "$DB" "DROP TABLE \"$t\";"
    log "🗑️  dropped: $t"
  fi
done < <(sqlite3 "$DB" "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%';")

# reindex
log "🔄 Reindex FTS…"
if [[ -n "$REINDEX_KEY" ]]; then
  if curl -fsS -X POST \
    -H "Authorization: Bearer $REINDEX_KEY" \
    "$REINDEX_URL" >/dev/null; then
    log "✅ FTS reindex request accepted"
  else
    log "⚠️ FTS endpoint failed; rebuilding locally"
    JEW_DB="$DB" ./fts_rebuild.sh
  fi
else
  log "ℹ️ JEW_REINDEX_KEY is unset; rebuilding locally"
  JEW_DB="$DB" ./fts_rebuild.sh
fi

log "🎉 Done @ $(timestamp)"

