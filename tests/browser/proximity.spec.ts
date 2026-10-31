/* oxlint-disable no-magic-numbers, max-statements -- Fixed checkpoints exercise one watch and its response. */
import { expect, test } from "@playwright/test";

test("requests a bounded dummy watch and displays a matching distance result", async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    Reflect.set(globalThis, "proximityMessages", messages);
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
  await page
    .getByRole("group", { name: "Game log language" })
    .getByRole("button", { name: "한국어" })
    .click();
  const sourceId = "0123456789abcdef0123456789abcdef",
    send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    requests = async () =>
      page.evaluate(() => {
        const messages: unknown = Reflect.get(globalThis, "proximityMessages");
        if (!Array.isArray(messages)) {
          return [];
        }
        // Narrow the captured bridge messages before filtering them.
        // oxlint-disable-next-line one-var
        const values: unknown[] = messages;
        return values.filter(
          (message): message is string =>
            typeof message === "string" && message.startsWith("cactbot3:proximity:"),
        );
      });
  await send({ kind: "inputStarted", sourceId });
  await send({ elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, sourceId, zoneId: "86" });
  await send({
    elapsedMs: 1,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::cactbot 탐지 테스트",
    sequence: 2,
    sourceId,
  });
  await expect(page.getByRole("list", { name: "Recent diagnostics" })).toContainText(
    "Proximity watch started.",
  );
  await send({ elapsedMs: 1001, kind: "tick", sequence: 3, sourceId });
  await expect.poll(requests).toEqual([`cactbot3:proximity:${sourceId}:3:86:나무인형`]);
  await send({
    distance: 4.9,
    elapsedMs: 1002,
    kind: "proximity",
    sequence: 4,
    sourceId,
    watchId: 3,
  });
  await expect(page.getByText("Dummy close!", { exact: true })).toBeVisible();
  await send({ elapsedMs: 2500, kind: "tick", sequence: 5, sourceId });
  await expect.poll(requests).toHaveLength(1);
  await send({
    elapsedMs: 2501,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::cactbot 탐지 테스트",
    sequence: 6,
    sourceId,
  });
  await send({ elapsedMs: 52_502, kind: "tick", sequence: 7, sourceId });
  await expect(page.getByRole("list", { name: "Recent diagnostics" })).toContainText(
    "Proximity watch ended without a match.",
  );
});
