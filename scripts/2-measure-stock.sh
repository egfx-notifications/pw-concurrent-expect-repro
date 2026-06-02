#!/usr/bin/env bash
# Step 2 — measure the UNPATCHED (stock) Playwright 1.60.
# Runs the same assertions twice: sequentially (control) and concurrently
# (Promise.all — the real-world pattern). Concurrent should be dramatically
# slower because each poll of each not-yet-visible target renders a full-page
# aria snapshot, and N of them run at once.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -n "${PW_TEST_CONNECT_WS_ENDPOINT:-}" ]; then
	echo "# mode: connect ($PW_TEST_CONNECT_WS_ENDPOINT) | browser: ${REPRO_BROWSER:-firefox}"
else
	echo "# mode: local | browser: ${REPRO_BROWSER:-firefox}"
fi

echo
echo "## sequential (control)"
REPRO_SEQUENTIAL=1 npm test

echo
echo "## concurrent (Promise.all)"
REPRO_SEQUENTIAL=0 npm test
