import { readFile } from "node:fs/promises";

import { sourceRevision } from "$project/scripts/build-revision";
import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { readCatalogs } from "$src/engine/content-catalog";
import { expect, test } from "@playwright/test";

import { sourceUrl } from "./servers";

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
const file = (value: InputFixture) => ({
  name: "recording.json",
  mimeType: "application/json",
  buffer: Buffer.from(JSON.stringify(value)),
});

test.beforeEach(async ({ page }) => {
  await page.goto("/");
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  if (!(await page.getByRole("tab", { name: "Replay recording", exact: true }).isVisible())) {
    await page.getByRole("tab", { name: "Developer tools", exact: true }).click();
  }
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
    await expect(result.getByRole("cell", { name: text, exact: true })).toHaveCount(1);
    await result.getByRole("button", { name: text, exact: true }).click();
    await expect(page.getByText(`Speech text · ${text}`, { exact: true })).toBeVisible();
  });
}

test("plays and seeks the recorded timeline without losing the selected branch or repeat", async ({
  page,
}) => {
  await page.clock.install();
  await page.evaluate(() => {
    globalThis.timelineLabels = [];
    // The original Canvas method needs its receiver.
    // oxlint-disable-next-line typescript/unbound-method
    const fillText = CanvasRenderingContext2D.prototype.fillText;
    CanvasRenderingContext2D.prototype.fillText = function (text, x, y, maxWidth) {
      globalThis.timelineLabels?.push(text);
      fillText.call(this, text, x, y, maxWidth);
    };
  });
  const sourceId = "recorded-summerford";
  const log = (sequence: number, elapsedMs: number, command: string) => ({
    kind: "log",
    sourceId,
    sequence,
    elapsedMs,
    imported: false,
    line: `[12:00:00.000] ChatLog 00:0038::${command}`,
  });
  await page.getByLabel("Recording JSON").setInputFiles(
    file({
      ...recording(),
      sourceId,
      encounterIds: ["summerford"],
      inputs: [
        { kind: "zoneSnapshot", sourceId, sequence: 1, elapsedMs: 0, zoneId: "86" },
        log(2, 0, "rangbot start"),
        log(3, 4500, "rangbot left"),
        log(4, 7000, "rangbot merge"),
        log(5, 10000, "rangbot cycle"),
        { kind: "tick", sourceId, sequence: 6, elapsedMs: 12300 },
      ],
    }),
  );
  const playback = page.getByRole("region", { name: "Timeline playback" });
  await playback.getByRole("button", { name: "Play timeline" }).click();
  await page.clock.runFor(4600);
  await playback.getByRole("button", { name: "Pause timeline" }).click();
  const hasLabel = async (prefix: string) =>
    page.evaluate(
      (value) => globalThis.timelineLabels?.some((label) => label.startsWith(value)) ?? false,
      prefix,
    );
  await expect.poll(async () => hasLabel("Left route confirmed")).toBe(true);
  const position = playback.getByRole("slider", { name: "Timeline position" });
  await position.press("End");
  await expect.poll(async () => hasLabel("Repeat 2 / 3")).toBe(true);
  await expect(position).toHaveAttribute("aria-valuenow", "12300");
  await page.evaluate(() => {
    globalThis.timelineLabels = [];
  });
  await position.press("Home");
  await expect.poll(async () => hasLabel("Summerford Farms training")).toBe(true);
  expect(await hasLabel("Repeat 2 / 3")).toBe(false);
});

