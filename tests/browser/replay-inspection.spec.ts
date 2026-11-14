import { sourceRevision } from "$project/scripts/build-revision";
import { expect, test } from "@playwright/test";

const recording = (language = "en") => ({
  formatVersion: 1,
  revision: sourceRevision(process.cwd()),
  encounterIds: ["dt-raid-r2n"],
  sourceId: "inspection-test",
  context: { logLanguage: "en", options: {} },
  contentLanguage: language,
  inputs: [
    { kind: "zoneSnapshot", sourceId: "inspection-test", sequence: 1, elapsedMs: 0, zoneId: "4CB" },
    {
      kind: "log",
      sourceId: "inspection-test",
      sequence: 2,
      elapsedMs: 200,
      imported: false,
      line: "[12:00:00.000] StartsCasting 14:40000001:Honey B. Lovely:9164:Call Me Honey:E0000000::5.00:100:100:0:0",
    },
  ],
});
const file = (value: unknown) => ({
  name: "recording.json",
  mimeType: "application/json",
  buffer: Buffer.from(JSON.stringify(value)),
});

test.beforeEach(async ({ page }) => {
  await page.goto("/");
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await page.getByRole("tab", { name: "Replay recording", exact: true }).click();
});

for (const [language, text] of [
  ["en", "AoE"],
  ["ko", "전체 공격"],
] as const) {
  test(`replays ${language} content independently of UI language`, async ({ page }) => {
    await page.getByLabel("Recording JSON").setInputFiles(file(recording(language)));
    await expect(page.getByText(/Replay finished/)).toBeVisible();
    await expect(
      page.getByText(
        "Inputs processed: 2 · Guidance changes: 1 · Content failures: 0 · Input gaps: 0",
      ),
    ).toBeVisible();
    const result = page.getByRole("row").filter({ hasText: "0.200" });
    await expect(result.getByRole("cell", { name: text, exact: true })).toHaveCount(2);
    await page.getByRole("table").scrollIntoViewIfNeeded();
    await page.screenshot({ path: `artifacts/replay-inspection-${language}-wide.png` });
    await page.setViewportSize({ width: 640, height: 850 });
    await page.getByRole("table").scrollIntoViewIfNeeded();
    await page.screenshot({ path: `artifacts/replay-inspection-${language}.png`, fullPage: true });
  });
}

test("compares different builds and rejects malformed files, replacing old results", async ({
  page,
}) => {
  const input = page.getByLabel("Recording JSON");
  await input.setInputFiles(file(recording()));
  await expect(page.getByText(/Replay finished/)).toBeVisible();
  await input.setInputFiles(file({ ...recording(), revision: "other-build" }));
  await expect(page.getByRole("note")).toContainText("Recorded: other-build");
  await expect(page.getByText(/Replay finished/)).toBeVisible();
  await expect(page.getByRole("row").filter({ hasText: "0.200" })).toContainText("AoE");
  await input.setInputFiles(file({ bad: true }));
  await expect(page.getByText(/Could not replay this recording/)).toBeVisible();
  await expect(page.getByRole("table")).toHaveCount(0);
  await expect(page.getByRole("note")).toHaveCount(0);
});

test("reports input gaps instead of presenting a complete observation stream", async ({ page }) => {
  const value = recording();
  value.inputs = value.inputs.map((input, index) =>
    index === 1 ? { ...input, sequence: 3 } : input,
  );
  await page.getByLabel("Recording JSON").setInputFiles(file(value));
  await expect(page.getByText(/Replay finished/)).toBeVisible();
  await expect(
    page.getByText(
      "Inputs processed: 2 · Guidance changes: 0 · Content failures: 0 · Input gaps: 1",
    ),
  ).toBeVisible();
});

test("bounds guidance history while retaining the total count", async ({ page }) => {
  const value = recording();
  const cast = value.inputs.find(({ kind }) => kind === "log");
  if (cast === undefined) {
    throw new Error("Missing cast fixture");
  }
  value.inputs = [
    ...value.inputs.slice(0, 1),
    ...Array.from({ length: 110 }, (_, index) => ({
      ...cast,
      sequence: index + 2,
      elapsedMs: index * 10_000,
    })),
  ];
  await page.getByLabel("Recording JSON").setInputFiles(file(value));
  await expect(page.getByText(/Replay finished/)).toBeVisible();
  await expect(page.getByText(/Inputs processed: 111 · Guidance changes: 110/)).toBeVisible();
  await expect(page.getByRole("row")).toHaveCount(101);
  await expect(page.getByRole("row").nth(1)).toContainText("100.000");
});

test("cancels a long replay and keeps the replacement file's results", async ({ page }) => {
  await page.evaluate(() => {
    // Preserve the native receiver while delaying only the browser task boundary.
    // eslint-disable-next-line typescript/unbound-method
    const post = MessagePort.prototype.postMessage;
    MessagePort.prototype.postMessage = function (...args) {
      setTimeout(() => {
        Reflect.apply(post, this, args);
      }, 100);
    };
  });
  const value = recording();
  const inputs = Array.from({ length: 10_000 }, (_, index) => ({
    kind: "tick",
    sourceId: value.sourceId,
    sequence: index + 1,
    elapsedMs: index,
  }));
  const input = page.getByLabel("Recording JSON");
  await input.setInputFiles(file({ ...value, inputs }));
  await page.getByRole("button", { name: "Cancel replay", exact: true }).click();
  await expect(page.getByText(/Replay cancelled/)).toBeVisible();
  await input.setInputFiles(file(recording("ko")));
  await expect(page.getByText(/Replay finished/)).toBeVisible();
  await expect(page.getByText(/Inputs processed: 2 · Guidance changes: 1/)).toBeVisible();
  await expect(page.getByRole("cell", { name: "전체 공격", exact: true })).toHaveCount(2);
  await input.setInputFiles(file({ ...value, inputs }));
  await expect(page.getByRole("button", { name: "Cancel replay", exact: true })).toBeEnabled();
  await page.getByRole("tab", { name: "Plugin Log", exact: true }).click();
  await page.getByRole("tab", { name: "Replay recording", exact: true }).click();
  await expect(page.getByText("Choose a recording to inspect.", { exact: true })).toBeVisible();
  await expect(page.getByRole("table")).toHaveCount(0);
});

test("rejects oversized files before parsing them", async ({ page }) => {
  await page.getByLabel("Recording JSON").setInputFiles({
    name: "oversized.json",
    mimeType: "application/json",
    buffer: Buffer.alloc(20_000_001),
  });
  await expect(
    page.getByText("The file exceeds the 20 MB import limit.", { exact: true }),
  ).toBeVisible();
  await expect(page.getByRole("table")).toHaveCount(0);
});
