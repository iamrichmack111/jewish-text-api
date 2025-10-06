
---

## 🎓 COURSES.md

### ✡️ Building Interactive Jewish Courses from Your Text Database

---

### 🧭 Overview

This guide explains how to **craft structured lessons, quizzes, and course outlines** using the texts stored in your `teachings.db` (fed by Sefaria and your local texts).

You’ll learn how to:

* Query themes (like *charity*, *angels*, or *repentance*)
* Export them as lesson source files
* Feed them into AI-powered tools (NotebookLM, Saturni, or your own RAG model)
* Build consistent course frameworks (modules → lessons → quizzes)

---

### 🗂️ Step 1: Craft Topic Exports

Use the built-in `/search/:term` API or direct `sqlite3` queries to generate **lesson corpora** by keyword.

#### Example Bash Script (`craft_outline.sh`)

```bash
#!/usr/bin/env bash
# ✡️ craft_outline.sh — export themed lesson texts from teachings.db
# Usage: ./craft_outline.sh "charity" "repentance" "creation"

DB="teachings.db"
OUTDIR="courses"
mkdir -p "$OUTDIR"

for term in "$@"; do
  file="${OUTDIR}/${term// /_}.txt"
  echo "📖 Extracting $term..."
  sqlite3 -noheader -separator "|" "$DB" \
    "SELECT name || ' | ' || text FROM sqlite_master JOIN pragma_table_info(name)
     WHERE type='table' AND name NOT LIKE 'sqlite_%';" >/dev/null 2>&1

  sqlite3 -noheader -separator "|" "$DB" \
    "SELECT t.name, x.text
     FROM sqlite_master t
     JOIN pragma_table_info(t.name) p
     JOIN (SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%') tables
     JOIN (SELECT rowid, text FROM all_texts_fts WHERE text MATCH '$term') x;" \
    2>/dev/null | tee "$file"

  echo "✅ Saved lesson source: $file"
done
```

Then run:

```bash
./craft_outline.sh "charity" "angels" "creation" "repentance"
```

Output examples:

```
courses/charity.txt
courses/angels.txt
courses/creation.txt
courses/repentance.txt
```

Each file contains lines like:

```
[berakhot_6b] Mar Zutra said: The primary reward for fasting is for the charity given to the poor.
[sayings] There are four types of charity givers...
```

---

### 🧠 Step 2: Generate Lesson Outlines

Now, transform each `.txt` file into a **structured lesson plan** using your AI tools.

#### Option A — NotebookLM

Upload the `courses/*.txt` files and prompt:

> “Summarize this collection into a 3-part course:
>
> 1. Overview of key concepts
> 2. Practical discussion questions
> 3. Short quiz (3 multiple choice + 2 open-ended)
>    Use simple English and cite sources by their brackets (e.g., [berakhot_6b]).”

NotebookLM will then create self-contained outlines for each term.

#### Option B — Saturni / Local AI Script

If you use your **Saturni** or **Summar** CLI (local Ollama-based RAG), you can do:

```bash
./saturni.py --index teachings.db --query "Create a 5-point outline of the topic 'charity' using textual context."
```

---

### 🧩 Step 3: Structure the Courses

Here’s a reusable framework you can follow to organize your generated content.

| Level         | Component                                                 | Description                                                              |
| ------------- | --------------------------------------------------------- | ------------------------------------------------------------------------ |
| 🕎 Module     | Theme or Virtue (e.g., *Charity*, *Wisdom*, *Repentance*) | Each sourced from keyword exports.                                       |
| 📜 Lesson     | Text + Commentary                                         | Use your course exports to form lesson summaries and guided discussions. |
| ❓ Quiz        | 3–5 comprehension questions                               | Can be generated automatically using AI or pre-written.                  |
| ✍️ Reflection | Short-answer or journaling prompts                        | “How can I apply this principle today?”                                  |

---

### 🧰 Step 4: Automation Example

Here’s a one-line command that can **generate and format all course exports automatically**:

```bash
xargs -I {} -P4 ./craft_outline.sh "{}" <<EOF
charity
repentance
creation
angels
marriage
sabbath
faith
study
forgiveness
EOF
```

This runs 4 parallel exports, generating `courses/*.txt` files for each subject.

---

### 📘 Step 5: Example Course Snippet

**File:** `courses/charity.txt`

```
[berakhot_6b] Mar Zutra said: The primary reward for fasting is for the charity given to the poor on the fast day.
[sayings] There are four types of charity givers: ...
[zohar_85b] He who gives in secret, his light shines above all...
```

**Lesson Outline (AI-generated):**

> **1. Introduction:**
> Charity (Tzedakah) is seen as both justice and kindness. It sustains divine harmony and human dignity.
>
> **2. Key Texts:**
>
> * *Mar Zutra* — The act of giving transforms fasting into holiness.
> * *Pirkei Avot* — Four attitudes toward giving reveal moral character.
>
> **3. Reflection:**
> How does the concept of hidden charity align with humility?
>
> **4. Quiz:**
>
> 1. Who said the reward for fasting is charity?
> 2. What is the highest form of giving?
> 3. What does “hidden light” symbolize?

---

### 🕯️ Step 6: Use in Educational Platforms

Once you have generated your `courses/*.txt` files, you can:

* Upload them to **NotebookLM**, **Obsidian**, or **Notion AI** for automated structuring.
* Feed them into **LLM fine-tuning** or **RAG embeddings** for interactive Q&A systems.
* Package them into a **Next.js or Flask frontend** with filters for subject, source, and difficulty.

---

### 🔮 Next Steps

✅ **Phase 1 (Complete):**

* Working Go API with `/search` and `/reindex`.
* Populated SQLite DB with Sefaria + local texts.
* Full-text search across all teachings.

🚧 **Phase 2 (Now):**

* Automated `craft_outline.sh` exports by topic.
* Course & quiz generation pipeline.

💡 **Phase 3 (Future):**

* Web dashboard for managing course subjects.
* Integration with Ollama / NotebookLM for instant outline generation.
* JSON API for “/courses/:topic”.

---

### ✍️ Author

**Jeremy Franklin**
GitHub: [@iamrichmack111](https://github.com/iamrichmack111)
Project: **Jewish Text API – Course Builder**
Created: *October 2025*

---


