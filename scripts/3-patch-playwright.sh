#!/usr/bin/env bash
# Step 3 — neutralise the suspected cause in the BUILT Playwright bundle.
#
# Playwright ships the injected page script as a string inside
# playwright-core/lib/coreBundle.js. We replace the per-poll call
#   const ariaSnapshot = this._ariaSnapshotForExpect(element, options);
# with
#   const ariaSnapshot = void 0;
# i.e. expect() no longer renders an aria snapshot on every poll. No rebuild
# from source is required — the string is evaluated in the page at runtime.
#
# IMPORTANT (connect mode): the injected script runs on the machine/container
# that runs `playwright run-server`, NOT here. Patching this local copy then
# has no effect. Apply the same sed to the server's playwright-core bundle
# instead (e.g. in the container start-up script).
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -n "${PW_TEST_CONNECT_WS_ENDPOINT:-}" ]; then
	echo "WARNING: connect mode is active. The injected script runs on the SERVER."
	echo "Patching the local bundle would NOT change browser behaviour."
	echo "Patch playwright-core/lib/coreBundle.js on the run-server host instead, e.g.:"
	echo "  sed -i 's/const ariaSnapshot = this\\._ariaSnapshotForExpect(element, options);/const ariaSnapshot = void 0;/g' <server>/playwright-core/lib/coreBundle.js"
	exit 1
fi

BUNDLE="$(node -p "require('path').join(require('path').dirname(require.resolve('playwright-core')),'lib','coreBundle.js')")"
echo "bundle: $BUNDLE"
[ -f "$BUNDLE.orig" ] || cp "$BUNDLE" "$BUNDLE.orig"   # backup for step 5
sed -i 's/const ariaSnapshot = this\._ariaSnapshotForExpect(element, options);/const ariaSnapshot = void 0;/g' "$BUNDLE"

PATCHED="$(grep -c 'const ariaSnapshot = void 0;' "$BUNDLE" || true)"
REMAIN="$(grep -c 'this._ariaSnapshotForExpect(element, options)' "$BUNDLE" || true)"
echo "patched occurrences: $PATCHED | remaining unpatched calls: $REMAIN"
[ "$PATCHED" -ge 1 ] && [ "$REMAIN" -eq 0 ] && echo "OK" || { echo "PATCH FAILED"; exit 1; }