test("compares different builds and rejects malformed files, replacing old results", async ({
  page,
}) => {
  const input = page.getByLabel("Recording JSON");
  await input.setInputFiles(file(recording()));
  await expect(page.getByText(/Replay finished/)).toBeVisible();
  await input.setInputFiles(file({ ...recording(), revision: "other-build" }));
  const build = page.getByRole("button", { name: "Recorded on a different build" });
  await expect(build).toHaveAttribute("aria-expanded", "false");
  await build.press("Enter");
  await expect(build).toHaveAttribute("aria-expanded", "true");
  await expect(page.getByRole("note").getByText(/Recorded: other-build/)).toBeVisible();

  const details = page.getByRole("button", { name: "Recording details" });
  await expect(details).toHaveAttribute("aria-expanded", "false");
  await details.press("Space");
  await expect(details).toHaveAttribute("aria-expanded", "true");
  await expect(page.getByText(/Replay finished/)).toBeVisible();
  await expect(page.getByRole("row").filter({ hasText: "0.200" })).toContainText("AoE");
  await input.setInputFiles(file({ bad: true }));
  await expect(page.getByText(/Could not replay this recording/)).toBeVisible();
  await expect(page.getByRole("table")).toHaveCount(0);
  await expect(page.getByRole("note")).toHaveCount(0);
});

test("reports the input that suspended a timeline and counts the suspension once", async ({
  page,
}) => {
  const encounterId = "replay-ambiguous",
    sourceId = "replay-fault",
    timeline = await readFile(
      new URL("../fixtures/ambiguous-timeline.kdl", import.meta.url),
      "utf8",
    ),
    entry = {
      id: encounterId,
      zoneIds: ["123"],
      encounter: { zoneId: "123", timeline },
      catalogs: readCatalogs({ en: "", ko: "" }),
    };
  await page.route("**/src/content/registry.ts*", async (route) => {
    const response = await route.fetch();
    // Supply the same authored fault fixture as the live timeline browser test.
    await route.fulfill({
      response,
      body: `${await response.text()}\nregistry.push(${JSON.stringify(entry)});`,
    });
  });
  await page.goto(new URL("/", sourceUrl).href);
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  if (!(await page.getByRole("tab", { name: "Replay recording", exact: true }).isVisible())) {
    await page.getByRole("tab", { name: "Developer tools", exact: true }).click();
  }
  await page.getByRole("tab", { name: "Replay recording", exact: true }).click();
  await page.getByLabel("Recording JSON").setInputFiles(
    file({
      ...recording(),
      sourceId,
      encounterIds: [encounterId],
      inputs: [
        { kind: "zoneSnapshot", sourceId, sequence: 1, elapsedMs: 0, zoneId: "123" },
        {
          kind: "log",
          sourceId,
          sequence: 2,
          elapsedMs: 100,
          imported: false,
          line: "[12:00:00.000] ChatLog 00:0038::start-structured",
        },
        {
          kind: "log",
          sourceId,
          sequence: 3,
          elapsedMs: 1100,
          imported: false,
          line: "[12:00:00.000] StartsCasting 14:40000001:Boss:AB:Cast:10000001:Player:1.0:0:0:0:0",
        },
        { kind: "tick", sourceId, sequence: 4, elapsedMs: 1200 },
        { kind: "tick", sourceId, sequence: 5, elapsedMs: 1300 },
      ],
    }),
  );
  await expect(page.getByText(/Replay finished/)).toBeVisible();
  await expect(page.getByText(/Timeline suspensions: 1$/)).toBeVisible();
  await page.getByRole("button", { name: "Go to first issue" }).click();
  await expect(page.getByRole("heading", { name: "First issue · 1.100 s" })).toBeFocused();
  await expect(
    page.getByText(/Timeline suspended after conflicting control signals · replay-ambiguous/),
  ).toBeVisible();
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
  await page.getByRole("button", { name: "Go to first issue" }).click();
  await expect(page.getByRole("heading", { name: "First issue · 0.200 s" })).toBeFocused();
  await expect(page.getByText("Input gap detected at sequence 3.")).toBeVisible();
});

