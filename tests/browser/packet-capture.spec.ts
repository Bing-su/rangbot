import { expect, test } from "@playwright/test";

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
              ? [{ family: "ActorControlSelf", matching: 0, mismatched: 3 }]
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
            if (message === `rangbot:capture:start:${build}:${region}:ActorControlSelf,Countdown`) {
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
  await page.getByRole("button", { name: "Packet inventory", exact: true }).click();
  await expect(page.getByRole("button", { name: "Choose capture file…" })).toBeDisabled();
  await page.evaluate(() => globalThis.dispatchEvent(new Event("fixture-packet-inventory")));

  const inventory = page.getByRole("table", { name: "Packet inventory" }),
    capture = page.getByRole("button", { name: "Capture selected" });
  await test.step("shows evidence and unavailable layouts", async () => {
    await expect(capture).toBeDisabled();
    await expect(inventory.getByRole("row").nth(1)).toContainText("Length mismatch");
    await expect(inventory.getByRole("row", { name: /AbilityExtra/ })).toContainText("Partial");
    await expect(inventory.getByRole("row", { name: /Countdown/ })).toContainText("Not received");
    await expect(
      inventory.getByRole("checkbox", { name: "Select MapEffect (single)" }),
    ).toBeDisabled();
    const variants = inventory.getByRole("button", { name: "AbilityExtra" });
    await variants.press("Enter");
    await expect(variants).toHaveAttribute("aria-expanded", "true");
    await expect(inventory.getByText("Ability8", { exact: true })).toBeVisible();
  });
  await test.step("selects and clears only supported packets", async () => {
    const selectAll = inventory.getByRole("checkbox", { name: "Select all supported packets" });
    await inventory.getByRole("checkbox", { name: "Select Countdown" }).check();
    await expect(selectAll).toHaveAttribute("aria-checked", "mixed");
    await selectAll.click();
    await expect(page.getByText("3 selected")).toBeVisible();
    await expect(
      inventory.getByRole("checkbox", { name: "Select MapEffect (single)" }),
    ).not.toBeChecked();
    await inventory.getByRole("checkbox", { name: "Clear packet selection" }).click();
    await expect(capture).toBeDisabled();
  });
  await inventory.getByRole("checkbox", { name: "Select ActorControlSelf" }).check();
  await inventory.getByRole("checkbox", { name: "Select Countdown" }).check();
  await capture.click();
  await expect(page.getByText("Recording server packets.")).toBeVisible();
  await expect(page.getByText("0 matching · 3 mismatched")).toBeVisible();
  await test.step("keeps the stopped sample available for saving and replay", async () => {
    await page.getByRole("button", { name: "Stop capture", exact: true }).click();
    await expect(
      page.getByText("Capture stopped. Save the sample to replay it later."),
    ).toBeVisible();
    await page.getByRole("button", { name: "Discard capture" }).click();
    await expect(page.getByRole("alertdialog")).toBeVisible();
    await page.getByRole("button", { name: "Cancel", exact: true }).click();
    await page.getByRole("button", { name: "Save capture" }).click();
    await expect(page.getByText("Sample saved locally.")).toBeVisible();
    await page.getByRole("button", { name: "Choose capture file…" }).click();
    await expect(page.getByText("Replay complete")).toBeVisible();
  });
});
