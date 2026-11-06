import { gain, log, run } from "$src/content/encounters/07-dt/hunts/test-support";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it("shares Heshuala's stored buff evidence with its later release rule", () => {
  const { frames, current } = run("dt-hunt-heshuala", [
    gain(2, 100, "F89"),
    log(3, 200, "StatusRemove 1E:F8B:Charge:0.00:40000001:Boss:40000001:Boss:00:50000:50000"),
  ]);
  expect(frames.flatMap((frame) => frame.alerts).map((alert) => alert.messageKey)).toEqual([
    "laterIntercards",
    "intercards",
  ]);
  expect(current.sharedState).toEqual({ safe: null });
});
