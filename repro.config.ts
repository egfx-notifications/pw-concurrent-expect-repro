import { defineConfig } from "@playwright/test";

// Standalone repro for the Playwright 1.60 `expect` polling regression
// (PR #40390 / commit d8378c365 — per-poll aria snapshot, full-page for
// not-yet-visible elements). Run against a `playwright run-server` endpoint
// via PW_TEST_CONNECT_WS_ENDPOINT (the runner reads it natively).
//
// Knobs (env): see concurrent-expect.spec.ts
//   REPRO_N, REPRO_DOM, REPRO_DELAY, REPRO_SEQUENTIAL, REPRO_BROWSER
export default defineConfig({
	testDir: ".",
	timeout: 300000,
	// per-assertion expect timeout; high enough that we measure cost, not a cap
	expect: { timeout: 120000 },
	reporter: [["list"]],
	projects: [
		{
			name: process.env.REPRO_BROWSER ?? "firefox",
			use: { browserName: (process.env.REPRO_BROWSER as never) ?? "firefox" },
		},
	],
});
