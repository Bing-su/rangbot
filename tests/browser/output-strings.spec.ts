/* oxlint-disable no-magic-numbers, max-statements -- Fixed records exercise player and party interpolation. */
import { expect, test } from "@playwright/test";

test("shows the localized local party member in the output-string test", async ({ page }) => {
  await page.addInitScript(() => {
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
  await page
    .getByRole("group", { name: "Encounter language" })
    .getByRole("button", { name: "한국어" })
    .click();
  const sourceId = "output-fixture",
    send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    log = async (sequence: number, line: string) =>
      send({ elapsedMs: sequence, imported: false, kind: "log", line, sequence, sourceId });
  await send({ kind: "inputStarted", sourceId });
  await log(1, "[12:00:00.000] Territory 01:86:Example");
  await log(2, "[12:00:00.000] ChangePrimaryPlayer 02:10000001:Test Player");
  await log(3, "[12:00:00.000] PlayerStats 0C:23:1:1:1:1:1:1:1:1:1:1:1:1:1:1:0:1:0");
  await log(4, "[12:00:00.000] PartyList 0B:1:10000001");
  await log(5, "[12:00:00.000] ChatLog 00:0038::cactbot outputStrings 테스트");
  await expect(
    page.getByText("player = Test, player.job = 음유, player.bogus = ???", { exact: true }),
  ).toBeVisible();
  await page
    .getByRole("group", { name: "Encounter language" })
    .getByRole("button", { name: "English" })
    .click();
  await expect(
    page.getByText("player = Test, player.job = BRD, player.bogus = ???", { exact: true }),
  ).toBeVisible();
});
