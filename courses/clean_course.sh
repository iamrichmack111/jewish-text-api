#!/bin/bash
set -e
echo "🧹 Cleaning duplicates in all text files..."
for f in courses/*.txt; do
  [ -f "$f" ] || continue
  echo "⚙️  Processing $f..."
  awk -F'|' '{
    gsub(/\r/,"");
    gsub(/^[ \t]+|[ \t]+$/,"",$2);
    if (!seen[$2]++) print $1 "|" $2;
  }' "$f" > tmp && mv tmp "$f"
  echo "✅ Cleaned $(wc -l < "$f") unique lines in $f"
done
echo "🎉 Done cleaning all text files!"

