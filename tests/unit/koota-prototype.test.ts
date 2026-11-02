/* oxlint-disable one-var, no-ternary -- Fixtures use fixed event times and immutable variants. */
import { describe, expect, test } from "vite-plus/test";

import { create } from "../../spikes/koota/prototype";
import type { Input } from "../../spikes/koota/prototype";

const party = {
    at: 0,
    kind: "party",
    members: ["A", "B", "C", "D", "E", "F", "G", "H"],
    self: "A",
  } as const,
  topInputs: Input[] = [
    { ...party, members: [...party.members] },
    { at: 10, effect: "stack", kind: "topEffect", target: "A" },
    { at: 20, effect: "stack", kind: "topEffect", target: "B" },
    ...["E", "F", "G", "H"].map((target) => ({
      at: 30,
      effect: "spread" as const,
      kind: "topEffect" as const,
      target,
    })),
    { at: 31, effect: "stack", kind: "topEffect", target: "outside" },
    { at: 40, kind: "topComplete" },
    { at: 510, kind: "tick" },
  ],
  replay = (inputs: Input[]) => {
    const engine = create();
    try {
      return inputs.map((input) => engine.step(input));
    } finally {
      engine.destroy();
    }
  };

describe("Koota encounter experiment", () => {
  test("TOP resolves the partner and opposite group after collecting effects", () => {
    const frames = replay(topInputs);
    expect(frames.at(-1)?.alerts).toEqual([
      { kind: "top", opposites: ["C", "D"], partner: "B", result: "stack" },
    ]);
    expect(replay(topInputs)).toEqual(frames);
    const unmarked = topInputs.map((input) =>
      input.kind === "party" ? { ...input, self: "C" } : input,
    );
    expect(replay(unmarked).at(-1)?.alerts).toEqual([
      { kind: "top", opposites: ["A", "B"], partner: "D", result: "unmarked" },
    ]);
    const spread = topInputs.map((input) =>
      input.kind === "party" ? { ...input, self: "E" } : input,
    );
    expect(replay(spread).at(-1)?.alerts).toEqual([{ kind: "top", result: "spread" }]);
  });

  test("TOP does not treat incomplete evidence as unmarked players", () => {
    const withoutComplete = topInputs.filter((input) => input.kind !== "topComplete");
    expect(replay(withoutComplete).at(-1)?.alerts).toEqual([{ kind: "top", result: "unknown" }]);
    const missingParty = topInputs.map((input) =>
      input.kind === "party" ? { ...input, members: input.members.slice(0, 7) } : input,
    );
    expect(replay(missingParty).at(-1)?.alerts).toEqual([{ kind: "top", result: "unknown" }]);
  });

  test("P10S evaluates later entangle or tether evidence, not just the state at scheduling", () => {
    const initial: Input[] = [
        { ...party, members: [...party.members] },
        { at: 100, kind: "p10Stack", target: "B" },
      ],
      normal = replay([...initial, { at: 600, kind: "tick" }]),
      entangled = replay([
        ...initial,
        { at: 300, kind: "p10Entangle", target: "A" },
        { at: 600, kind: "tick" },
      ]),
      tethered = replay([
        ...initial,
        { at: 300, kind: "p10Tether", target: "A" },
        { at: 600, kind: "tick" },
      ]);
    expect(normal.at(-1)?.alerts).toEqual([{ kind: "p10", result: "stack" }]);
    expect(entangled.at(-1)?.alerts).toEqual([{ kind: "p10", result: "none" }]);
    expect(tethered.at(-1)?.alerts).toEqual([{ kind: "p10", result: "none" }]);
  });

  test("P10S suppresses the general stack response for the marked player", () => {
    const frames = replay([
      { ...party, members: [...party.members] },
      { at: 100, kind: "p10Stack", target: "A" },
      { at: 600, kind: "tick" },
    ]);
    expect(frames.at(-1)?.alerts).toEqual([{ kind: "p10", result: "none" }]);
  });

  test("preserves prior frames after world mutation, wipe and source loss", () => {
    const engine = create();
    engine.step({ ...party, members: [...party.members] });
    const first = engine.step({ at: 10, effect: "stack", kind: "topEffect", target: "A" }),
      saved = structuredClone(first);
    engine.step({ at: 20, effect: "spread", kind: "topEffect", target: "A" });
    engine.step({ at: 30, kind: "p10Stack", target: "B" });
    expect(engine.step({ at: 40, kind: "wipe" }).topDue).toBeUndefined();
    expect(engine.step({ at: 1000, kind: "tick" }).alerts).toEqual([]);
    expect(engine.step({ at: 1100, kind: "sourceLost" }).members).toEqual([]);
    engine.destroy();
    expect(first).toEqual(saved);
  });

  test("releases worlds across repeated replays", () => {
    for (let attempt = 0; attempt < 32; attempt++) {
      expect(replay(topInputs).at(-1)?.alerts[0]?.kind).toBe("top");
    }
  });

  test("handles late ticks, simultaneous inputs and suppression deterministically", () => {
    const frames = replay([
      { ...party, members: [...party.members] },
      { at: 100, kind: "p10Stack", target: "B" },
      { at: 200, kind: "p10Stack", target: "C" },
      { at: 700, kind: "p10Entangle", target: "A" },
      { at: 800, kind: "tick" },
    ]);
    expect(frames[3]?.alerts).toEqual([{ kind: "p10", result: "stack" }]);
    expect(frames[4]?.alerts).toEqual([]);
    const sameTime = replay([
      { ...party, members: [...party.members] },
      { at: 100, kind: "p10Stack", target: "B" },
      { at: 600, kind: "p10Entangle", target: "A" },
    ]);
    expect(sameTime.at(-1)?.alerts).toEqual([{ kind: "p10", result: "none" }]);
    expect(() =>
      replay([
        { at: 1, kind: "tick" },
        { at: 0, kind: "tick" },
      ]),
    ).toThrow();
  });

  test("clears P10S mechanic marks without losing party information", () => {
    const frames = replay([
      { ...party, members: [...party.members] },
      { at: 100, kind: "p10Tether", target: "A" },
      { at: 200, kind: "p10Stack", target: "B" },
      { at: 300, kind: "p10Cleanup" },
      { at: 700, kind: "tick" },
    ]);
    expect(frames.at(-1)?.alerts).toEqual([{ kind: "p10", result: "stack" }]);
    expect(frames.at(-1)?.members).toHaveLength(8);
    expect(frames[1]?.observed.find((entry) => entry.id === "A")?.tether).toBe(true);
  });

  test("source loss cancels an alert due at the same time", () => {
    const frames = replay([
      { ...party, members: [...party.members] },
      { at: 100, kind: "p10Stack", target: "B" },
      { at: 600, kind: "sourceLost" },
      { at: 700, kind: "tick" },
    ]);
    expect(frames[2]?.alerts).toEqual([]);
    expect(frames[2]?.members).toEqual([]);
    expect(frames[3]?.alerts).toEqual([]);
  });

  test("delivers overdue mechanics in due-time order", () => {
    const frames = replay([
      { ...party, members: [...party.members] },
      { at: 100, kind: "p10Stack", target: "B" },
      { at: 200, effect: "stack", kind: "topEffect", target: "A" },
      { at: 1000, kind: "tick" },
    ]);
    expect(frames.at(-1)?.alerts).toEqual([
      { kind: "p10", result: "stack" },
      { kind: "top", result: "unknown" },
    ]);
  });
});
