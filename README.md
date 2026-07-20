
---

## 🕍 Jewish Text API

[![CI](https://github.com/iamrichmack111/jewish-text-api/actions/workflows/ci.yml/badge.svg)](https://github.com/iamrichmack111/jewish-text-api/actions/workflows/ci.yml)

**Author:** Jeremy Franklin ([@iamrichmack111](https://github.com/iamrichmack111))
**Database:** `teachings.db`
**Language:** Go + Bash + SQLite + jq
**Port:** `8000`

---

### 📖 Overview

This project is a **self-hosted API** for exploring, searching, and studying Jewish texts — automatically populated from [Sefaria.org](https://www.sefaria.org) and enhanced with **Full Text Search (FTS5)** for fast lookups.

It’s designed to power lesson plans, spiritual study tools, or RAG-based educational systems such as *Jewish Courses* and *NotebookLM imports*.

---

### 🧩 Core Components

| File                | Description                                                                                                                                    |
| ------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------- |
| `jew.go`            | Go API server exposing `/search/:term` and `/reindex` endpoints.                                                                               |
| `teachings.db`      | SQLite database containing all texts and FTS indexes.                                                                                          |
| `fts_rebuild.sh`    | Rebuilds a unified FTS5 index from all populated tables.                                                                                       |
| `insert_sayings.sh` | Imports local JSON texts (e.g., Avot, Zohar, Proverbs).                                                                                        |
| `update_texts.sh`   | Fetches English (or Hebrew fallback) texts directly from Sefaria API, inserts into `teachings.db`, drops empty tables, and rebuilds the index. |

---

### 🚀 Setup Instructions

```bash
# Clone or copy your repo
cd ~/JEWISH/jewapi

# Initialize Go module
go mod init jewapi
go mod tidy

# Build the API
go build -tags "fts5" -o jew jew.go

# Start the server
./jew
```

By default, the API listens on:

```
http://localhost:8001
```

---

### 🔍 Search API Usage

Use `curl` or your browser:

```bash
# Search for any keyword or phrase (partial matches allowed)
curl "http://localhost:8001/search/charity"
curl "http://localhost:8001/search/righteous%20man"
curl "http://localhost:8001/search/light%20darkness"
```

Example output:

```json
[
  {
    "table": "berakhot_6b",
    "text": "Mar Zutra said: The primary reward for fasting is for the charity given to the poor on the fast day (Isaiah 58)."
  },
  {
    "table": "sayings",
    "text": "There are four types of charity givers..."
  }
]
```

---

### 🔄 Updating Texts (Sefaria Importer)

To fetch new texts or refresh your database with the latest from Sefaria:

```bash
chmod +x update_texts.sh
./update_texts.sh
```

This script will:

1. Fetch ~40 core works (Avot, Zohar, Sefer Yetzirah, Tikkunei Zohar, Psalms, Genesis, etc.)
2. Parse English text (fallback to Hebrew if no English)
3. Strip HTML
4. Insert clean lines into SQLite
5. Drop empty tables
6. Call `/reindex` to rebuild the FTS index

✅ When complete, you’ll see:

```
✅ FTS index rebuilt successfully.
🎉 Import complete at 2025-10-06 13:45:31
```

---

### 🧹 Maintenance Commands

**List non-empty tables:**

```bash
sqlite3 teachings.db "SELECT name, COUNT(*) FROM sqlite_master JOIN pragma_table_info(name) WHERE type='table';"
```

**Drop empty tables manually:**

```bash
sqlite3 teachings.db "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%';" \
| while read -r t; do \
  c=$(sqlite3 teachings.db "SELECT COUNT(*) FROM \"$t\";"); \
  [ "$c" -eq 0 ] && sqlite3 teachings.db "DROP TABLE \"$t\";" && echo "Dropped $t"; \
done
```

**Rebuild the search index manually:**

```bash
./fts_rebuild.sh
```

---

### 🧠 How It Works

1. **`update_texts.sh`** pulls from the Sefaria REST API:

   * `https://www.sefaria.org/api/texts/<book.ref>?lang=english`
2. It uses `jq` to extract `.text`, `.en`, or `.versions[0].text`.
3. Each reference is written to a new table:
   e.g. `sefaria_zohar_49b` or `sefaria_psalms_23`.
4. After all insertions, a global FTS5 index (`all_texts_fts`) is rebuilt.
5. **`jew.go`** searches across this index and returns contextual snippets.

---

### 🧭 Example Workflow

```bash
# 1. Update database with new sources
./update_texts.sh

# 2. Start API
./jew

# 3. Search the database
curl "http://localhost:8001/search/repentance"
curl "http://localhost:8001/search/creation"

# 4. Use results in NotebookLM or lesson generation
sqlite3 teachings.db "SELECT text FROM all_texts_fts WHERE text MATCH 'repentance';"
```

---

### 🪶 Future Enhancements

* Parallel fetching with `xargs -P5`
* Automatic Hebrew/English dual storage
* JSON REST output pagination
* Thematic tagging for course generation (e.g., *Angels*, *Charity*, *Love*)
* Integration with NotebookLM or RAG-based course builders

---

### ✍️ Author

**Jeremy Franklin**
GitHub: [@iamrichmack111](https://github.com/iamrichmack111)
Project: **Jewish Text API – “Jew”**
Created: *October 2025*

---


