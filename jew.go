package main

import (
	"database/sql"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"os"
	"os/exec"
	"strings"

	_ "github.com/mattn/go-sqlite3"
)

type SearchResult struct {
	Table string `json:"table"`
	ID    int    `json:"id"`
	Text  string `json:"text"`
}

type SearchResponse struct {
	Query   string         `json:"query"`
	Results []SearchResult `json:"results"`
	Message string         `json:"message,omitempty"`
}

// ensureFTS checks that the full-text index exists and has rows; if not, rebuilds it.
func ensureFTS(dbPath string) {
	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		log.Fatalf("❌ Failed to open DB: %v", err)
	}
	defer db.Close()

	var count int
	err = db.QueryRow(`SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='all_texts_fts';`).Scan(&count)
	if err != nil {
		log.Printf("⚠️ Could not check FTS existence: %v", err)
	}

	if count == 0 {
		log.Println("🧱 No FTS table found — running fts_rebuild.sh ...")
		runRebuildScript()
	} else {
		err = db.QueryRow(`SELECT COUNT(*) FROM all_texts_fts;`).Scan(&count)
		if err != nil {
			log.Fatalf("❌ Failed to count FTS rows: %v", err)
		}
		if count == 0 {
			log.Println("🧱 FTS table exists but is empty — rebuilding ...")
			runRebuildScript()
		} else {
			log.Printf("✅ FTS index already contains %d entries.\n", count)
		}
	}
}

// runRebuildScript executes the external rebuild script.
func runRebuildScript() {
	cmd := exec.Command("bash", "fts_rebuild.sh")
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	if err := cmd.Run(); err != nil {
		log.Fatalf("❌ Failed to rebuild FTS index: %v", err)
	}
}

func handleSearch(w http.ResponseWriter, r *http.Request, db *sql.DB) {
	term := strings.TrimPrefix(r.URL.Path, "/search/")
	term = strings.TrimSpace(term)
	if term == "" {
		http.Error(w, "missing search term", http.StatusBadRequest)
		return
	}

	query := `
		SELECT table_name, doc_id, text
		FROM all_texts_fts
		WHERE all_texts_fts MATCH ?
		LIMIT 50;
	`

	rows, err := db.Query(query, term)
	if err != nil {
		http.Error(w, fmt.Sprintf("query failed: %v", err), http.StatusInternalServerError)
		return
	}
	defer rows.Close()

	var results []SearchResult
	for rows.Next() {
		var res SearchResult
		if err := rows.Scan(&res.Table, &res.ID, &res.Text); err != nil {
			log.Println("scan error:", err)
			continue
		}
		results = append(results, res)
	}

	resp := SearchResponse{Query: term, Results: results}
	if len(results) == 0 {
		resp.Message = "No results found"
	}

	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(resp)
}

// handleReindex triggers the FTS rebuild script live.
func handleReindex(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	log.Println("🔁 Rebuilding FTS index via /reindex endpoint ...")

	go runRebuildScript()

	json.NewEncoder(w).Encode(map[string]string{
		"status":  "reindex started",
		"message": "The FTS index is being rebuilt in the background.",
	})
}

func main() {
	dbPath := "teachings.db"
	ensureFTS(dbPath)

	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		log.Fatalf("❌ Failed to open DB: %v", err)
	}
	defer db.Close()

	http.HandleFunc("/search/", func(w http.ResponseWriter, r *http.Request) {
		handleSearch(w, r, db)
	})

	http.HandleFunc("/reindex", handleReindex)

	port := 8000
	fmt.Printf("🌐 Serving on http://localhost:%d ...\n", port)
	log.Fatal(http.ListenAndServe(fmt.Sprintf(":%d", port), nil))
}

