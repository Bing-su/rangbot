import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { expect, test } from "@playwright/test";

import { chooseSetting } from "./settings-controls";

test("shows the packet inventory and captures only the selected groups", async ({ page }) => {
  await page.addInitScript(() => {
    const build = "2026.10.06.0000.0000",
      region = "Korean",
      unseen = {
        actualPayloadBytes: null,
        decodeLogId: null,
        decodeRejected: 0,
        firstSequence: null,
        lastMismatchBytes: null,
        lastSequence: null,
        lengthMismatches: 0,
        noOutput: 0,
        produced: 0,
        queueRejected: 0,
        queued: 0,
        received: 0,
      },
      layouts = [
        {
          ...unseen,
          family: "Countdown",
          group: "Countdown",
          opcode: 594,
          minimumPayloadBytes: 59,
        },
        {
          ...unseen,
          family: "ActorControlSelf",
          group: "ActorControlSelf",
          opcode: 633,
          minimumPayloadBytes: 32,
          actualPayloadBytes: 31,
          lastMismatchBytes: 31,
          lengthMismatches: 3,
          received: 3,
        },
        {
          ...unseen,
          family: "Ability1",
          group: "AbilityExtra",
          opcode: 101,
          minimumPayloadBytes: 28,
          actualPayloadBytes: 124,
          received: 1,
          produced: 1,
        },
        {
          ...unseen,
          family: "Ability8",
          group: "AbilityExtra",
          opcode: 102,
          minimumPayloadBytes: 630,
        },
      ],
      inventory = {
        kind: "packetCaptureStatus",
        build,
        region,
        groups: ["Countdown", "ActorControlSelf", "AbilityExtra", "MapEffectSingle"],
        captureOnlyGroups: ["MapEffectSingle"],
        layouts,
      },
      // Keep the mock self-contained when Playwright serializes it.
      // oxlint-disable-next-line unicorn/consistent-function-scoping
      post = (data: InputFixture) =>
        globalThis.dispatchEvent(new MessageEvent("message", { data })),
      update = (status: string) =>
        post({
          ...inventory,
          status,
          layouts: layouts.map((layout) =>
            status === "Recording" && layout.family === "Countdown"
              ? Object.assign({}, layout, {
                  received: 1,
                  lengthMismatches: 1,
                  actualPayloadBytes: 58,
                  lastMismatchBytes: 58,
                })
              : layout,
          ),
          samples:
            status === "Recording" || status === "Ready"
              ? [
                  { family: "ActorControlSelf", captureOnly: false, matching: 0, mismatched: 3 },
                  { family: "MapEffectSingle", captureOnly: true, matching: 2, mismatched: 0 },
                  { family: "Ability1", captureOnly: false, matching: 2, mismatched: 1 },
                  { family: "Ability8", captureOnly: false, matching: 3, mismatched: 0 },
                ]
              : [],
        });
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: (message: string) => {
            if (message === "rangbot:capture:status") {
              update("Idle");
            }
            if (
              message ===
              `rangbot:capture:start:${build}:${region}:ActorControlSelf,Countdown,MapEffectSingle`
            ) {
              update("Recording");
            }
            if (message === "rangbot:capture:stop") {
              update("Ready");
            }
            if (message === "rangbot:capture:replay") {
              post({ kind: "packetReplayStatus", status: "Completed" });
            }
            if (message === "rangbot:capture:save") {
              update("Saved");
            }
          },
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });

  await page.goto("/");
  // This fixture has no surface transport; settle its expected error before measuring table positions.
  await expect(page.getByText("Could not update the game overlay.")).toBeVisible();
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  if (!(await page.getByRole("tab", { name: "Packet capture", exact: true }).isVisible())) {
    await page.getByRole("tab", { name: "Developer tools", exact: true }).click();
  }
  await page.getByRole("tab", { name: "Packet capture", exact: true }).click();
  await expect(page.getByRole("button", { name: "Replay JSON…" })).toBeEnabled();

  const inventory = page.getByRole("table", { name: "Packet inventory" }),
    capture = page.getByRole("button", { name: "Capture selected" });
  await test.step("opens packet help independently of the decoder details", async () => {
    const helpPositions = await inventory
      .getByRole("button", { name: /capture help$/ })
      .evaluateAll((buttons) => buttons.map((button) => button.getBoundingClientRect().x));
    expect(helpPositions).toHaveLength(4);
    expect(new Set(helpPositions).size).toBe(1);
    const help = inventory.getByRole("button", { name: "MapEffect (single) capture help" });
    await help.press("Enter");
    const popover = page.getByRole("dialog", { name: "MapEffect (single) capture help" });
    await expect(popover).toContainText("two separate bloom transitions");
    await page.keyboard.press("Escape");
    await expect(popover).toBeHidden();
    await expect(help).toBeFocused();

    const countdown = inventory.getByRole("button", {
      name: "Countdown capture help",
      exact: true,
    });
    await countdown.click();
    await expect(page.getByRole("dialog", { name: "Countdown capture help" })).toContainText(
      "start a 10-second countdown",
    );
    await page.keyboard.press("Escape");
    await expect(capture).toBeDisabled();
  });
  await test.step("shows evidence and unavailable layouts", async () => {
    await expect(capture).toBeDisabled();
    await expect(inventory.getByRole("row", { name: /ActorControlSelf/ })).toContainText(
      "Payload too short",
    );
    await expect(inventory.getByRole("row", { name: /AbilityExtra/ })).toContainText("Partial");
    await expect(inventory.getByRole("row", { name: /Countdown/ })).toContainText("Not received");
    await expect(
      inventory.getByRole("checkbox", { name: "Select MapEffect (single)" }),
    ).toBeEnabled();
    await expect(inventory.getByRole("row", { name: /MapEffect \(single\)/ })).toContainText(
      "Capture only",
    );
    const variants = inventory.getByRole("button", { name: "AbilityExtra", exact: true });
    await variants.press("Enter");
    await expect(variants).toHaveAttribute("aria-expanded", "true");
    await expect(inventory.getByText("Ability8", { exact: true })).toBeVisible();
    await expect(inventory.getByRole("listitem").filter({ hasText: "Ability8" })).toContainText(
      "Not received",
    );
  });
  await test.step("selects and clears capturable packets", async () => {
    const selectAll = inventory.getByRole("checkbox", { name: "Select all capturable packets" });
    await inventory.getByRole("checkbox", { name: "Select Countdown" }).check();
    await expect(selectAll).toHaveAttribute("aria-checked", "mixed");
    await selectAll.click();
    await expect(page.getByText("4 selected")).toBeVisible();
    await expect(
      inventory.getByRole("checkbox", { name: "Select MapEffect (single)" }),
    ).toBeChecked();
    await inventory.getByRole("checkbox", { name: "Clear packet selection" }).click();
    await expect(capture).toBeDisabled();
  });
  await test.step("starts recording without moving the inventory", async () => {
    await inventory.getByRole("checkbox", { name: "Select ActorControlSelf" }).check();
    await inventory.getByRole("checkbox", { name: "Select Countdown" }).check();
    await inventory.getByRole("checkbox", { name: "Select MapEffect (single)" }).check();
    const tableTop = (await inventory.boundingBox())?.y,
      columns = await inventory.locator("thead th").evaluateAll((cells) =>
        cells.map((cell) => ({
          x: cell.getBoundingClientRect().x,
          width: cell.getBoundingClientRect().width,
        })),
      ),
      rowBounds = await inventory.locator("tbody tr").evaluateAll((rows) =>
        rows.map((row) => ({
          y: row.getBoundingClientRect().y,
          height: row.getBoundingClientRect().height,
        })),
      );
    await capture.click();
    await expect(page.getByText("Recording packets…")).toBeVisible();
    await expect(page.getByText("0 matching · 3 mismatched")).toBeVisible();
    await expect(
      inventory.getByRole("row", { name: /MapEffect \(single\)/ }).getByRole("button", {
        name: "Captured samples · MapEffect (single)",
      }),
    ).toHaveText("2");
    expect((await inventory.boundingBox())?.y).toBe(tableTop);
    expect(
      await inventory.locator("thead th").evaluateAll((cells) =>
        cells.map((cell) => ({
          x: cell.getBoundingClientRect().x,
          width: cell.getBoundingClientRect().width,
        })),
      ),
    ).toEqual(columns);
    expect(
      await inventory.locator("tbody tr").evaluateAll((rows) =>
        rows.map((row) => ({
          y: row.getBoundingClientRect().y,
          height: row.getBoundingClientRect().height,
        })),
      ),
    ).toEqual(rowBounds);
    await expect(inventory.getByRole("row", { name: /AbilityExtra/ })).toContainText(
      "5 matching · 1 mismatched",
    );
  });
  await test.step("shows individual variant counts without expanding the table", async () => {
    const sample = inventory.getByRole("button", {
        name: "Captured samples · AbilityExtra",
        exact: true,
      }),
      bounds = await inventory.boundingBox();
    await sample.click();
    const details = page.getByRole("dialog", { name: "Captured samples · AbilityExtra" });
    await expect(details).toContainText("Ability1 · 2 matching · 1 mismatched");
    await expect(details).toContainText("Ability8 · 3 matching · 0 mismatched");
    // Focusing the popover may scroll its trigger into view; the table must keep its size.
    expect(await inventory.boundingBox()).toMatchObject({
      width: bounds?.width,
      height: bounds?.height,
    });
    await page.keyboard.press("Escape");
    await expect(sample).toBeFocused();
  });
  await test.step("keeps the stopped sample available for saving and replay", async () => {
    await page.getByRole("button", { name: "Stop capture", exact: true }).click();
    await expect(page.getByText("Capture stopped. Save or discard.")).toBeVisible();
    await page.getByRole("button", { name: "Discard capture" }).click();
    await expect(page.getByRole("alertdialog")).toBeVisible();
    await page.getByRole("button", { name: "Cancel", exact: true }).click();
    await page.getByRole("button", { name: "Save capture" }).click();
    await expect(page.getByText("Capture saved.")).toBeVisible();
    await page.getByRole("button", { name: "Replay JSON…" }).click();
    await expect(page.getByText("Replay complete")).toBeVisible();
  });
  await test.step("uses the Korean duty name in capture help", async () => {
    await page.getByRole("tab", { name: "App settings", exact: true }).click();
    await chooseSetting(page, "Interface language", "한국어");
    await page.getByRole("tab", { name: "진단", exact: true }).click();
    if (!(await page.getByRole("tab", { name: "패킷 캡처", exact: true }).isVisible())) {
      await page.getByRole("tab", { name: "개발자 도구", exact: true }).click();
    }
    await page.getByRole("tab", { name: "패킷 캡처", exact: true }).click();
    await page.evaluate(() => globalThis.dispatchEvent(new Event("fixture-packet-inventory")));
    const name = "MapEffect (단일) 캡처 도움말";
    await page.getByRole("button", { name }).click();
    await expect(page.getByRole("dialog", { name })).toContainText("젤레니아 토벌전");
  });
});
