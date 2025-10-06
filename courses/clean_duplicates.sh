#!/bin/bash
set -e

echo "🧹 Removing duplicate lines from all text files in ./courses ..."

for f in courses/*.txt; do
  if [ -f "$f" ]; then
    lines_before=$(wc -l < "$f")
    sort -u "$f" -o "$f"
    lines_after=$(wc -l < "$f")
    echo "✅ Cleaned $f ($lines_before → $lines_after lines)"
  fi
done

echo "🎉 All text files cleaned!"

