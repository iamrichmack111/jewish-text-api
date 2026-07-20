#!/usr/bin/env bash
set -Eeuo pipefail

APP_NAME="jewish-text-api"
MIN_GO_VERSION="1.24"
START_SERVICE=1

usage() {
  cat <<'USAGE'
Usage: bash install.sh [--no-start]

Installs Jewish Text API for the current user on Ubuntu/Debian.

Options:
  --no-start   Install the application and user service without starting it
  -h, --help   Show this help
USAGE
}

while (($#)); do
  case "$1" in
    --no-start) START_SERVICE=0 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

if [[ $EUID -eq 0 ]]; then
  echo "Run this installer as your normal user, not with sudo." >&2
  echo "The script will request sudo only when Ubuntu packages are needed." >&2
  exit 1
fi

SOURCE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$HOME/.local/share/$APP_NAME"
BIN_DIR="$HOME/.local/bin"
CONFIG_DIR="$HOME/.config/$APP_NAME"
SERVICE_DIR="$HOME/.config/systemd/user"
ENV_FILE="$CONFIG_DIR/env"
SERVICE_FILE="$SERVICE_DIR/$APP_NAME.service"
TUI_VENV="$APP_DIR/tui-venv"
TUI_BIN="$TUI_VENV/bin/jewapi-tui"
TUI_LAUNCHER="$BIN_DIR/jewapi-tui"
PORT="${JEW_PORT:-8001}"
BUILD_DIR="$(mktemp -d)"
CONTAINER_ID=""

cleanup() {
  if [[ -n "$CONTAINER_ID" ]]; then
    docker rm -f "$CONTAINER_ID" >/dev/null 2>&1 || true
  fi
  rm -rf "$BUILD_DIR"
}
trap cleanup EXIT
trap 'echo "Installation failed near line $LINENO." >&2' ERR

for required in go.mod jew.go teachings.db fts_rebuild.sh update_texts.sh; do
  if [[ ! -f "$SOURCE_DIR/$required" ]]; then
    echo "Missing required repository file: $required" >&2
    echo "Run this script from the cloned Jewish Text API repository." >&2
    exit 1
  fi
done

if [[ ! -f "$SOURCE_DIR/tui/pyproject.toml" ]]; then
  echo "Missing TUI package: tui/pyproject.toml" >&2
  exit 1
fi

if ! command -v apt-get >/dev/null 2>&1; then
  echo "This installer currently supports Ubuntu and Debian systems." >&2
  exit 1
fi

echo "==> Checking Ubuntu dependencies"
packages=(build-essential ca-certificates curl jq openssl sqlite3 python3 python3-venv)
missing_packages=()
for package in "${packages[@]}"; do
  dpkg-query -W -f='${Status}' "$package" 2>/dev/null | grep -q 'install ok installed' || \
    missing_packages+=("$package")
done

if ((${#missing_packages[@]})); then
  echo "==> Installing: ${missing_packages[*]}"
  sudo apt-get update
  sudo apt-get install -y "${missing_packages[@]}"
fi

build_with_go=0
if command -v go >/dev/null 2>&1; then
  current_go="$(go env GOVERSION 2>/dev/null || true)"
  current_go="${current_go#go}"
  if [[ -n "$current_go" ]] && dpkg --compare-versions "$current_go" ge "$MIN_GO_VERSION"; then
    build_with_go=1
  else
    echo "==> Go ${current_go:-unknown} is older than the required Go $MIN_GO_VERSION"
  fi
fi

if ((build_with_go)); then
  echo "==> Building with Go $(go env GOVERSION)"
  (
    cd "$SOURCE_DIR"
    CGO_ENABLED=1 go build -tags "fts5" -o "$BUILD_DIR/jew" .
  )
elif command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  echo "==> Building with Docker because a suitable Go toolchain was not found"
  docker build -t "$APP_NAME:installer" "$SOURCE_DIR"
  CONTAINER_ID="$(docker create "$APP_NAME:installer")"
  docker cp "$CONTAINER_ID:/usr/local/bin/jew" "$BUILD_DIR/jew"
else
  cat >&2 <<ERROR
A Go $MIN_GO_VERSION+ toolchain or a working Docker installation is required.

Check the current toolchain with:
  go version

Then rerun:
  bash install.sh
ERROR
  exit 1
fi

mkdir -p "$APP_DIR" "$BIN_DIR" "$CONFIG_DIR" "$SERVICE_DIR"

echo "==> Installing Textual TUI"
python3 -m venv "$TUI_VENV"
"$TUI_VENV/bin/python" -m pip install --disable-pip-version-check --upgrade "$SOURCE_DIR/tui"

if [[ -f "$APP_DIR/teachings.db" ]]; then
  echo "==> Preserving existing database: $APP_DIR/teachings.db"
else
  echo "==> Installing database"
  install -m 0644 "$SOURCE_DIR/teachings.db" "$APP_DIR/teachings.db"
fi

install -m 0755 "$BUILD_DIR/jew" "$APP_DIR/jew"
install -m 0755 "$SOURCE_DIR/fts_rebuild.sh" "$APP_DIR/fts_rebuild.sh"
install -m 0755 "$SOURCE_DIR/update_texts.sh" "$APP_DIR/update_texts.sh"

if [[ -f "$SOURCE_DIR/craft_outline.sh" ]]; then
  install -m 0755 "$SOURCE_DIR/craft_outline.sh" "$APP_DIR/craft_outline.sh"
fi

existing_key=""
if [[ -f "$ENV_FILE" ]]; then
  existing_key="$(sed -n 's/^JEW_REINDEX_KEY=//p' "$ENV_FILE" | head -n1)"
fi
if [[ -z "$existing_key" ]]; then
  existing_key="$(openssl rand -hex 32)"
fi

umask 077
cat > "$ENV_FILE" <<ENV
JEW_DB=$APP_DIR/teachings.db
JEW_PORT=$PORT
JEW_REINDEX_KEY=$existing_key
ENV
chmod 600 "$ENV_FILE"

{
  echo '#!/usr/bin/env bash'
  echo 'set -Eeuo pipefail'
  printf 'ENV_FILE=%q\n' "$ENV_FILE"
  printf 'TUI_BIN=%q\n' "$TUI_BIN"
  cat <<'TUI_WRAPPER'

set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a
export JEW_API_URL="${JEW_API_URL:-http://127.0.0.1:${JEW_PORT}}"
exec "$TUI_BIN" "$@"
TUI_WRAPPER
} > "$TUI_LAUNCHER"
chmod 0755 "$TUI_LAUNCHER"

{
  echo '#!/usr/bin/env bash'
  echo 'set -Eeuo pipefail'
  printf 'APP_DIR=%q\n' "$APP_DIR"
  printf 'ENV_FILE=%q\n' "$ENV_FILE"
  printf 'SERVICE=%q\n' "$APP_NAME.service"
  printf 'TUI_LAUNCHER=%q\n' "$TUI_LAUNCHER"
  cat <<'WRAPPER'

load_env() {
  set -a
  source "$ENV_FILE"
  set +a
}

usage() {
  cat <<'HELP'
Usage: jewapi <command> [arguments]

Commands:
  status              Show service status
  start               Start the API service
  stop                Stop the API service
  restart             Restart the API service
  logs                Follow service logs
  health              Check the health endpoint
  tui                 Open the Textual interface
  search <words...>   Search the installed database
  reindex             Start an authenticated FTS rebuild
  update-texts        Import configured texts and rebuild FTS
  serve               Run the API in the foreground
HELP
}

command="${1:-help}"
shift || true

case "$command" in
  start|stop|restart)
    systemctl --user "$command" "$SERVICE"
    ;;
  status)
    systemctl --user status "$SERVICE" --no-pager || true
    ;;
  logs)
    journalctl --user -u "$SERVICE" -f
    ;;
  health)
    load_env
    curl -fsS "http://127.0.0.1:${JEW_PORT}/health"
    ;;
  search)
    load_env
    if (($# == 0)); then
      echo "Usage: jewapi search <words...>" >&2
      exit 2
    fi
    term="$*"
    encoded="$(printf '%s' "$term" | jq -sRr @uri)"
    curl -fsS "http://127.0.0.1:${JEW_PORT}/search/${encoded}" | jq .
    ;;
  tui)
    exec "$TUI_LAUNCHER" "$@"
    ;;
  reindex)
    load_env
    curl -fsS -X POST \
      -H "Authorization: Bearer ${JEW_REINDEX_KEY}" \
      "http://127.0.0.1:${JEW_PORT}/reindex" | jq .
    ;;
  update-texts)
    load_env
    cd "$APP_DIR"
    exec ./update_texts.sh
    ;;
  serve)
    load_env
    cd "$APP_DIR"
    exec ./jew
    ;;
  help|-h|--help)
    usage
    ;;
  *)
    echo "Unknown command: $command" >&2
    usage >&2
    exit 2
    ;;
