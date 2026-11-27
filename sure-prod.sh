#!/usr/bin/env bash
set -e

APP_DIR="$(cd "$(dirname "${BASH_SOURCE}")" && pwd)"
cd "$APP_DIR"

PID_DIR="$APP_DIR/tmp/pids"
LOG_DIR="$APP_DIR/log"
PUMA_PID="$PID_DIR/puma-prod.pid"
SIDEKIQ_PID="$PID_DIR/sidekiq-prod.pid"

mkdir -p "$PID_DIR" "$LOG_DIR"

ensure_services() {
  echo "Checking PostgreSQL and Redis..."
  brew services start postgresql >/dev/null 2>&1 || true
  brew services start redis >/dev/null 2>&1 || true
}

load_env() {
  touch .env

  # Generate SECRET_KEY_BASE if missing or empty
  if ! grep -Eq "^SECRET_KEY_BASE=.+" .env; then
    echo "Generating SECRET_KEY_BASE in .env..."
    SECRET=$(RAILS_ENV=development bin/rails secret)
    sed -i '' '/^SECRET_KEY_BASE=/d' .env
    printf "\nSECRET_KEY_BASE=%s\n" "$SECRET" >> .env
  fi

  # Export all variables from .env into the current shell
  set -a
  source .env
  set +a

  export RAILS_ENV=production
  export RAILS_SERVE_STATIC_FILES=true
  export RAILS_FORCE_SSL=false
  export RAILS_ASSUME_SSL=false
}

build_app() {
  echo "Preparing production database..."
  bin/rails db:prepare
  echo "Precompiling assets..."
  bin/rails assets:precompile
}

start_app() {
  ensure_services
  load_env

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
    load_env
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
    ensure_services
    load_env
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
