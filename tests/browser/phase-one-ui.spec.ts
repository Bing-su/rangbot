import { expect, test } from "@playwright/test";

test("copies filtered logs, keeps summaries selectable, and reports clipboard failures", async ({
  page,
}) => {
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
          postMessage: () => undefined,
        },
      },
    });
    Object.defineProperty(navigator, "clipboard", {
      configurable: true,
      value: {
        writeText: async (text: string) => {
          if (Reflect.get(globalThis, "denyCopy") === true) {
            throw new Error("Clipboard denied");
          }
          Reflect.set(globalThis, "logCopy", text);
        },
      },
    });
  });
  await page.goto("/");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", {
        data: {
          kind: "pluginLog",
          entries: [
            { id: 1, time: 1, level: "info", source: "connection", code: "CONNECTION_ONLY" },
            { id: 2, time: 2, level: "warning", source: "packets", code: "PACKET_WARNING" },
          ],
        },
      }),
    ),
  );
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await page.getByRole("tab", { name: "Plugin Log" }).click();
  await test.step("copy only the selected source and retain text selection", async () => {
    await page.getByRole("combobox", { name: "Source" }).click();
    await page.getByRole("option", { name: "Packets", exact: true }).click();
    const summary = page.getByRole("list", { name: "Recent diagnostics" }).locator("p").first();
    await expect(summary).toContainText("PACKET_WARNING");
    expect(await summary.evaluate((element) => element.closest("button"))).toBeNull();
    await expect(summary).toHaveCSS("color", "rgb(137, 96, 19)");
    await page.getByRole("button", { name: "Copy filtered logs" }).click();
    await expect(page.getByText("Copied", { exact: true })).toBeVisible();
    const copied = await page.evaluate(() => String(Reflect.get(globalThis, "logCopy")));
    expect(copied).toContain("PACKET_WARNING");
    expect(copied).not.toContain("CONNECTION_ONLY");
    await page.screenshot({ path: "test-results/phase-one-log.png" });
  });
  await test.step("surface a denied clipboard and disable copying an empty result", async () => {
    await page.evaluate(() => Reflect.set(globalThis, "denyCopy", true));
    await page.getByRole("button", { name: "Copy filtered logs" }).click();
    await expect(page.getByText("Copy failed", { exact: true })).toBeVisible();
    await page.getByRole("combobox", { name: "Level" }).click();
    await page.getByRole("option", { name: "Error", exact: true }).click();
    await expect(page.getByRole("button", { name: "Copy filtered logs" })).toBeDisabled();
  });
});

test("uses available settings width and keeps positioning actions still", async ({ page }) => {
  // Keep the simulated host connected while screenshots and layout assertions run.
  await page.clock.install({ time: new Date("2026-11-07T12:00:00Z") });
  await page.clock.pauseAt(new Date("2026-11-07T13:00:00Z"));
  await page.setViewportSize({ width: 1100, height: 760 });
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
          postMessage: (message: string) => {
            if (message.startsWith("rangbot:position:")) {
              globalThis.dispatchEvent(
                new MessageEvent("message", {
                  data: {
                    kind: "positionStatus",
                    enabled: message.endsWith(":on"),
                  },
                }),
              );
            }
          },
        },
      },
    });
    localStorage.setItem("rangbot.act.setup", "position");
  });
  await page.goto("/");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", {
        data: {
          kind: "spikeCounts",
          live: 5,
          imported: 2,
          packetProfile: "Active",
        },
      }),
    ),
  );
  const preview = page.getByRole("img", { name: "Example timeline and alert" }),
    size = page.getByRole("combobox", { name: "Text and icon scale" });
  expect((await preview.boundingBox())?.x).toBeGreaterThan((await size.boundingBox())?.x ?? 0);
  await expect(page.getByRole("tabpanel", { name: "Overlay", exact: true })).not.toContainText(
    "Packet profile",
  );
  const move = page.getByRole("button", { name: "Move / resize overlay" });
  await move.scrollIntoViewIfNeeded();
  const before = await move.boundingBox(),
    finish = page.getByRole("button", { name: "Finish positioning" });
  await move.click();
  expect(await finish.boundingBox()).toEqual(before);
  await expect(page.getByRole("button", { name: "Cancel", exact: true })).toBeVisible();
  await page.screenshot({ path: "test-results/phase-one-positioning.png" });
  await page.getByRole("button", { name: "Cancel", exact: true }).click();
  expect(await move.boundingBox()).toEqual(before);
  await expect(page.getByRole("button", { name: "Cancel", exact: true })).toBeHidden();
  await test.step("verify the Korean settings layout", async () => {
    await page.clock.resume();
    await page.getByRole("tab", { name: "Common", exact: true }).click();
    await page.getByRole("combobox", { name: "Interface language" }).click();
    await page.getByRole("option", { name: "한국어", exact: true }).click();
    await page.getByRole("tab", { name: "인카운터", exact: true }).click();
    await page.screenshot({ path: "test-results/phase-one-overlay.png", animations: "disabled" });
  });
});