test("identifies a recorded input disconnection separately from a sequence gap", async ({
  page,
}) => {
  const value = recording();
  await page.getByLabel("Recording JSON").setInputFiles(
    file({
      ...value,
      inputs: [
        ...value.inputs,
        { kind: "sourceLost", sourceId: value.sourceId, sequence: 3, elapsedMs: 400 },
      ],
    }),
  );
  await expect(page.getByText(/Replay finished/)).toBeVisible();
  await expect(page.getByText(/Input gaps: 0 · Input disconnections: 1/)).toBeVisible();
  await page.getByRole("button", { name: "Go to first issue" }).click();
  await expect(page.getByRole("heading", { name: "First issue · 0.400 s" })).toBeFocused();
  await expect(page.getByText("The input connection ended at sequence 3.")).toBeVisible();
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
    MessagePort.prototype.postMessage = function (message, transferOrOptions) {
      setTimeout(() => {
        const options = Array.isArray(transferOrOptions)
          ? { transfer: transferOrOptions }
          : transferOrOptions;
        post.call(this, message, options);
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
  await expect(page.getByRole("cell", { name: "전체 공격", exact: true })).toHaveCount(1);
  await input.setInputFiles(file({ ...value, inputs }));
  await expect(page.getByRole("button", { name: "Cancel replay", exact: true })).toBeEnabled();
  await page.getByRole("tab", { name: "Plugin Log", exact: true }).click();
  if (!(await page.getByRole("tab", { name: "Replay recording", exact: true }).isVisible())) {
    await page.getByRole("tab", { name: "Developer tools", exact: true }).click();
  }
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

test("reports zero inputs for a valid recording without observations", async ({ page }) => {
  await page.getByLabel("Recording JSON").setInputFiles(file({ ...recording(), inputs: [] }));
  await expect(page.getByText(/Replay finished/)).toBeVisible();
  await expect(
    page.getByText(
      "Inputs processed: 0 · Guidance changes: 0 · Content failures: 0 · Input gaps: 0",
    ),
  ).toBeVisible();
});

test("keeps guidance and the first issue when a later input rejects the recording", async ({
  page,
}) => {
  const value = recording();
  const sourceId = value.sourceId;
  await page.getByLabel("Recording JSON").setInputFiles(
    file({
      ...value,
      inputs: [
        ...value.inputs,
        { kind: "tick", sourceId, sequence: 4, elapsedMs: 300 },
        { kind: "tick", sourceId, sequence: 4, elapsedMs: 400 },
      ],
    }),
  );
  await expect(page.getByText(/Could not replay this recording.*incomplete/)).toBeVisible();
  await expect(
    page.getByText(
      "Inputs processed: 3 · Guidance changes: 1 · Content failures: 0 · Input gaps: 1",
    ),
  ).toBeVisible();
  await expect(page.getByRole("button", { name: "AoE", exact: true })).toBeVisible();
  await page.getByRole("button", { name: "Go to first issue" }).click();
  await expect(page.getByText("Input gap detected at sequence 4.")).toBeVisible();
});

test("identifies absent display text for a guidance cue with speech and effects", async ({
  page,
}) => {
  const value = recording();
  const sourceId = value.sourceId;
  await page.getByLabel("Recording JSON").setInputFiles(
    file({
      ...value,
      encounterIds: ["summerford"],
      inputs: [
        { kind: "zoneSnapshot", sourceId, sequence: 1, elapsedMs: 0, zoneId: "86" },
        {
          kind: "log",
          sourceId,
          sequence: 2,
          elapsedMs: 100,
          imported: false,
          line: "[12:00:00.000] ChatLog 00:0038::rangbot start",
        },
        {
          kind: "log",
          sourceId,
          sequence: 3,
          elapsedMs: 300,
          imported: false,
          line: "[12:00:00.000] ChatLog 00:0038::rangbot audio",
        },
        { kind: "tick", sourceId, sequence: 4, elapsedMs: 400 },
      ],
    }),
  );
  await expect(page.getByText(/Replay finished/)).toBeVisible();
  await page.getByRole("button", { name: "No on-screen message", exact: true }).click();
  await expect(page.getByText("Speech text · Audio check ready")).toBeVisible();
});
