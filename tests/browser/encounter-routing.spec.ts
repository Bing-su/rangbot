/* oxlint-disable no-magic-numbers, max-statements -- Each input makes the zone transitions explicit. */
import { expect, test } from "@playwright/test";

test("switches live content and translations when the observed territory changes", async ({
  page,
}) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    Reflect.set(globalThis, "routingMessages", messages);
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
  await page.goto("/?auto=1");
  await expect
    .poll(() => page.evaluate(() => String(Reflect.get(globalThis, "routingMessages"))))
    .toContain('"text":"testNetRegexTimeline"');
  const sourceId = "router-fixture",
    send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    log = async (sequence: number, line: string) =>
      send({ elapsedMs: sequence, imported: false, kind: "log", line, sequence, sourceId });
  await send({ kind: "inputStarted", sourceId });
  await log(1, "[12:00:00.000] Territory 01:86:Example");
  await log(2, "[12:00:00.000] ChatLog 00:0038::testNetRegexTimeline");
  await expect(
    page.getByRole("list", { name: "Live timeline" }).getByText("Angry Dummy", { exact: true }),
  ).toBeVisible();
  await log(3, "[12:00:00.000] Territory 01:353:Example");
  await expect(
    page.getByText(
      "Partial E3N candidate; not verified for combat. If the zone is unknown, enter it after connecting.",
    ),
  ).toBeVisible();
  await expect(page.getByText("Angry Dummy", { exact: true })).not.toBeVisible();
  await log(
    4,
    "[12:00:00.000] StartsCasting 14:40000001:Leviathan:3FD0:Attack:10000001:Player:1.00:0:0:0:0",
  );
  await expect(page.getByText("Get Middle", { exact: true })).toBeVisible();
  await page
    .getByRole("group", { name: "Encounter language" })
    .getByRole("button", { name: "한국어" })
    .click();
  await expect(page.getByText("중앙으로", { exact: true })).toBeVisible();
  await log(5, "[12:00:00.000] Territory 01:123:Other");
  await expect(page.getByText("Connected; waiting to enter the target zone.")).toBeVisible();
  await expect(page.getByText("중앙으로", { exact: true })).not.toBeVisible();
  await page
    .getByRole("group", { name: "Encounter language" })
    .getByRole("button", { name: "English" })
    .click();
  await log(6, "[12:00:00.000] Territory 01:86:Example");
  await log(7, "[12:00:00.000] ChatLog 00:0038::testNetRegexTimeline");
  await expect(
    page.getByRole("list", { name: "Live timeline" }).getByText("Angry Dummy", { exact: true }),
  ).toBeVisible();
});
