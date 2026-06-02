#!/usr/bin/env bash
# Step 5 — restore the original (stock) Playwright bundle from the step-3 backup.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -n "${PW_TEST_CONNECT_WS_ENDPOINT:-}" ]; then
	echo "connect mode: nothing patched locally. Restore the SERVER bundle instead."
	exit 0
fi

BUNDLE="$(node -p "require('path').join(require('path').dirname(require.resolve('playwright-core')),'lib','coreBundle.js')")"
if [ -f "$BUNDLE.orig" ]; then
	mv "$BUNDLE.orig" "$BUNDLE"
	echo "restored: $BUNDLE"
else
	echo "no backup ($BUNDLE.orig) found — nothing to restore (re-run npm install to be safe)"
fi
