#!/usr/bin/env bash
# Step 1 — install dependencies.
#
# Local mode (default): installs @playwright/test 1.60.0 AND the browser, so
#   Playwright launches it on this machine.
# Connect mode: set PW_TEST_CONNECT_WS_ENDPOINT to a `playwright run-server`
#   ws:// endpoint. Browsers run on the server, so we skip the local download.
#   The server's Playwright version MUST match (1.60.0).
set -euo pipefail
cd "$(dirname "$0")/.."

BROWSER="${REPRO_BROWSER:-firefox}"

if [ -n "${PW_TEST_CONNECT_WS_ENDPOINT:-}" ]; then
	echo "connect mode -> $PW_TEST_CONNECT_WS_ENDPOINT (browsers run on the server)"
	PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm install
else
	echo "local mode (default) -> will install browser '$BROWSER'"
	npm install
	npx playwright install "$BROWSER"
fi
echo "done."
