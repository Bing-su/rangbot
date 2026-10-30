import { afterEach, describe, expect, it, vi } from "vite-plus/test";

import hostSpike from "./host-spike";

describe("experimental host messages", () => {
  afterEach(() => vi.unstubAllGlobals());
  it("removes the listener when the view is disposed", () => {
    const target = new EventTarget(),
      receive = vi.fn(),
      expectedCount = 1,
      bridge = {
        addEventListener: target.addEventListener.bind(target),
        removeEventListener: target.removeEventListener.bind(target),
      },
      verify = () => {
        const stop = hostSpike.listen(receive);
        target.dispatchEvent(
          new MessageEvent("message", { data: { imported: 0, kind: "spikeCounts", live: 0 } }),
        );
        expect(receive).toHaveBeenCalledTimes(expectedCount);
        stop();
        target.dispatchEvent(
          new MessageEvent("message", { data: { imported: 0, kind: "spikeCounts", live: 0 } }),
        );
        expect(receive).toHaveBeenCalledTimes(expectedCount);
      };
    vi.stubGlobal("chrome", { webview: bridge });
    verify();
  });
});
