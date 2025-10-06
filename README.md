
---

# ✡️ Jewish Text API — Go + SQLite FTS5 Search

A self-healing REST API for exploring and studying Jewish texts using
**Go**, **SQLite**, and **FTS5** (Full-Text Search).

The API supports instant text search across all tables, automatic index rebuilding, and easy text updates from JSON files.

---

## 📦 Features

* 🔍 Full-text search (`FTS5`) across all text tables in `teachings.db`
* ♻️ Live `/reindex` endpoint for rebuilding the search index
* 🧱 Auto-repair on startup (auto rebuilds if missing or empty)
* ⚙️ Simple REST API: `/search/<term>`
* 🕎 JSON-based database updates (add new teachings anytime)
* 💾 Local SQLite database, no external dependencies

---

## 🧰 Requirements

Install the basic build tools and SQLite utilities:

```bash
sudo apt update
sudo apt install build-essential pkg-config sqlite3 jq
```

You’ll also need **Go 1.21+** installed.

---

## 🚀 Setup

Clone or create your project:

```bash
git clone https://github.com/iamrichmack111/jewish-text-api.git
cd jewish-text-api
```

Then build the binary with FTS5 enabled:

```bash
go build -tags "fts5" -o jew jew.go
```

Run the API:

```bash
./jew
```

Example output:

```
✅ FTS index already contains 105 entries.
🌐 Serving on http://localhost:8000 ...
```

---

## 🔍 API Endpoints

### 1️⃣ `/search/<term>`

Performs a full-text search across all populated tables in `teachings.db`.

Example:

```bash
curl "http://localhost:8000/search/charity"
```

Example JSON response:

```json
{
  "query": "charity",
  "results": [
    {
      "table": "berakhot_6b",
      "id": 15,
      "text": "Mar Zutra said: The primary reward for fasting is for the charity given to the poor on the fast day..."
    },
    {
      "table": "sayings",
      "id": 13,
      "text": "There are four types of charity givers..."
    }
  ]
}
```

---

### 2️⃣ `/reindex`

Triggers a background rebuild of the FTS index.
Use this after adding or modifying data.

```bash
curl "http://localhost:8000/reindex"
```

Response:

```json
{
  "status": "reindex started",
  "message": "The FTS index is being rebuilt in the background."
}
```

Terminal log example:

```
🔁 Rebuilding FTS index via /reindex endpoint ...
📘 Adding table: sayings
📘 Adding table: berakhot_6b
✅ Done! Indexed 105 total entries from 10 tables.
```

---

## 💾 Updating or Adding Texts

All content is stored inside `teachings.db`.
Each text source (e.g., *Berakhot*, *Zohar*, *Avot*) lives in its own table.

| Column | Type    | Description      |
| ------ | ------- | ---------------- |
| `id`   | INTEGER | Primary key      |
| `text` | TEXT    | The text passage |

---

### 🪄 1️⃣ Add or update JSON files

Each `.json` file should be an array of text entries:

```json
[
  "Text passage 1...",
  "Text passage 2...",
  "Text passage 3..."
]
```

Place it in your project folder (e.g. `berakhot_6b.json`).

---

### 🪄 2️⃣ Import JSON into the database

Use your `insert_sayings.sh` script to load data:

```bash
./insert_sayings.sh berakhot_6b.json
```

This will:

* Create a new table named `berakhot_6b`
* Insert all text entries line-by-line

---

### 🪄 3️⃣ Rebuild the FTS5 search index

Once data is inserted, rebuild the search index:

```bash
curl "http://localhost:8000/reindex"
```

Or manually run:

```bash
./fts_rebuild.sh
```

✅ Done! New texts are now searchable via `/search`.

---

## ⚙️ Manual Rebuild Script (`fts_rebuild.sh`)

```bash
#!/usr/bin/env bash
DB="teachings.db"
FTS_TABLE="all_texts_fts"

echo "⚙️  Rebuilding FTS5 index in $DB ..."

tables=$(sqlite3 "$DB" "
SELECT name FROM sqlite_master
WHERE type='table'
  AND name NOT LIKE 'sqlite_%'
  AND name NOT LIKE '${FTS_TABLE}%';
" | while read -r t; do
  c=$(sqlite3 "$DB" "SELECT COUNT(*) FROM \"$t\";" 2>/dev/null || echo 0)
  if [ "$c" -gt 0 ]; then echo "$t"; fi
done)

sqlite3 "$DB" <<SQL
DROP TABLE IF EXISTS $FTS_TABLE;
CREATE VIRTUAL TABLE $FTS_TABLE
USING fts5(table_name, doc_id UNINDEXED, text, tokenize='porter');
SQL

for t in $tables; do
  echo "📘 Adding table: $t"
  sqlite3 "$DB" "INSERT INTO $FTS_TABLE (table_name, doc_id, text)
                 SELECT '$t', id, text FROM '$t';" 2>/dev/null || echo "⚠️ Skipped $t (no id/text)"
done

count=$(sqlite3 "$DB" "SELECT COUNT(*) FROM $FTS_TABLE;")
echo "✅ Done! Indexed $count total entries from $(echo "$tables" | wc -w) tables."
```

---

## 🧭 Example Searches

```bash
curl localhost:8000/search/wicked
curl localhost:8000/search/charity
curl localhost:8000/search/marriage
curl localhost:8000/search/angel
curl localhost:8000/search/love
curl localhost:8000/search/righteous
curl localhost:8000/search/light darkness
```

---

## 🧠 Updating the Database

| Task                    | Command                                                      |
| ----------------------- | ------------------------------------------------------------ |
| View all tables         | `sqlite3 teachings.db ".tables"`                             |
| Count entries per table | `sqlite3 teachings.db "SELECT COUNT(*) FROM sayings;"`       |
| Add new text file       | `./insert_sayings.sh new_text.json`                          |
| Refresh FTS index       | `curl http://localhost:8000/reindex`                         |
| Verify rebuild          | `sqlite3 teachings.db "SELECT COUNT(*) FROM all_texts_fts;"` |

---

## 🕎 Project Summary

| Component           | Description                               |
| ------------------- | ----------------------------------------- |
| `jew.go`            | Go API with `/search` and `/reindex`      |
| `fts_rebuild.sh`    | Rebuilds full-text index                  |
| `insert_sayings.sh` | Imports new `.json` files                 |
| `teachings.db`      | SQLite database of texts                  |
| `go.mod` / `go.sum` | Go dependencies                           |
| `jew`               | Compiled binary (`go build -tags "fts5"`) |

---

## 🧾 Deployment (GitHub)

```bash
git init
git add jew.go fts_rebuild.sh insert_sayings.sh teachings.db go.mod go.sum README.md
git commit -m "Jewish Text API: Go + SQLite FTS5 with /search and /reindex endpoints"
gh repo create jewish-text-api \
  --public \
  --description "Self-healing Go API for Jewish texts using SQLite FTS5 full-text search and live reindexing endpoints (/search, /reindex)." \
  --source=. \
  --remote=origin \
  --push
```

---

## ✡️ Author

**Jeremy Franklin**
GitHub: [@iamrichmack111](https://github.com/iamrichmack111)
🕎 *Richmack Jewish Text API*
📖 “Making sacred texts searchable, connected, and alive.”

---


