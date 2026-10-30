/* oxlint-disable no-magic-numbers -- The full test path uses explicit synthetic inputs. */
import { expect, test } from "@playwright/test";

test("drives the test timeline and delayed alert from echo records", async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    Reflect.set(globalThis, "overlayMessages", messages);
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
  const sourceId = "test-host",
    timestamp = "2026-10-30T12:00:00.0000000+09:00",
    checksum = "0123456789abcdef",
    send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    log = (text: string) => `00|${timestamp}|0038||${text}|${checksum}`;
  await send({ kind: "inputStarted", sourceId });
  await send({
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: `01|${timestamp}|86|Example|${checksum}`,
    sequence: 1,
    sourceId,
  });
  await send({
    elapsedMs: 10,
    imported: false,
    kind: "log",
    line: "[23:52:34.000] ChatLog 00:0038::testNetRegexTimeline",
    sequence: 2,
    sourceId,
  });
  await expect
    .poll(() =>
      page.evaluate(() => {
        const messages: unknown = Reflect.get(globalThis, "overlayMessages");
        if (Array.isArray(messages)) {
          return String(messages.at(-1));
        }
        return "";
      }),
    )
    .toContain('"sequence":2');
  await send({
    elapsedMs: 20,
    imported: false,
    kind: "log",
    line: log("cactbot test trigger countdown"),
    sequence: 3,
    sourceId,
  });
  await send({ elapsedMs: 2020, kind: "tick", sequence: 4, sourceId });
  await expect(page.getByText("Trigger countdown test", { exact: true })).toBeVisible();
});
