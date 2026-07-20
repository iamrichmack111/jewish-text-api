# Jewish Text API

[![CI](https://github.com/iamrichmack111/jewish-text-api/actions/workflows/ci.yml/badge.svg)](https://github.com/iamrichmack111/jewish-text-api/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/iamrichmack111/jewish-text-api)](https://github.com/iamrichmack111/jewish-text-api/releases)
[![Go](https://img.shields.io/badge/Go-1.24%2B-00ADD8?logo=go)](https://go.dev/)
[![SQLite](https://img.shields.io/badge/SQLite-FTS5-003B57?logo=sqlite)](https://www.sqlite.org/fts5.html)
[![Docker](https://img.shields.io/badge/Docker-ready-2496ED?logo=docker)](https://www.docker.com/)

## Terminal demonstration

![Jewish Text API terminal demonstration](docs/images/jewish-text-api-demo.png)

*Health check, full-text search results, and Docker health status on Ubuntu.*

A self-hosted Go API for searching and studying Jewish texts with SQLite FTS5. The project includes a keyboard-first Textual interface, a Sefaria importer, automatic FTS recovery, authenticated live reindexing, Docker support, and an Ubuntu installer.

**Author:** Jeremy Franklin ([@iamrichmack111](https://github.com/iamrichmack111))
**Default database:** `teachings.db`
**Default port:** `8001`

## Features

- Fast full-text search across the unified `all_texts_fts` index.
- Search results include the source table, document ID, and text.
- Automatic FTS rebuild when the index is missing or empty.
- Protected `POST /reindex` endpoint with a bearer key.
- Single-flight reindex protection to prevent overlapping rebuilds.
- Sefaria text importer with English-first and Hebrew fallback handling.
- Docker, Docker Compose, health checks, and GitHub Actions CI.
- User-level Ubuntu/Debian installer with a `jewapi` management command.
- Optional keyboard-first Textual TUI that uses the HTTP API rather than opening SQLite directly.

## Quick install on Ubuntu

The installer uses Go 1.24+ when available and can fall back to Docker for the build. It installs missing Ubuntu build dependencies, preserves an existing installed database, generates a private reindex key, and creates a user systemd service.

```bash
git clone https://github.com/iamrichmack111/jewish-text-api.git
cd jewish-text-api
bash install.sh
```

Open a new terminal, or refresh the current shell:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

Test the installation:

```bash
jewapi health
jewapi search charity
jewapi tui
jewapi status
```

### Installed locations

| Item | Location |
|---|---|
| Application | `~/.local/share/jewish-text-api/` |
| Database | `~/.local/share/jewish-text-api/teachings.db` |
| Configuration | `~/.config/jewish-text-api/env` |
| User service | `~/.config/systemd/user/jewish-text-api.service` |
| Command | `~/.local/bin/jewapi` |
| TUI command | `~/.local/bin/jewapi-tui` |
| TUI environment | `~/.local/share/jewish-text-api/tui-venv/` |

## `jewapi` commands

```text
jewapi status
jewapi start
jewapi stop
jewapi restart
jewapi logs
jewapi health
jewapi tui
jewapi search <words...>
jewapi reindex
jewapi update-texts
jewapi serve
```

`jewapi serve` runs the server in the foreground. Stop the user service first if it is already using port `8001`.

## Terminal user interface

The optional TUI is an API client, not a second database application. Searches, health checks, and reindex requests go through the Go service at `http://127.0.0.1:8001` by default.

<!-- tui-screenshots:start -->
### Screenshots

#### Search and study

![Jewish Text API TUI search results with source references and search history](docs/images/jewish-text-api-tui-search.png)

<table>
  <tr>
    <td width="50%" align="center"><strong>Passage reader</strong></td>
    <td width="50%" align="center"><strong>Administration</strong></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/jewish-text-api-tui-reader.png" alt="Jewish Text API TUI passage reader"></td>
    <td width="50%"><img src="docs/images/jewish-text-api-tui-admin.png" alt="Jewish Text API TUI health check and reindex administration"></td>
  </tr>
</table>
<!-- tui-screenshots:end -->

Launch it after installation:

```bash
jewapi tui
```

The direct command is also installed:

```bash
jewapi-tui
```

Main views:

- **Search:** query input, result table, previews, and session history.
- **Reader:** full passage view with clipboard copy and Markdown export.
- **Admin:** API health checks, authenticated FTS reindexing, and activity logs.
- **About:** keyboard shortcuts and connection details.

Keyboard shortcuts:

| Key | Action |
|---|---|
| `/` | Focus the search input |
| `Enter` | Open the highlighted passage |
| `Esc` | Return to search results |
| `c` | Copy the selected passage |
| `e` | Export the selected passage as Markdown |
| `h` | Run an API health check |
| `Ctrl+R` | Request an authenticated FTS rebuild |
| `1`–`4` | Switch tabs |
| `q` | Quit |

Exports are saved under:

```text
~/.local/share/jewish-text-api/exports/
```

For development without running the full installer:

```bash
python3 -m venv .venv-tui
.venv-tui/bin/python -m pip install -e ./tui

export JEW_API_URL=http://127.0.0.1:8001
export JEW_REINDEX_KEY="your-local-key"

.venv-tui/bin/jewapi-tui
```

## Docker Compose

Create a private reindex key and start the service:

```bash
test -f .env || \
  printf 'JEW_REINDEX_KEY=%s\n' "$(openssl rand -hex 32)" > .env

chmod 600 .env
docker compose up -d --build
```

Verify the container:

```bash
docker compose ps
curl -s http://127.0.0.1:8001/health
curl -s http://127.0.0.1:8001/search/charity | jq .
```

Follow logs or stop the stack:

```bash
docker compose logs -f
docker compose down
```

## API reference

### Health check

```http
GET /health
```

```bash
curl -i http://127.0.0.1:8001/health
```

Successful response:

```text
HTTP/1.1 200 OK

OK
```

### Search

```http
GET /search/{term}
```

Examples:

```bash
curl -s http://127.0.0.1:8001/search/charity | jq .
curl -s http://127.0.0.1:8001/search/repentance | jq .
curl -s http://127.0.0.1:8001/search/righteous%20man | jq .
```

Example response:

```json
{
  "query": "charity",
  "results": [
    {
      "table": "sayings",
      "id": 13,
      "text": "There are four types of charity givers..."
    },
    {
      "table": "berakhot_6b",
      "id": 15,
      "text": "The primary reward for fasting is for the charity given to the poor..."
    }
  ]
}
```

The server currently returns up to 50 matching rows.

### Rebuild the FTS index

```http
POST /reindex
Authorization: Bearer <JEW_REINDEX_KEY>
```

With a source checkout:

```bash
set -a
source .env
set +a

curl -s -X POST \
  -H "Authorization: Bearer $JEW_REINDEX_KEY" \
  http://127.0.0.1:8001/reindex | jq .
```

Successful response:

```json
{
  "message": "FTS index rebuild is running in the background",
  "status": "reindex started"
}
```

A second request while rebuilding returns `409 Conflict`. Requests without a valid key return `403 Forbidden`.

## Updating texts

Run the configured Sefaria importer from an installed copy:

```bash
jewapi update-texts
```

Or from the repository:

```bash
set -a
source .env
set +a

./update_texts.sh
```

The importer:

1. Downloads configured text references from the Sefaria API.
2. Selects English text and falls back to Hebrew when necessary.
3. Removes HTML from imported content.
4. Inserts normalized text into SQLite tables.
5. Removes empty imported tables.
6. Requests an authenticated reindex or rebuilds FTS locally.

## Configuration

| Variable | Default | Purpose |
|---|---|---|
| `JEW_DB` | `teachings.db` | SQLite database path |
| `JEW_PORT` | `8001` | HTTP listen port |
| `JEW_REINDEX_KEY` | unset | Enables and protects `POST /reindex` |
| `REINDEX_URL` | `http://localhost:8001/reindex` | Endpoint used by `update_texts.sh` |

Keep `.env` and `~/.config/jewish-text-api/env` private. Do not commit either file.

## Native development

Requirements:

- Go 1.24 or newer
- GCC/build tools
- SQLite 3 with FTS5
- `curl`, `jq`, and Bash

Ubuntu dependencies:

```bash
sudo apt update
sudo apt install -y build-essential ca-certificates curl jq openssl sqlite3
```

Build and run:

```bash
gofmt -w jew.go
go mod download
go vet ./...
go test -race ./...
CGO_ENABLED=1 go build -tags "fts5" -o jew .

export JEW_DB="$PWD/teachings.db"
export JEW_PORT=8001
export JEW_REINDEX_KEY="$(openssl rand -hex 32)"

./jew
```

In another terminal:

```bash
curl -s http://127.0.0.1:8001/health
curl -s http://127.0.0.1:8001/search/charity | jq .
```

## Project layout

| Path | Purpose |
|---|---|
| `jew.go` | Go HTTP API server |
| `teachings.db` | SQLite text database and FTS index |
| `fts_rebuild.sh` | Rebuilds the unified FTS5 index |
| `update_texts.sh` | Imports configured Sefaria texts |
| `craft_outline.sh` | Course/outline utility |
| `Dockerfile` | Multi-stage production image |
| `docker-compose.yml` | Local container deployment |
| `tui/` | Textual API client package and tests |
| `docs/images/` | README screenshots |
| `CHANGELOG.md` | Version history and release notes |
| `VERSION` | Release version source of truth |
| `install.sh` | Ubuntu/Debian user installer with TUI setup |
| `.github/workflows/ci.yml` | Formatting, vet, test, build, and image checks |

## Releases

Version tags matching `v*.*.*` trigger the release workflow. The workflow verifies the Go API and Textual client, builds the Linux AMD64 API binary and Python TUI packages, generates SHA-256 checksums, and publishes the assets to GitHub Releases.

The project version is stored in `VERSION`. The release tag must match it exactly, including the leading `v` on the tag.

```bash
git tag -a v1.1.0 -m "Jewish Text API v1.1.0"
git push origin v1.1.0
```

## CI checks

GitHub Actions verifies:

```bash
test -z "$(gofmt -l .)"
go vet ./...
go test -race ./...
go build -o jew .
docker build -t jewish-text-api:ci .
```

## Security notes

- Keep `JEW_REINDEX_KEY` secret.
- Expose `/reindex` only through a trusted network or authenticated reverse proxy.
- Do not publish the SQLite database if it contains private additions.
- Run the API as an unprivileged user.
- Place TLS termination in front of the API before exposing it publicly.

## Data and attribution

Imported text availability, licensing, and attribution requirements depend on Sefaria and the underlying source editions. Review the applicable source information before redistributing imported data.

## Author

**Jeremy Franklin**
GitHub: [@iamrichmack111](https://github.com/iamrichmack111)
