import type { replayRecordingSchema } from "$src/engine/replay-recording";
import { z } from "zod";

export async function prepareReplayExport(
  recording: z.output<typeof replayRecordingSchema>,
  signal: AbortSignal,
): Promise<Blob> {
  signal.throwIfAborted();
  const worker = new Worker(new URL("./replay-export.worker.ts", import.meta.url), {
    type: "module",
  });
  let abort: (() => void) | undefined;
  try {
    return await new Promise<Blob>((resolve, reject) => {
      abort = () => reject(new Error("Replay export cancelled"));
      signal.addEventListener("abort", abort, { once: true });
      worker.addEventListener("error", () => reject(new Error("Replay export worker failed")));
      worker.addEventListener("messageerror", () =>
        reject(new Error("Invalid replay export response")),
      );
      worker.addEventListener("message", (event: MessageEvent<unknown>) => {
        const result = z.instanceof(Blob).safeParse(event.data);
        if (result.success) {
          resolve(result.data);
        } else {
          reject(new Error("Replay export refused"));
        }
      });
      // oxlint-disable-next-line unicorn/require-post-message-target-origin -- Dedicated workers have no target origin argument.
      worker.postMessage(recording);
    });
  } finally {
    if (abort !== undefined) {
      signal.removeEventListener("abort", abort);
    }
    worker.terminate();
  }
}
