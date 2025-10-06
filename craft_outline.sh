#!/usr/bin/env bash
# ===============================================================
#  craft_outline.sh — Generate themed study outlines from teachings.db
#  Author: Jeremy Franklin (iamrichmack111)
# ===============================================================

DB="teachings.db"
OUTDIR="courses"
mkdir -p "$OUTDIR"

# --- Default Topics (100 broad Jewish study themes) ---
DEFAULT_TOPICS=(
  "creation" "angels" "demons" "prophecy" "righteousness" "wickedness"
  "repentance" "faith" "marriage" "love" "husband" "wife" "divorce"
  "charity" "kindness" "truth" "justice" "holiness" "sabbath" "temple"
  "sacrifice" "atonement" "sin" "purity" "impurity" "wisdom" "understanding"
  "knowledge" "light" "darkness" "heaven" "hell" "soul" "body" "angels of death"
  "demons of lust" "prayer" "fasting" "study" "torah" "mitzvot" "commandments"
  "righteous man" "evil inclination" "good inclination" "judgment" "mercy"
  "humility" "pride" "honor" "fear of God" "hope" "faithfulness" "loyalty"
  "idolatry" "forgiveness" "jealousy" "envy" "greed" "hospitality" "miracle"
  "healing" "prophet" "vision" "dream" "angels in zohar" "shekhinah"
  "divine presence" "holy spirit" "resurrection" "afterlife" "messiah"
  "exile" "redemption" "israel" "zion" "jerusalem" "mount sinai" "moses"
  "abraham" "jacob" "david" "solomon" "joseph" "elijah" "job" "noah"
  "evil speech" "lashon hara" "peace" "justice and mercy" "truth and deceit"
  "love your neighbor" "fear of heaven" "eternal life" "righteous woman"
  "divine wisdom" "creation of man" "end of days" "torah study" "repentant sinner"
)

# --- Flags ---
ALL=false
DEDUPE=false
PREVIEW=false
TOPICS=()

usage() {
  echo "Usage: $0 [--topic TOPIC] [--all] [--dedupe] [--preview]"
  echo "Example:"
  echo "   $0 --topic 'marriage' --dedupe --preview"
  echo "   $0 --all --dedupe"
  exit 1
}

# --- Parse Flags ---
while [[ $# -gt 0 ]]; do
  case "$1" in
    --topic)
      TOPICS+=("$2")
      shift 2
      ;;
    --all)
      ALL=true
      shift
      ;;
    --dedupe)
      DEDUPE=true
      shift
      ;;
    --preview)
      PREVIEW=true
      shift
      ;;
    *)
      usage
      ;;
  esac
done

# --- Choose Topics ---
if [[ "$ALL" == true ]]; then
  TOPICS=("${DEFAULT_TOPICS[@]}")
elif [[ ${#TOPICS[@]} -eq 0 ]]; then
  usage
fi

# --- Extract Function ---
extract_topic() {
  local topic="$1"
  local outfile="$OUTDIR/${topic// /_}.txt"
  echo "📖 Extracting '$topic' → $outfile"

  sqlite3 "$DB" -cmd ".mode list" -cmd ".separator '|'" \
    "SELECT DISTINCT text FROM all_texts_fts WHERE text MATCH '\"$topic\"';" \
    | awk -F'|' '{ gsub(/\r/, ""); gsub(/^[ \t]+|[ \t]+$/, "", $1); if ($1 != "") print $1 }' > "$outfile"

  local count=$(wc -l < "$outfile")
  echo "   ↳ $count lines found."

  if [[ "$DEDUPE" == true ]]; then
    awk '!seen[$0]++' "$outfile" > "${outfile}.tmp" && mv "${outfile}.tmp" "$outfile"
    local clean=$(wc -l < "$outfile")
    echo "   ✂️  Deduped to $clean unique lines."
  fi

  if [[ "$PREVIEW" == true ]]; then
    echo "   🪶 Preview:"
    head -n 5 "$outfile" | sed 's/^/     /'
  fi
}

# --- Run Extraction ---
for topic in "${TOPICS[@]}"; do
  extract_topic "$topic"
done

echo "✅ Done! Results saved in $OUTDIR/"

