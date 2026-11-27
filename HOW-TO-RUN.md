To manage Sure in production mode on your Mac, create a sure-prod.sh script in the root of your sure repository that handles building, starting, stopping, and checking background processes.

1. Create the Script

Run this in your sure project directory to create and make the script executable:
bash
cat << 'EOF' > sure-prod.sh
#!/usr/bin/env bash
set -e

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$APP_DIR"

PID_DIR="$APP_DIR/tmp/pids"
LOG_DIR="$APP_DIR/log"
PUMA_PID="$PID_DIR/puma-prod.pid"
SIDEKIQ_PID="$PID_DIR/sidekiq-prod.pid"

mkdir -p "$PID_DIR" "$LOG_DIR"

export RAILS_ENV=production
export RAILS_SERVE_STATIC_FILES=true
export DISABLE_SSL=true

ensure_services() {
  echo "Checking PostgreSQL and Redis..."
  brew services start postgresql >/dev/null 2>&1 || true
  brew services start redis >/dev/null 2>&1 || true
}

ensure_secret() {
  if ! grep -q "^SECRET_KEY_BASE=" .env 2>/dev/null || grep -q "^SECRET_KEY_BASE=$" .env 2>/dev/null; then
    echo "Generating SECRET_KEY_BASE in .env..."
    SECRET=$(bin/rails secret)
    echo "" >> .env
    echo "SECRET_KEY_BASE=$SECRET" >> .env
  fi
}

build_app() {
  echo "Preparing production database..."
  bin/rails db:prepare
  echo "Precompiling assets..."
  bin/rails assets:precompile
}

start_app() {
  ensure_services
  ensure_secret

  if [ -f "$PUMA_PID" ] && kill -0 "$(cat "$PUMA_PID")" 2>/dev/null; then
    echo "Sure web server is already running (PID: $(cat "$PUMA_PID"))."
  else
    echo "Starting Puma (production) on http://localhost:3000..."
    nohup bundle exec puma -e production -p 3000 --pidfile "$PUMA_PID" > "$LOG_DIR/puma-prod.log" 2>&1 &
  fi

  if [ -f "$SIDEKIQ_PID" ] && kill -0 "$(cat "$SIDEKIQ_PID")" 2>/dev/null; then
    echo "Sidekiq is already running (PID: $(cat "$SIDEKIQ_PID"))."
  else
    echo "Starting Sidekiq (production)..."
    nohup bundle exec sidekiq -e production > "$LOG_DIR/sidekiq-prod.log" 2>&1 &
    echo $! > "$SIDEKIQ_PID"
  fi

  echo "Sure production mode is up at http://localhost:3000"
}

stop_app() {
  if [ -f "$PUMA_PID" ]; then
    PID=$(cat "$PUMA_PID")
    if kill -0 "$PID" 2>/dev/null; then
      echo "Stopping Puma (PID: $PID)..."
      kill -TERM "$PID"
    fi
    rm -f "$PUMA_PID"
  else
    echo "Puma is not running."
  fi

  if [ -f "$SIDEKIQ_PID" ]; then
    PID=$(cat "$SIDEKIQ_PID")
    if kill -0 "$PID" 2>/dev/null; then
      echo "Stopping Sidekiq (PID: $PID)..."
      kill -TERM "$PID"
    fi
    rm -f "$SIDEKIQ_PID"
  else
    echo "Sidekiq is not running."
  fi

  echo "Sure production mode stopped."
}

status_app() {
  echo "--- Sure Production Status ---"
  if [ -f "$PUMA_PID" ] && kill -0 "$(cat "$PUMA_PID")" 2>/dev/null; then
    echo "Puma:    RUNNING (PID: $(cat "$PUMA_PID"))"
  else
    echo "Puma:    STOPPED"
  fi

  if [ -f "$SIDEKIQ_PID" ] && kill -0 "$(cat "$SIDEKIQ_PID")" 2>/dev/null; then
    echo "Sidekiq: RUNNING (PID: $(cat "$SIDEKIQ_PID"))"
  else
    echo "Sidekiq: STOPPED"
  fi
}

case "$1" in
  build)
    ensure_services
    ensure_secret
    build_app
    ;;
  start)
    start_app
    ;;
  stop)
    stop_app
    ;;
  restart)
    stop_app
    sleep 2
    start_app
    ;;
  deploy)
    stop_app
    build_app
    start_app
    ;;
  status)
    status_app
    ;;
  *)
    echo "Usage: ./sure-prod.sh {build|start|stop|restart|deploy|status}"
    exit 1
    ;;
esac
EOF

chmod +x sure-prod.sh
Hãy thận trọng khi sử dụng mã.

2. How to Use It

• First-time build & launch:bash
./sure-prod.sh deploy
Hãy thận trọng khi sử dụng mã.
• Start production server:bash
./sure-prod.sh start
Hãy thận trọng khi sử dụng mã.
• Stop production server:bash
./sure-prod.sh stop
Hãy thận trọng khi sử dụng mã.
• Check status or read logs:bash
./sure-prod.sh status
tail -f log/puma-prod.log log/sidekiq-prod.log
Hãy thận trọng khi sử dụng mã.
(Note: The script leaves PostgreSQL and Redis running via Homebrew so you don't disrupt other local work; if you want them stopped too, run brew services stop postgresql redis.)
If you want, I can:
• Modify the script to auto-start on Mac login using a macOS launchd plist
• Add custom port or HTTPS reverse proxy settings (Caddy/Nginx)
• Adapt this into a Docker Compose script instead
