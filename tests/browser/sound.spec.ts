/* oxlint-disable no-magic-numbers -- The fixture uses explicit synthetic input times. */
import { expect, test } from "@playwright/test";

// Exercise playback, muting, and persistence in one live session.
// oxlint-disable-next-line max-statements
test("plays and mutes the clap sound separately from speech", async ({ page }) => {
  await page.addInitScript(() => {
    const calls: string[] = [];
    Reflect.set(globalThis, "soundCalls", calls);
    class FakeAudio {
      volume = 1;
      addEventListener() {}
      pause() {
        calls.push("pause");
      }
      play() {
        calls.push(`play:${this.volume}`);
        return Promise.resolve();
      }
    }
    Reflect.set(globalThis, "Audio", FakeAudio);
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
  const sourceId = "sound-test",
    send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    calls = async () => page.evaluate(() => String(Reflect.get(globalThis, "soundCalls")));
  await send({ kind: "inputStarted", sourceId });
  await send({
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] Territory 01:86:Zone",
    sequence: 1,
    sourceId,
  });
  await send({
    elapsedMs: 1,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:001D::You clap for the striking dummy.",
    sequence: 2,
    sourceId,
  });
  await expect.poll(calls).toContain("play:0.3");
  await page.getByRole("button", { name: "Mute sound effects" }).click();
  await expect.poll(calls).toContain("pause");
  await send({
    elapsedMs: 2,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:001D::You clap for the striking dummy.",
    sequence: 3,
    sourceId,
  });
  await expect.poll(calls).toBe("play:0.3,pause");
  await page.reload();
  await expect(page.getByRole("button", { name: "Enable sound effects" })).toBeVisible();
});

test("reports sound playback failure without disconnecting input", async ({ page }) => {
  await page.addInitScript(() => {
    class FailedAudio {
      volume = 1;
      addEventListener() {}
      pause() {}
      play() {
        return Promise.reject(new Error("blocked"));
      }
    }
    Reflect.set(globalThis, "Audio", FailedAudio);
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
  const sourceId = "failed-sound",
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
  await send({
    elapsedMs: 1,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:001D::You clap for the striking dummy.",
    sequence: 2,
    sourceId,
  });
  await expect(
    page.getByText("Sound effect playback failed. Check the audio device."),
  ).toBeVisible();
  await send({
    elapsedMs: 2,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] ChatLog 00:0038::cactbot lang",
    sequence: 3,
    sourceId,
  });
  await expect(page.getByText("Language: unknown", { exact: true })).toBeVisible();
});
