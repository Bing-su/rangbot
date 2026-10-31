import { expect, test } from "@playwright/test";

// Verify option persistence and one-shot casting in a single live session.
// oxlint-disable-next-line max-statements
test("uses and persists the Summerford trigger option without reconnecting", async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    Reflect.set(globalThis, "configMessages", messages);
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
  const sourceId = "test-option",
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
    line: "[12:00:00.000] Territory 01:86:Zone",
    sequence: 1,
    sourceId,
  });
  await page.getByLabel("Summerford test output").fill("Hello!");
  await send({
    elapsedMs: 1,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::cactbot test config",
    sequence: 2,
    sourceId,
  });
  await expect(page.getByText("Config Value: Hello!", { exact: true })).toBeVisible();
  await expect(page.getByRole("list", { name: "Recent alerts" })).toContainText("configValue");
  await expect(page.getByRole("list", { name: "Recent alerts" })).not.toContainText("Hello!");
  await send({
    elapsedMs: 2,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::cactbot test combatant cast",
    sequence: 3,
    sourceId,
  });
  await send({
    elapsedMs: 3,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] StartsCasting 14:40000001:Dummy:0005:Spell:10000001:Player:5.00:0:0:0:0",
    sequence: 4,
    sourceId,
  });
  await expect(
    page.getByText("ID 40000001 is casting spell ID 0005", { exact: true }),
  ).toBeVisible();
  await send({
    elapsedMs: 4,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:001D::You bid farewell to the striking dummy.",
    sequence: 5,
    sourceId,
  });
  await expect(page.getByText("Config Value: Hello!", { exact: true })).not.toBeVisible();
  await expect(page.getByRole("list", { name: "Recent alerts" })).toContainText("configValue");
  await expect(
    page.getByText("ID 40000001 is casting spell ID 0005", { exact: true }),
  ).not.toBeVisible();
  await page.reload();
  await expect(page.getByLabel("Summerford test output")).toHaveValue("Hello!");
});
