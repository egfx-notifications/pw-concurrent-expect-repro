import { test, expect } from "@playwright/test";

// Minimal repro for the Playwright 1.60 `expect` polling regression
// (microsoft/playwright PR #40390 / commit d8378c365): InjectedScript.expect()
// renders an aria snapshot on EVERY poll attempt — a FULL-PAGE aria tree when
// the target element is not visible yet. With many concurrent auto-retrying
// assertions on hidden elements over a large DOM, those per-poll full-page
// snapshots saturate the page main thread.
//
// The page builds a large DOM and N target elements that start hidden and flip
// visible after REPRO_DELAY ms. We then wait for all N to become visible,
// either concurrently (Promise.all — the real-world pattern) or sequentially.
//
// Knobs (env):
//   REPRO_N        number of target elements / concurrent pollers (default 40)
//   REPRO_DOM      filler DOM units, ×3 elements each (aria-tree size, default 1000
//                  -> ~3000 nodes, a normal real-app page; regression is linear in this)
//   REPRO_DELAY    ms before hidden targets flip visible           (default 1500)
//   REPRO_SEQUENTIAL  "1" = await one at a time, else Promise.all
//   REPRO_BROWSER  firefox | chromium | webkit                     (default firefox)

const N = Number(process.env.REPRO_N ?? "40");
const DOM = Number(process.env.REPRO_DOM ?? "1000");
const DELAY = Number(process.env.REPRO_DELAY ?? "1500");
const SEQUENTIAL = process.env.REPRO_SEQUENTIAL === "1";

test(`${N} concurrent toBeVisible, dom=${DOM}, ${SEQUENTIAL ? "SEQ" : "PAR"}`, async ({
	page,
}) => {
	await page.route("http://repro.test/", async (route) => {
		const html = `<!doctype html><meta charset=utf-8><title>repro</title><body>
<main></main>
<script>
  const N = ${N}, DOM = ${DOM}, DELAY = ${DELAY};
  const main = document.querySelector("main");
  // Large DOM with real ARIA semantics so the aria tree is expensive to build.
  let html = "";
  for (let i = 0; i < DOM; i++) {
    html += '<button>btn ' + i + '</button>'
         +  '<label>field ' + i + '<input value="v' + i + '"></label>'
         +  '<li role="listitem">item ' + i + '</li>';
  }
  main.innerHTML = html;
  // N target elements, initially hidden (so expect() takes the full-page snapshot branch).
  const targets = [];
  for (let i = 0; i < N; i++) {
    const d = document.createElement("div");
    d.id = "target-" + i;
    d.setAttribute("role", "img");
    d.setAttribute("aria-label", "target " + i);
    d.textContent = "T" + i;
    // give it a real box so toBeVisible is satisfied once shown
    d.style.cssText = "visibility:hidden;width:24px;height:24px;background:#333";
    main.appendChild(d);
    targets.push(d);
  }
  // Flip them visible after DELAY. If the main thread is saturated by polling,
  // this timer is itself delayed — the real-world feedback loop.
  setTimeout(() => {
    for (const d of targets) d.style.visibility = "visible";
  }, DELAY);
</script></body>`;
		await route.fulfill({ contentType: "text/html", body: html });
	});

	await page.goto("http://repro.test/");

	const targets = Array.from({ length: N }, (_, i) =>
		page.locator(`#target-${i}`),
	);

	const t0 = Date.now();
	if (SEQUENTIAL) {
		for (const locator of targets) {
			await expect(locator).toBeVisible();
		}
	} else {
		await Promise.all(targets.map((locator) => expect(locator).toBeVisible()));
	}
	const ms = Date.now() - t0;

	console.log(
		`[repro] N=${N} dom=${DOM} delay=${DELAY} ${SEQUENTIAL ? "SEQ" : "PAR"} | toBeVisible wall=${ms}ms`,
	);
});
