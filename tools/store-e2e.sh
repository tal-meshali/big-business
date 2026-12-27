#!/usr/bin/env bash
# Runs the purchase tests (server/e2e/store.mjs and client/tests/e2e_shop.gd)
# against a Nakama of their own, started here next to a stand-in for
# RevenueCat. Needs a Postgres with the Nakama schema (nakama migrate up) and
# a built runtime (cd server && npm run build).
#   NAKAMA=<nakama binary> DB=<user:password@host:port/name> [GODOT=<godot>] tools/store-e2e.sh
# Without GODOT only the server half runs.
set -euo pipefail
cd "$(dirname "$0")/.."
NAKAMA=${NAKAMA:-nakama}
DB=${DB:-postgres:localdb@127.0.0.1:5432/nakama}
PORT=7450
STORE_PORT=18080
work=$(mktemp -d)
mkdir -p "$work/modules"
cp server/build/index.js "$work/modules/"
pids=()
trap 'kill "${pids[@]}" 2>/dev/null || true; rm -rf "$work"' EXIT

node server/e2e/fake_revenuecat.mjs $STORE_PORT & pids+=($!)
"$NAKAMA" --config server/local.yml --name store-e2e --data_dir "$work" --runtime.path "$work/modules" \
  --database.address "$DB" --socket.port $PORT --console.port $((PORT + 1)) \
  --runtime.env "REVENUECAT_API_KEY=sk_e2e" \
  --runtime.env "REVENUECAT_API_URL=http://127.0.0.1:$STORE_PORT/v1/subscribers/" \
  --runtime.env "REVENUECAT_WEBHOOK_AUTH=local-webhook-secret" > "$work/nakama.log" 2>&1 & pids+=($!)
for _ in $(seq 1 60); do curl -sf "http://127.0.0.1:$PORT/" > /dev/null && break; sleep 0.5; done

if ! (cd server && NAKAMA_PORT=$PORT FAKE_STORE="http://127.0.0.1:$STORE_PORT" node e2e/store.mjs); then
  grep -v "Registered JavaScript" "$work/nakama.log" | tail -n 40
  exit 1
fi
if [ -n "${GODOT:-}" ]; then
  # A settings folder of its own, so the test's account and address stay out of the player's.
  XDG_DATA_HOME="$work/godot" "$GODOT" --headless --path client --script res://tests/e2e_shop.gd -- "127.0.0.1:$PORT" "http://127.0.0.1:$STORE_PORT"
fi
