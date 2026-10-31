/* oxlint-disable no-magic-numbers, max-statements -- The host fixture uses explicit source checkpoints. */
import { expect, test } from "@playwright/test";

test("speaks a fresh localized test response once and cancels on mute and source loss", async ({
  page,
}) => {
  await page.addInitScript(() => {
    const spoken: { text: string; language: string }[] = [];
    Reflect.set(globalThis, "spoken", spoken);
    Reflect.set(globalThis, "cancellations", 0);
    Object.defineProperty(globalThis, "SpeechSynthesisUtterance", {
      configurable: true,
      value: class extends EventTarget {
        lang = "";
        text: string;
        constructor(text: string) {
          super();
          this.text = text;
        }
      },
    });
    Object.defineProperty(globalThis, "speechSynthesis", {
      configurable: true,
      value: {
        cancel: () =>
          Reflect.set(
            globalThis,
            "cancellations",
            Number(Reflect.get(globalThis, "cancellations")) + 1,
          ),
        speak: (utterance: { text: string; lang: string }) =>
          spoken.push({ language: utterance.lang, text: utterance.text }),
      },
    });
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: () => {},
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/?test=1");
  const sourceId = "speech-fixture",
    send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    spoken = async () => page.evaluate(() => JSON.stringify(Reflect.get(globalThis, "spoken")));
  await send({ kind: "inputStarted", sourceId });
  await send({
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] Territory 01:86:Example",
    sequence: 1,
    sourceId,
  });
  await send({
    elapsedMs: 1,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::cactbot test response",
    sequence: 2,
    sourceId,
  });
  await expect.poll(spoken).toBe('[{"language":"en","text":"4"}]');
  await page.getByRole("button", { name: "Mute speech" }).click();
  await send({
    elapsedMs: 2,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::cactbot test response",
    sequence: 3,
    sourceId,
  });
  await expect.poll(spoken).toBe('[{"language":"en","text":"4"}]');
  await page.getByRole("button", { name: "Enable speech" }).click();
  await page
    .getByRole("group", { name: "Encounter language" })
    .getByRole("button", { name: "한국어" })
    .click();
  await send({
    elapsedMs: 3,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::cactbot 응답 테스트",
    sequence: 4,
    sourceId,
  });
  await expect.poll(spoken).toBe('[{"language":"en","text":"4"},{"language":"ko","text":"4"}]');
  await send({
    elapsedMs: 4,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:001D::Test Player가 나무인형에게 박수를 보냅니다.",
    sequence: 5,
    sourceId,
  });
  await expect
    .poll(spoken)
    .toBe(
      '[{"language":"en","text":"4"},{"language":"ko","text":"4"},{"language":"ko","text":"박수 짝짝짝"}]',
    );
  await expect(page.getByText("박수 짝짝짝", { exact: true })).not.toBeVisible();
  await send({
    elapsedMs: 5,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::testNetRegexTimeline",
    sequence: 6,
    sourceId,
  });
  await send({ elapsedMs: 9005, kind: "tick", sequence: 7, sourceId });
  await expect.poll(spoken).toContain('"text":"long"');
  await expect(page.getByText("long", { exact: true })).not.toBeVisible();
  // Capture the count after speaking so the source-loss cancellation is distinct.
  // oxlint-disable-next-line one-var
  const beforeLoss = await page.evaluate(() => Number(Reflect.get(globalThis, "cancellations")));
  await send({ elapsedMs: 9006, kind: "sourceLost", sequence: 8, sourceId });
  await expect
    .poll(() => page.evaluate(() => Number(Reflect.get(globalThis, "cancellations"))))
    .toBeGreaterThan(beforeLoss);
});

test("reports an unavailable speech engine without stopping live alerts", async ({ page }) => {
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "speechSynthesis", { configurable: true, value: undefined });
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: () => {},
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/?test=1");
  const sourceId = "speech-error",
    send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      );
  await send({ kind: "inputStarted", sourceId });
  await send({
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] Territory 01:86:Example",
    sequence: 1,
    sourceId,
  });
  await send({
    elapsedMs: 1,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::cactbot test response",
    sequence: 2,
    sourceId,
  });
  await expect(
    page.getByText("Speech output failed. Check the voice and audio device."),
  ).toBeVisible();
  await expect(
    page.getByRole("listitem").filter({ hasText: "Speech output failed." }),
  ).toBeVisible();
  await expect(
    page.locator("section[aria-labelledby='live-title']").getByText("1", { exact: true }),
  ).toBeVisible();
});
