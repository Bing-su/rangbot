import { replayRecordingSchema } from "$src/engine/replay-recording";

globalThis.addEventListener("message", (event: MessageEvent<unknown>) => {
  try {
    const recording = replayRecordingSchema.parse(event.data);
    // oxlint-disable-next-line unicorn/require-post-message-target-origin -- Dedicated workers reply only to their creator.
    globalThis.postMessage(new Blob([JSON.stringify(recording)], { type: "application/json" }));
  } catch {
    // Do not include private payloads or validation messages in the failure response.
    // oxlint-disable-next-line unicorn/require-post-message-target-origin -- Dedicated workers reply only to their creator.
    globalThis.postMessage(null);
  }
});
