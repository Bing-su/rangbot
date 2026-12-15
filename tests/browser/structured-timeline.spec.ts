import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { expect, test } from "@playwright/test";

import { sourceUrl } from "./servers";
import { chooseSetting } from "./settings-controls";

test.use({ baseURL: sourceUrl });

test.beforeEach(async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [],
      spoken: string[] = [];
    globalThis.structuredMessages = messages;
    globalThis.structuredSpoken = spoken;
    Object.defineProperty(globalThis, "speechSynthesis", {
      configurable: true,
      value: {
        cancel: () => {
          /* This fixture does not consume this callback. */
        },
        speak: (utterance: SpeechSynthesisUtterance) => {
          spoken.push(utterance.text);
          queueMicrotask(() => utterance.dispatchEvent(new Event("end")));
        },
      },
    });
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: (message: string) => messages.push(message),
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
});

for (const { alternate, sparse } of [
  { alternate: false, sparse: false },
  { alternate: false, sparse: true },
  { alternate: true, sparse: false },
]) {
  test(`renders structured host input (alternate: ${alternate}, sparse cue: ${sparse})`, async ({
    page,
  }) => {
    await page.goto(`/tests/browser/structured-timeline.html?branch=1&alternate=${alternate}`);
    await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
    await expect(page.getByRole("heading", { exact: true, name: "Rangbot" })).toHaveCSS(
      "font-family",
      /Inter Variable/,
    );
    await expect
      .poll(async () => page.evaluate(() => String(globalThis.structuredMessages)))
      .toContain('"text":"start-structured"');
    const sourceId = "structured-browser",
      send = async (data: InputFixture) =>
        page.evaluate<boolean, unknown>(
          (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
          data,
        ),
      echo = async (sequence: number, elapsedMs: number, text: string) =>
        send({
          elapsedMs,
          imported: false,
          kind: "log",
          line: `[12:00:00.000] ChatLog 00:0038::${text}`,
          sequence,
          sourceId,
        }),
      tick = async (sequence: number, elapsedMs: number) =>
        send({ elapsedMs, kind: "tick", sequence, sourceId }),
      rows = page.getByRole("list", { name: "Live timeline" }),
      branchNotice = page.getByText("Branch scope active", { exact: true }),
      spoken = async () => page.evaluate(() => String(globalThis.structuredSpoken));
    await test.step("Start the timeline and select a branch", async () => {
      await send({ kind: "inputStarted", sourceId });
      await send({ elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, sourceId, zoneId: "123" });
      await echo(2, 0, "start-structured");
      await expect(rows.getByText("Opening attack", { exact: true })).toBeVisible();
      await tick(3, 1500);
      await expect(page.getByText("Opening soon", { exact: true })).toBeVisible();
      await echo(4, 3000, "left-structured");
      await expect(rows.getByText("Left attack", { exact: true })).toBeVisible();
    });
    await test.step("Cancel pending or active work at the merge", async () => {
      if (sparse) {
        // The merge frame crosses the cue time and the cancellation boundary in one advance.
        await tick(5, 3500);
        await expect(branchNotice).toHaveCount(0);
      } else {
        await tick(5, 4000);
        await expect(branchNotice).toBeVisible();
        await expect.poll(spoken).toContain("Branch scope active");
      }
      await echo(6, 6000, "merge-structured");
      await expect(branchNotice).toHaveCount(0);
      await tick(7, 7500);
      await expect(page.getByText("Left soon", { exact: true })).toHaveCount(0);
      if (sparse) {
        await expect.poll(spoken).not.toContain("Branch scope active");
      }
    });
    await test.step("Translate, reset and restart the timeline", async () => {
      await echo(8, 8000, "cycle-structured");
      await tick(9, 10_000);
      await expect(page.getByText("Pulse soon", { exact: true })).toBeVisible();
      await page.getByRole("tab", { name: "Encounter", exact: true }).click();
      await page.getByRole("tab", { name: "Content language", exact: true }).click();
      await chooseSetting(page, "Encounter language", "한국어");
      await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
      await expect(page.getByText("곧 파동", { exact: true })).toBeVisible();
      await echo(10, 10_000, "wipe-structured");
      await expect(rows.getByText("파동", { exact: true })).toHaveCount(0);
      await expect(page.getByText("곧 파동", { exact: true })).toHaveCount(0);
      await echo(11, 11_000, "start-structured");
      await tick(12, 16_000);
      await page.getByRole("tab", { name: "Plugin Log" }).click();
      await expect(
        page.getByText("Timeline evidence is incomplete; no choice was inferred.", {
          exact: false,
        }),
      ).toBeVisible();
      await expect(page.getByText("Input processing failed.", { exact: false })).toHaveCount(0);
    });
  });
}

test("suspends ambiguous timelines without stopping live input", async ({ page }) => {
  await page.goto("/tests/browser/structured-timeline.html?ambiguous=1");
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await expect
    .poll(async () => page.evaluate(() => String(globalThis.structuredMessages)))
    .toContain('"text":"start-structured"');
  const sourceId = "ambiguous-browser",
    send = async (data: InputFixture) =>
      page.evaluate<boolean, unknown>(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    rows = page.getByRole("list", { name: "Live timeline" });
  await send({ kind: "inputStarted", sourceId });
  await send({ elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, sourceId, zoneId: "123" });
  await send({
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::start-structured",
    sequence: 2,
    sourceId,
  });
  await send({ elapsedMs: 1000, kind: "tick", sequence: 3, sourceId });
  await expect(rows.getByText("Opening attack", { exact: true })).toBeVisible();
  await send({
    elapsedMs: 1200,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] StartsCasting 14:40000001:Boss:AB:Cast:10000001:Player:1.0:0:0:0:0",
    sequence: 4,
    sourceId,
  });
  await expect(page.getByText("Live input stopped.")).toHaveCount(0);
  await send({ elapsedMs: 1500, kind: "tick", sequence: 5, sourceId });
  await expect(page.getByText("Opening soon", { exact: true })).toHaveCount(0);
  await expect(rows.getByText("Opening attack", { exact: true })).toHaveCount(0);
  await page.getByRole("tab", { name: "Plugin Log" }).click();
  await expect(
    page.getByText("Timeline suspended after conflicting control signals", { exact: false }),
  ).toBeVisible();
  await expect(page.getByText("Input processing failed.", { exact: false })).toHaveCount(0);
});

test("drives timeline output and cancellation from status-effect host messages", async ({
  page,
}) => {
  await page.goto("/tests/browser/structured-timeline.html?status=1");
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  const sourceId = "status-browser",
    send = async (data: InputFixture) =>
      page.evaluate<boolean, unknown>(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    record = async (sequence: number, elapsedMs: number, line: string) =>
      send({ elapsedMs, imported: false, kind: "log", line, sequence, sourceId }),
    rows = page.getByRole("list", { name: "Live timeline" });
  await send({ kind: "inputStarted", sourceId });
  await send({ elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, sourceId, zoneId: "123" });
  await record(
    2,
    0,
    "26|2026-11-03T12:00:00+09:00|D71|Effect|5.00|40000001|Boss|10000001|Player|00|50000|60000|0123456789abcdef",
  );
  await expect(rows.getByText("Opening attack", { exact: true })).toBeVisible();
  await send({ elapsedMs: 1500, kind: "tick", sequence: 3, sourceId });
  await expect(page.getByText("Opening soon", { exact: true })).toBeVisible();
  await record(
    4,
    1600,
    "[12:00:01.600] StatusRemove 1E:D71:Effect:opaque:40000001:Boss:10000001:Player:00",
  );
  await expect(rows.getByText("Opening attack", { exact: true })).toHaveCount(0);
  await expect(page.getByText("Opening soon", { exact: true })).toHaveCount(0);
  await expect(page.getByText("Input processing failed.", { exact: false })).toHaveCount(0);
});

test("updates live content with the interface language only while following it", async ({
  page,
}) => {
  await page.goto("/tests/browser/structured-timeline.html?branch=1");
  const sourceId = "language-follow",
    inputs: InputFixture[] = [
      { kind: "inputStarted", sourceId },
      { kind: "zoneSnapshot", sourceId, sequence: 1, elapsedMs: 0, zoneId: "123" },
      {
        kind: "log",
        sourceId,
        sequence: 2,
        elapsedMs: 0,
        imported: false,
        line: "[12:00:00.000] ChatLog 00:0038::start-structured",
      },
    ];
  await page.evaluate<undefined, unknown[]>((messages) => {
    for (const data of messages) {
      dispatchEvent(new MessageEvent("message", { data }));
    }
    return undefined;
  }, inputs);
  const timeline = page.getByRole("list", { name: /^(Live timeline|실시간 타임라인)$/ });
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await expect(timeline.getByText("Opening attack", { exact: true })).toBeVisible();
  await page.getByRole("tab", { name: "App settings", exact: true }).click();
  await chooseSetting(page, "Interface language", "한국어");
  await page.getByRole("tab", { name: "진단", exact: true }).click();
  await expect(timeline.getByText("첫 공격", { exact: true })).toBeVisible();

  await page.getByRole("tab", { name: "인카운터", exact: true }).click();
  await page.getByRole("tab", { name: "콘텐츠 언어", exact: true }).click();
  await chooseSetting(page, "전투 콘텐츠 언어", "English");
  await page.getByRole("tab", { name: "진단", exact: true }).click();
  await expect(timeline.getByText("Opening attack", { exact: true })).toBeVisible();
});
