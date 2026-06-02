# Playwright 1.60 — concurrent `expect` polling regression

Minimal, self-contained reproduction of a large slowdown introduced in
**`@playwright/test` 1.60.0**: firing many auto-retrying assertions
concurrently (`Promise.all([...expect(locator).toBeVisible()])`) against
elements that are **not visible yet**, on a **large DOM**, makes each test step
20–60× slower than in 1.59.1.

## The finding

In 1.60 (PR [microsoft/playwright#40390](https://github.com/microsoft/playwright/pull/40390),
commit `d8378c365`, "feat(expect): include aria snapshot in expect failure
messages"), the injected `InjectedScript.expect()` was changed to render an
aria snapshot on **every poll attempt** — eagerly, so a failure message is
ready *in case* the matcher eventually fails:

```js
async expect(element, options, elements) {
  const core = await this._expectCore(element, options, elements);
  const ariaSnapshot = this._ariaSnapshotForExpect(element, options); // every poll
  ...
}
```

`_ariaSnapshotForExpect` has a costly branch:

```js
// Element missing or hidden — fall back to a full-page snapshot for context.
return this._renderAriaSnapshot(this.document.body, { mode: 'default' });
```

So when an assertion polls for an element that is **not visible yet**, every
retry renders a **full-page aria tree of `document.body`**. With N
auto-retrying assertions running **concurrently** (`Promise.all`) on a large
DOM, those per-poll full-page snapshots saturate the page main thread. That
starves the app's own work (so elements load even slower), which makes the
assertions poll longer — a feedback loop.

Consequences that match real-world reports:

- Proportional to **DOM size** and to the **number of concurrent** assertions.
- Worst for **not-yet-visible / missing** elements (full-page snapshot branch).
- **Browser-independent** — it is injected JS, so it reproduces on Chromium,
  Firefox and WebKit alike.
- Invisible to network/route-level investigation; the cost is purely in-page
  CPU during assertion polling.

The introducing commit is in `v1.60.0` and **not** in `v1.59.1`.

## What this repro does

`concurrent-expect.spec.ts`:

1. Serves a page (via `page.route`, no real server) containing a large DOM
   (`REPRO_DOM` filler nodes with real ARIA semantics) plus `REPRO_N` target
   elements that start **hidden**.
2. After `REPRO_DELAY` ms the targets flip visible.
3. Waits for all `REPRO_N` targets with `toBeVisible`, either **concurrently**
   (`Promise.all`, the default) or **sequentially** (`REPRO_SEQUENTIAL=1`).
4. Logs the wall time: `[repro] ... toBeVisible wall=<ms>ms`.

Sequential is the control: only one poller runs at a time, so the per-poll
snapshot cost cannot pile up.

## Requirements

- Node 18+
- Network access to install `@playwright/test@1.60.0` (pinned — the repro is
  version-specific).

## Run it

### Local mode (default — recommended for upstream review)

Playwright launches the browser on this machine.

```bash
./scripts/1-install.sh          # installs @playwright/test 1.60.0 + the browser
./scripts/2-measure-stock.sh    # sequential (control) vs concurrent — concurrent is slow
./scripts/3-patch-playwright.sh # neutralise the per-poll aria snapshot in the built bundle
./scripts/4-measure-patched.sh  # concurrent is now fast (≈ sequential)
./scripts/5-restore-playwright.sh
```

### Connect mode (browser in a remote `playwright run-server`, as we run it)

Set `PW_TEST_CONNECT_WS_ENDPOINT`; the test runner honours it natively. The
server's Playwright version must match (`1.60.0`).

```bash
export PW_TEST_CONNECT_WS_ENDPOINT=ws://localhost:3000/
./scripts/1-install.sh          # skips the local browser download
./scripts/2-measure-stock.sh
# Step 3/4: the injected script runs on the SERVER, so patch the server's
# playwright-core/lib/coreBundle.js (e.g. in the container start-up), not the
# local copy. Script 3 prints the exact sed to use and refuses to patch locally.
```

Pick the browser with `REPRO_BROWSER=chromium|firefox|webkit` (default
`firefox`); the regression reproduces on all three.

## Expected result

Measured on Firefox 150 against a `run-server` 1.60.0 (connect mode),
`N=40 dom=6000 delay=1500`:

| bundle  | mode                  | `toBeVisible` wall |
| ------- | --------------------- | ------------------ |
| stock   | sequential (control)  | ~6,400 ms          |
| stock   | concurrent (Promise.all) | **~79,000 ms**  |
| patched | concurrent            | **~2,600 ms**      |
| patched | sequential            | ~2,700 ms          |

Neutralising the single per-poll `_ariaSnapshotForExpect` call collapses the
concurrent case from ~79 s to ~2.6 s — the only variable changed. (Note the
stock *sequential* run is also slower than the patched run: the per-poll
snapshot taxes sequential polling too, just without the concurrent
saturation.)

## Notes for a real fix

The `sed` in `scripts/3-patch-playwright.sh` is a **diagnostic** — it removes
the failure-message aria snapshot entirely. The proper upstream fix is to
compute the aria snapshot **lazily, only on final failure/timeout**, rather
than on every poll attempt.

A consumer-side workaround (no Playwright change) is to avoid firing many
auto-retrying assertions concurrently during a state transition: `await` them
sequentially, or wait once for completion (e.g. a single `toBeVisible` on the
last element) before asserting the rest in bulk.

## Knobs

| env var               | default   | meaning                                            |
| --------------------- | --------- | -------------------------------------------------- |
| `PW_TEST_CONNECT_WS_ENDPOINT` | (unset) | set → connect mode; unset → local mode (default) |
| `REPRO_BROWSER`       | `firefox` | `chromium` \| `firefox` \| `webkit`                |
| `REPRO_N`             | `40`      | number of target elements / concurrent pollers     |
| `REPRO_DOM`           | `6000`    | filler DOM nodes (aria-tree size)                  |
| `REPRO_DELAY`         | `1500`    | ms before hidden targets flip visible              |
| `REPRO_SEQUENTIAL`    | (unset)   | `1` → await one at a time; else `Promise.all`      |
