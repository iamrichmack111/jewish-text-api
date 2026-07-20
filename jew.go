package main

import (
	"crypto/subtle"
	"database/sql"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"sync/atomic"

	_ "modernc.org/sqlite"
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

var reindexing atomic.Bool

func writeJSON(w http.ResponseWriter, status int, value any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	if err := json.NewEncoder(w).Encode(value); err != nil {
		log.Printf("encode response: %v", err)
	}
}

func runRebuildScript(dbPath string) error {
	cmd := exec.Command("bash", "fts_rebuild.sh")
	cmd.Env = append(os.Environ(), "JEW_DB="+dbPath)
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	if err := cmd.Run(); err != nil {
		return fmt.Errorf("run fts_rebuild.sh: %w", err)
	}
	return nil
}

func ensureFTS(dbPath string) error {
	db, err := sql.Open("sqlite", dbPath)
	if err != nil {
		return fmt.Errorf("open database: %w", err)
	}
	defer db.Close()

	var exists int
	if err := db.QueryRow(`
		SELECT COUNT(*)
		FROM sqlite_master
		WHERE type='table' AND name='all_texts_fts'
	`).Scan(&exists); err != nil {
		return fmt.Errorf("check FTS table: %w", err)
	}

	if exists == 0 {
		log.Println("FTS table is missing; rebuilding")
		return runRebuildScript(dbPath)
	}

	var count int
	if err := db.QueryRow(`SELECT COUNT(*) FROM all_texts_fts`).Scan(&count); err != nil {
		log.Printf("FTS count failed; rebuilding: %v", err)
		return runRebuildScript(dbPath)
	}
	if count == 0 {
		log.Println("FTS table is empty; rebuilding")
		return runRebuildScript(dbPath)
	}

	log.Printf("FTS index contains %d entries", count)
	return nil
}

func handleSearch(w http.ResponseWriter, r *http.Request, db *sql.DB) {
	if r.Method != http.MethodGet {
		w.Header().Set("Allow", http.MethodGet)
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}

	term := strings.TrimSpace(strings.TrimPrefix(r.URL.Path, "/search/"))
	if term == "" {
		http.Error(w, "missing search term", http.StatusBadRequest)
		return
	}

	rows, err := db.QueryContext(r.Context(), `
		SELECT table_name, doc_id, text
		FROM all_texts_fts
		WHERE all_texts_fts MATCH ?
		LIMIT 50
	`, term)
	if err != nil {
		http.Error(w, fmt.Sprintf("query failed: %v", err), http.StatusBadRequest)
		return
	}
	defer rows.Close()

	results := make([]SearchResult, 0)
	for rows.Next() {
		var result SearchResult
		if err := rows.Scan(&result.Table, &result.ID, &result.Text); err != nil {
			log.Printf("scan result: %v", err)
			continue
		}
		results = append(results, result)
	}
	if err := rows.Err(); err != nil {
		http.Error(w, "failed while reading results", http.StatusInternalServerError)
		return
	}

	response := SearchResponse{Query: term, Results: results}
	if len(results) == 0 {
		response.Message = "No results found"
	}
	writeJSON(w, http.StatusOK, response)
}

func reindexAuthorized(r *http.Request, configuredKey string) bool {
	if configuredKey == "" {
		return false
	}

	provided := strings.TrimSpace(r.Header.Get("X-Reindex-Key"))
	if provided == "" {
		provided = strings.TrimSpace(strings.TrimPrefix(r.Header.Get("Authorization"), "Bearer "))
	}
	if len(provided) != len(configuredKey) {
		return false
	}
	return subtle.ConstantTimeCompare([]byte(provided), []byte(configuredKey)) == 1
}

func handleReindex(w http.ResponseWriter, r *http.Request, dbPath, reindexKey string) {
	if r.Method != http.MethodPost {
		w.Header().Set("Allow", http.MethodPost)
		writeJSON(w, http.StatusMethodNotAllowed, map[string]string{"error": "use POST for reindexing"})
		return
	}
	if reindexKey == "" {
		writeJSON(w, http.StatusServiceUnavailable, map[string]string{"error": "reindex endpoint disabled; set JEW_REINDEX_KEY"})
		return
	}
	if !reindexAuthorized(r, reindexKey) {
		writeJSON(w, http.StatusForbidden, map[string]string{"error": "invalid reindex key"})
		return
	}
	if !reindexing.CompareAndSwap(false, true) {
		writeJSON(w, http.StatusConflict, map[string]string{"error": "reindex already running"})
		return
	}

	go func() {
		defer reindexing.Store(false)
		log.Println("rebuilding FTS index")
		if err := runRebuildScript(dbPath); err != nil {
			log.Printf("FTS rebuild failed: %v", err)
			return
		}
		log.Println("FTS rebuild completed")
	}()

	writeJSON(w, http.StatusAccepted, map[string]string{
		"status":  "reindex started",
		"message": "FTS index rebuild is running in the background",
	})
}

func handleHealth(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		w.Header().Set("Allow", http.MethodGet)
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write([]byte("OK\n"))
}

func main() {
	dbPath := strings.TrimSpace(os.Getenv("JEW_DB"))
	if dbPath == "" {
		dbPath = "teachings.db"
	}

	port := 8001
	if value := strings.TrimSpace(os.Getenv("JEW_PORT")); value != "" {
		parsed, err := strconv.Atoi(value)
		if err != nil || parsed < 1 || parsed > 65535 {
			log.Fatalf("invalid JEW_PORT %q", value)
		}
		port = parsed
	}

	if err := ensureFTS(dbPath); err != nil {
		log.Fatalf("initialize FTS: %v", err)
	}

	db, err := sql.Open("sqlite", dbPath)
	if err != nil {
		log.Fatalf("open database: %v", err)
	}
	defer db.Close()

	db.SetMaxOpenConns(1)
	if _, err := db.Exec(`PRAGMA busy_timeout = 5000`); err != nil {
		log.Fatalf("configure database: %v", err)
	}
	if err := db.Ping(); err != nil {
		log.Fatalf("connect to database: %v", err)
	}

	reindexKey := os.Getenv("JEW_REINDEX_KEY")
	http.HandleFunc("/search/", func(w http.ResponseWriter, r *http.Request) {
		handleSearch(w, r, db)
	})
	http.HandleFunc("/reindex", func(w http.ResponseWriter, r *http.Request) {
		handleReindex(w, r, dbPath, reindexKey)
	})
	http.HandleFunc("/health", handleHealth)

	addr := fmt.Sprintf("0.0.0.0:%d", port)
	log.Printf("Jewish Text API running on %s (DB: %s)", addr, dbPath)
	log.Fatal(http.ListenAndServe(addr, nil))
}
