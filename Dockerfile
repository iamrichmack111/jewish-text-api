# --- Stage 1: Builder ---
FROM golang:1.24-bookworm AS builder
WORKDIR /app

# Install build deps
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential ca-certificates pkg-config git sqlite3 \
    && rm -rf /var/lib/apt/lists/*

# Copy Go mod files
COPY go.mod go.sum ./
RUN go mod download

# Copy the rest
COPY . .

# Build with CGO and FTS5
RUN CGO_ENABLED=1 go build -tags "fts5" -o jew .

# --- Stage 2: Runtime ---
FROM debian:bookworm-slim
WORKDIR /app

# Install minimal runtime (with sqlite)
RUN apt-get update && apt-get install -y --no-install-recommends \
    sqlite3 bash jq curl \
    && rm -rf /var/lib/apt/lists/*

# Copy binary and database
COPY --from=builder /app/jew /usr/local/bin/jew
COPY teachings.db .
COPY craft_outline.sh .
COPY update_texts.sh .
COPY fts_rebuild.sh .

# Make scripts executable
RUN chmod +x *.sh /usr/local/bin/jew

EXPOSE 8001

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD curl -fsS http://127.0.0.1:8001/health >/dev/null || exit 1
CMD ["/usr/local/bin/jew"]
