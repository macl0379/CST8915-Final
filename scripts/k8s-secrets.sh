#!/usr/bin/env bash
# From central repo. .env must contain Azure Mongo URI; never print secrets.
set -euo pipefail
[ -f .env ] || { echo 'Missing .env' >&2; exit 1; }
set -a
source ./.env
set +a
case "$MONGO_URI" in mongodb://mongodb:*|mongodb://localhost:*|mongodb://127.0.0.1:*) echo 'Use managed Cosmos MongoDB connection string first' >&2; exit 1;; esac
for key in MONGO_URI SERVICE_BUS_SEND_CONNECTION_STRING SERVICE_BUS_LISTEN_CONNECTION_STRING EVENT_HUB_CONNECTION_STRING AZURE_STORAGE_CONNECTION_STRING; do
  [ -n "${!key:-}" ] || { echo "Missing $key" >&2; exit 1; }
done
# Pipe into kubectl apply; no manifest containing live keys is saved.
kubectl -n bestbuy create secret generic product-secret --from-literal=MONGO_URI="$MONGO_URI" --dry-run=client -o yaml | kubectl apply -f -
kubectl -n bestbuy create secret generic order-secret --from-literal=SERVICE_BUS_SEND_CONNECTION_STRING="$SERVICE_BUS_SEND_CONNECTION_STRING" --dry-run=client -o yaml | kubectl apply -f -
kubectl -n bestbuy create secret generic makeline-secret --from-literal=ORDER_DB_URI="$MONGO_URI" --from-literal=SERVICE_BUS_LISTEN_CONNECTION_STRING="$SERVICE_BUS_LISTEN_CONNECTION_STRING" --from-literal=EVENT_HUB_CONNECTION_STRING="$EVENT_HUB_CONNECTION_STRING" --dry-run=client -o yaml | kubectl apply -f -
kubectl -n bestbuy create secret generic analytics-secret --from-literal=AZURE_STORAGE_CONNECTION_STRING="$AZURE_STORAGE_CONNECTION_STRING" --dry-run=client -o yaml | kubectl apply -f -
