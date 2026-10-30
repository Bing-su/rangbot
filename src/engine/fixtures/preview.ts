/* oxlint-disable no-magic-numbers -- Synthetic replay events use explicit sequence numbers. */
import inputAdapter from "../input-adapter";
import replay from "../replay";
import example from "./example";

const sourceId = "synthetic-preview",
  start = () =>
    replay.runOrdered(example, sourceId, [
      {
        elapsedMs: 0,
        imported: false,
        kind: "log",
        line: "[12:00:00.000] Territory 01:123:Example",
        sequence: 1,
        sourceId,
      },
      {
        elapsedMs: 0,
        imported: false,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Test:40000001:Boss:1.00:0:0:0:0",
        sequence: 2,
        sourceId,
      },
    ]).current,
  advance = (current: ReturnType<typeof start>, elapsedMs: number) =>
    inputAdapter.step(current, {
      elapsedMs,
      kind: "tick",
      sequence: (current.session.sequence ?? 0) + 1,
      sourceId,
    }).state,
  preview = { advance, start };

export default preview;
