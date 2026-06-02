#!/usr/bin/env bash
# Step 4 — measure the PATCHED Playwright. The concurrent case should now be
# fast (≈ the sequential control from step 2), confirming the per-poll aria
# snapshot was the cause.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -n "${PW_TEST_CONNECT_WS_ENDPOINT:-}" ]; then
	echo "# mode: connect ($PW_TEST_CONNECT_WS_ENDPOINT) | browser: ${REPRO_BROWSER:-firefox}"
	echo "  (ensure the SERVER bundle was patched — see step 3)"
else
	echo "# mode: local | browser: ${REPRO_BROWSER:-firefox}"
fi

echo
echo "## concurrent (Promise.all), patched"
REPRO_SEQUENTIAL=0 npm test
