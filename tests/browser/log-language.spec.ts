/* oxlint-disable no-magic-numbers, max-statements -- The fixture checks the complete session. */
import { expect, test } from "@playwright/test";

test("changes the game-log language without losing the current session", async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    Reflect.set(globalThis, "hostMessages", messages);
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
  await page.goto("/?test=1");
  const send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    starts = async () =>
      page.evaluate(() => {
        const messages: unknown = Reflect.get(globalThis, "hostMessages");
        if (!Array.isArray(messages)) {
          return 0;
        }
        return messages.filter(
          (message: unknown) =>
            typeof message === "string" && message.startsWith("cactbot3:start:"),
        ).length;
      });
  await send({ kind: "inputStarted", sourceId: "old" });
  await send({
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] Territory 01:86:Example",
    sequence: 1,
    sourceId: "old",
  });
  await page
    .getByRole("group", { name: "Game log language" })
    .getByRole("button", { name: "한국어" })
    .click();
  await expect.poll(starts).toBe(1);
  await send({
    elapsedMs: 1,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::cactbot 언어",
    sequence: 2,
    sourceId: "old",
  });
  await expect(page.getByText("Language: ko", { exact: true })).toBeVisible();
  await expect
    .poll(() => page.evaluate(() => localStorage.getItem("cactbot3.settings")))
    .toContain('logLanguage = "ko"');
  await send({
    elapsedMs: 10,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::cactbot test trigger countdown",
    sequence: 3,
    sourceId: "old",
  });
  await send({ elapsedMs: 2010, kind: "tick", sequence: 4, sourceId: "old" });
  await expect(page.getByText("Trigger countdown test", { exact: true })).toBeVisible();
  await send({ elapsedMs: 7010, kind: "tick", sequence: 5, sourceId: "old" });
  await expect(page.getByText("Trigger countdown test", { exact: true })).toBeVisible();
  await send({ elapsedMs: 9010, kind: "tick", sequence: 6, sourceId: "old" });
  await expect(page.getByText("Trigger countdown test", { exact: true })).not.toBeVisible();
});
