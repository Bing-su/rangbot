import examples from "$project/tests/fixtures/protocol-log-examples.json";
import { example as encounter } from "$project/tests/fixtures/synthetic-example/encounter";
import { inputAdapter as adapter } from "$src/engine/input/input-adapter";
import { replay } from "$src/engine/replay";
import { describe, expect, it, vi } from "vite-plus/test";

import { logInput as input } from "./log-input";
import { protocolLog as protocol } from "./protocol-log";

vi.setConfig({ testTimeout: 5000 });

describe("shared numbered-log input", () => {
  it.each(examples)("retains the complete $name source alongside its observation", ({ line }) => {
    const result = protocol.parse(line);
    if (result.kind !== "event") {
      throw new Error("Missing source record");
    }
    const read = input.read(line);
    expect(read.record).toEqual(result.event);
    expect(read.parsed.kind).toBe("event");
  });

  it("rejects an action record missing required fields from the current catalog", () => {
    const source = examples.find(
      (entry) => entry.name === "Ability" && !entry.line.startsWith("["),
    );
    if (source === undefined) {
      throw new Error("Missing action fixture");
    }
    const parts = source.line.split("|"),
      line = [...parts.slice(0, 47), parts.at(-1)].join("|"),
      result = input.read(line);
    expect(result.parsed).toEqual({ kind: "invalid" });
    expect(result.record).toBeUndefined();
  });

  it("delivers the pinned numbered examples identically in ordered live input and replay", () => {
    const events = examples.map(({ line }, index) => ({
        elapsedMs: index,
        imported: false,
        kind: "log",
        line,
        sequence: index + 1,
        sourceId: "parser-test",
      })),
      replayed = replay.runOrdered(encounter, "parser-test", events);
    let live = adapter.create(encounter, "parser-test");
    for (const [index, event] of events.entries()) {
      live = adapter.step(live, event).state;
      expect(live.session).toEqual(replayed.frames[index]?.state.session);
      expect(live.session.record?.raw).toBe(event.line);
    }
    const earlier = live.session,
      ticked = adapter.step(live, {
        elapsedMs: events.length,
        kind: "tick",
        sequence: events.length + 1,
        sourceId: "parser-test",
      });
    expect(ticked.state.session.record).toBeUndefined();
    expect(earlier.record).toBeDefined();
  });
});
