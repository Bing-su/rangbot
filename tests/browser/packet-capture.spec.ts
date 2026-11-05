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
          expectedPayloadBytes: 48,
        },
        {
          ...unseen,
          family: "ActorControlSelf",
          group: "ActorControlSelf",
          opcode: 633,
          expectedPayloadBytes: 32,
          actualPayloadBytes: 40,
          lastMismatchBytes: 40,
          lengthMismatches: 3,
          received: 3,
        },
        {
          ...unseen,
          family: "Ability1",
          group: "AbilityExtra",
          opcode: 101,
          expectedPayloadBytes: 124,
          actualPayloadBytes: 124,
          received: 1,
          produced: 1,
        },
        {
          ...unseen,
          family: "Ability8",
          group: "AbilityExtra",
          opcode: 102,
          expectedPayloadBytes: 636,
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
      post = (data: unknown) => globalThis.dispatchEvent(new MessageEvent("message", { data })),
      update = (status: string) =>
        post({
          ...inventory,
          status,
          samples:
            status === "Recording" || status === "Ready"
              ? [
                  { family: "ActorControlSelf", captureOnly: false, matching: 0, mismatched: 3 },
                  { family: "MapEffectSingle", captureOnly: true, matching: 2, mismatched: 0 },
                ]
              : [],
        });
    globalThis.addEventListener("load", () => {
      globalThis.addEventListener("fixture-packet-inventory", () => update("Idle"));
    });
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: (message: string) => {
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
  await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
  await page.getByRole("tab", { name: "Packet capture", exact: true }).click();
  await expect(page.getByRole("button", { name: "Replay JSON…" })).toBeDisabled();
  await page.evaluate(() => globalThis.dispatchEvent(new Event("fixture-packet-inventory")));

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
    await expect(inventory.getByRole("row").nth(1)).toContainText("Length mismatch");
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
  await inventory.getByRole("checkbox", { name: "Select ActorControlSelf" }).check();
  await inventory.getByRole("checkbox", { name: "Select Countdown" }).check();
  await inventory.getByRole("checkbox", { name: "Select MapEffect (single)" }).check();
  await capture.click();
  await expect(page.getByText("Recording packets…")).toBeVisible();
  await expect(page.getByText("0 matching · 3 mismatched")).toBeVisible();
  await expect(page.getByText("MapEffect (single) · 2 received", { exact: true })).toBeVisible();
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
    await page.getByRole("tab", { name: "Settings", exact: true }).click();
    await page.getByRole("tab", { name: "Language", exact: true }).click();
    await chooseSetting(page, "Interface language", "한국어");
    await page.getByRole("tab", { name: "진단", exact: true }).click();
    await page.getByRole("tab", { name: "패킷 캡처", exact: true }).click();
    await page.evaluate(() => globalThis.dispatchEvent(new Event("fixture-packet-inventory")));
    const name = "MapEffect (단일) 캡처 도움말";
    await page.getByRole("button", { name }).click();
    await expect(page.getByRole("dialog", { name })).toContainText("젤레니아 토벌전");
  });
});
