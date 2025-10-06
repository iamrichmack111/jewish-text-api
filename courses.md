
---

## 🕍 **COURSES.md**

### *Automated Course Creation from Jewish Text Database*

---

### 📖 Overview

This system transforms your `teachings.db` (a SQLite database of Sefaria texts and other sources) into **organized study courses** by topic.
Each course is saved as a `.txt` file under the `courses/` directory and can later be imported into:

* 🧠 **NotebookLM** for summaries and Q&A
* 🤖 **Saturni RAG** for AI-assisted study
* 🎧 **Voice pipeline** for TTS readings
* 🌐 **Jewish Text API (`jew.go`)** for API access

---

## ⚙️ **Main Components**

| File                | Purpose                                             |
| ------------------- | --------------------------------------------------- |
| `teachings.db`      | SQLite database containing imported texts           |
| `fts_rebuild.sh`    | Builds/refreshes the full-text search (FTS5) index  |
| `craft_outline.sh`  | Extracts verses and teachings by topic              |
| `insert_sayings.sh` | Inserts JSON-based texts into the database          |
| `update_texts.sh`   | Fetches Sefaria texts (English) and inserts them    |
| `jew.go`            | Go API exposing search endpoints                    |
| `courses/`          | Output folder for all generated course `.txt` files |

---

## 🧱 **Setup**

### 1️⃣ Make scripts executable

```bash
chmod +x fts_rebuild.sh craft_outline.sh insert_sayings.sh update_texts.sh
```

### 2️⃣ Rebuild FTS index (important before searching)

```bash
./fts_rebuild.sh
```

Expected output:

```
⚙️  Rebuilding FTS5 index in teachings.db ...
✅ Done! Indexed 105 total entries from 16 tables.
```

---

## 🧭 **Using `craft_outline.sh`**

This script extracts teachings by topic and builds `.txt` course files.

### 🔹 Basic syntax

```bash
./craft_outline.sh [--topic <word>] [--dedupe] [--preview] [--all]
```

### 🔸 Flags

| Flag             | Description                                              |
| ---------------- | -------------------------------------------------------- |
| `--topic <word>` | Search for a single keyword/topic                        |
| `--dedupe`       | Removes duplicate lines automatically                    |
| `--preview`      | Displays the first few results instead of writing a file |
| `--all`          | Runs against a built-in list of 100+ common topics       |
| `--db <path>`    | Specify a custom database (default: `teachings.db`)      |

---

## 🧩 **Examples**

### 🕯️ 1️⃣ Search for one topic

```bash
./craft_outline.sh --topic wicked --dedupe --preview
```

➡️ Searches FTS index for “wicked”, shows the first few matches, and removes duplicates.

---

### 📘 2️⃣ Generate a course file

```bash
./craft_outline.sh --topic marriage --dedupe
```

Output:

```
📖 Searching for: marriage
✅ Saved to courses/marriage.txt
🪶 Deduplicated: 482 unique lines
```

---

### 🧾 3️⃣ Generate all default course topics

```bash
./craft_outline.sh --all --dedupe
```

This will run ~100 built-in topics and create `courses/*.txt` for each:

```
courses/
├── angels.txt
├── charity.txt
├── marriage.txt
├── creation.txt
├── wisdom.txt
├── repentance.txt
├── sabbath.txt
└── prophecy.txt
```

---

### 🔍 4️⃣ Preview results without writing a file

```bash
./craft_outline.sh --topic angels --preview
```

Output:

```
📖 Searching for: angels
📜 Top 10 matches:
1. The angel of the Lord appeared unto him...
2. When Jacob saw them, he said: This is God’s camp...
```

---

## 🧹 **Cleaning & Deduplication**

If duplicates remain inside a text file:

```bash
awk -F'|' '{gsub(/\r/,""); gsub(/^[ \t]+|[ \t]+$/,"",$2); if (!seen[$2]++) print $2}' courses/marriage.txt > tmp && mv tmp courses/marriage.txt
```

Or to clean every `.txt` file:

```bash
for f in courses/*.txt; do
  awk -F'|' '{gsub(/\r/,""); gsub(/^[ \t]+|[ \t]+$/,"",$2); if (!seen[$2]++) print $2}' "$f" > tmp && mv tmp "$f"
done
```

---

## 🗂️ **Database Management**

### 🔹 View all tables

```bash
sqlite3 teachings.db ".tables"
```

### 🔹 See which tables have data

```bash
sqlite3 teachings.db "SELECT name, (SELECT COUNT(*) FROM main.[name]) FROM sqlite_master WHERE type='table';"
```

### 🔹 Check a specific table

```bash
sqlite3 teachings.db "SELECT COUNT(*) FROM berakhot_6b;"
```

### 🔹 Drop empty tables (optional)

```bash
for t in $(sqlite3 teachings.db ".tables"); do
  c=$(sqlite3 teachings.db "SELECT COUNT(*) FROM \"$t\";")
  if [ "$c" -eq 0 ]; then
    echo "Dropping empty table: $t"
    sqlite3 teachings.db "DROP TABLE \"$t\";"
  fi
done
```

---

## 🔄 **Updating Texts**

### 1️⃣ Pull new Sefaria texts

```bash
./update_texts.sh
```

### 2️⃣ Insert custom JSON texts

```bash
./insert_sayings.sh berakhot_6b.json
```

### 3️⃣ Rebuild FTS after updates

```bash
./fts_rebuild.sh
```

### 4️⃣ Recreate courses

```bash
./craft_outline.sh --all --dedupe
```

---

## 🌐 **Access via API**

If your Go API (`jew.go`) is running on port `8000`, you can search live:

```bash
curl "http://localhost:8000/search/angel"
curl "http://localhost:8000/search/repentance"
```

Or for multiword queries:

```bash
curl "http://localhost:8000/search/righteous%20man"
```

---

## 🧠 **Integrations**

| Tool               | Command                                                     | Purpose                     |
| ------------------ | ----------------------------------------------------------- | --------------------------- |
| **NotebookLM**     | Upload `courses/*.txt`                                      | Generate Q&A flashcards     |
| **Saturni**        | `python3 saturni.py --index courses/wisdom.txt`             | Local embedding + retrieval |
| **Voice pipeline** | `python3 voice.py --input courses/angels.txt --voice piper` | TTS lessons                 |
| **GitHub Repo**    | `git push origin master`                                    | Store code and scripts      |
| **Go API**         | `go run jew.go`                                             | Local JSON/REST access      |

---

## 🧰 **Troubleshooting**

| Issue                              | Fix                                                                      |
| ---------------------------------- | ------------------------------------------------------------------------ |
| `no such module: fts5`             | Install SQLite with FTS5: `sudo apt install sqlite3 libsqlite3-mod-fts5` |
| Duplicates in text files           | Use `--dedupe` or `awk` cleanup command                                  |
| Large `.txt` not pushing to GitHub | Split or use [Git LFS](https://git-lfs.github.com)                       |
| JSON errors during import          | Run `jq .text` manually to validate structure                            |

---

## 🧑‍💻 **Author**

**Jeremy Franklin (Richmack / @iamrichmack111)**
🌐 *Richmack Jewish Text API*
📚 **Teachings Database → Course Creator → Study Assistant**

---