esac
WRAPPER
} > "$BIN_DIR/jewapi"
chmod 0755 "$BIN_DIR/jewapi"

cat > "$SERVICE_FILE" <<SERVICE
[Unit]
Description=Jewish Text API
Documentation=https://github.com/iamrichmack111/jewish-text-api
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=$APP_DIR
EnvironmentFile=$ENV_FILE
ExecStart=$APP_DIR/jew
Restart=on-failure
RestartSec=3
NoNewPrivileges=true
PrivateTmp=true

[Install]
WantedBy=default.target
SERVICE

profile_line='export PATH="$HOME/.local/bin:$PATH"'
touch "$HOME/.profile"
grep -qxF "$profile_line" "$HOME/.profile" || printf '\n%s\n' "$profile_line" >> "$HOME/.profile"

started=0
if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
  systemctl --user daemon-reload
  systemctl --user enable "$APP_NAME.service" >/dev/null

  if systemctl --user is-active --quiet "$APP_NAME.service"; then
    echo "==> Restarting existing service"
    systemctl --user restart "$APP_NAME.service"
    started=1
  elif ((START_SERVICE == 0)); then
    echo "==> Service installed but not started (--no-start)"
  elif ss -ltn 2>/dev/null | awk '{print $4}' | grep -Eq ":${PORT}$"; then
    echo "==> Port $PORT is already in use; service installed but not started"
  else
    echo "==> Starting service"
    systemctl --user start "$APP_NAME.service"
    started=1
  fi
else
  echo "==> User systemd is unavailable; run 'jewapi serve' to start in the foreground"
fi

if ((started)); then
  echo "==> Waiting for health check"
  healthy=0
  for _ in {1..30}; do
    if curl -fsS "http://127.0.0.1:${PORT}/health" >/dev/null 2>&1; then
      healthy=1
      break
    fi
    sleep 1
  done

  if ((healthy)); then
    echo "==> Health check passed"
  else
    echo "The service did not become healthy. Recent logs:" >&2
    journalctl --user -u "$APP_NAME.service" -n 30 --no-pager >&2 || true
    exit 1
  fi
fi

cat <<DONE

Jewish Text API installed successfully.

Application: $APP_DIR
Configuration: $ENV_FILE
Command: $BIN_DIR/jewapi
API: http://127.0.0.1:$PORT

Open a new terminal or run:
  export PATH="\$HOME/.local/bin:\$PATH"

Useful commands:
  jewapi status
  jewapi health
  jewapi search charity
  jewapi tui
  jewapi logs
DONE
