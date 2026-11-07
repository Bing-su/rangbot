import protocol from "$project/tests/fixtures/protocol-log-examples.json";
import { replay } from "$src/engine/replay";
import { describe, expect, it, vi } from "vite-plus/test";

import { registeredMechanics } from "./registered-mechanics";

vi.setConfig({ testTimeout: 5000 });

const log = (elapsedMs: number, body: string) => ({
    kind: "log",
    elapsedMs,
    line: `[12:00:00.000] ${body}`,
  }),
  gain = (atMs: number, effect: string, target: string, seconds = 60) =>
    log(
      atMs,
      `StatusAdd 1A:${effect}:Effect:${seconds}.00:40000001:Boss:${target}:Player:00:50000:50000`,
    ),
  loss = (atMs: number, effect: string, target: string) =>
    log(
      atMs,
      `StatusRemove 1E:${effect}:Effect:0.00:40000001:Boss:${target}:Player:00:50000:50000`,
    ),
  tick = (elapsedMs: number) => ({ kind: "tick", elapsedMs }),
  primary = log(0, "ChangePrimaryPlayer 02:AB:Player"),
  run = (inputs: readonly (ReturnType<typeof log> | ReturnType<typeof tick>)[]) => {
    const { encounter } = registeredMechanics.top({ language: "en", playerId: "ab" }, "86"),
      result = replay.run(encounter, [
        { kind: "zoneSnapshot", zoneId: "86", elapsedMs: 0, sequence: 1 },
        ...inputs.map((input, index) => Object.assign({}, input, { sequence: index + 2 })),
      ]);
    return {
      ...result,
      alerts: result.frames.flatMap(({ alertChanges }) =>
        alertChanges.flatMap((change) => (change.kind === "upsert" ? [change.alert] : [])),
      ),
    };
  };

describe("Hello World actor identity", () => {
  it.each([
    { target: "AB", observedPlayer: true },
    { target: "000000ab", observedPlayer: true },
    { target: "000000AB", observedPlayer: false },
  ])(
    "joins mixed actor spellings for color and tower decisions %#",
    ({ target, observedPlayer }) => {
      const { current, alerts } = run([
        ...(observedPlayer ? [primary] : []),
        gain(1, "D6E", "AB"),
        gain(2, "D6E", "000000AC"),
        gain(3, "D6D", "000000AB"),
        gain(4, "D6D", "AC"),
        // A second spelling of the same defamation target must not become a third player.
        gain(5, "D6D", "ab"),
        gain(6, "D65", target),
        tick(600),
        log(1000, `StartsCasting 14:40000001:Boss:7B6F:Latent Defect:${target}:Player:5.0:0:0:0:0`),
        tick(1001),
      ]);
      expect(current.contentFailures).toEqual([]);
      expect(current.sharedState).toMatchObject({
        color: "red",
        defamation: ["000000AB", "000000AC"],
        smell: { "000000AB": "red", "000000AC": "red" },
        rot: { "000000AB": "blue" },
      });
      expect(alerts.find(({ messageKey }) => messageKey === "tower")).toMatchObject({
        values: { action: "Stack", color: "Blue" },
      });
      expect(alerts.filter(({ messageKey }) => messageKey === "unknown")).toEqual([]);
    },
  );

  it("retains conflicting smell evidence across actor aliases", () => {
    const { current } = run([primary, gain(1, "D6E", "AB"), gain(2, "D6F", "000000AB")]);
    expect(current.sharedState).toMatchObject({ smell: { "000000AB": "conflict" } });
  });

  it("removes rot when the loss uses a different spelling of the actor", () => {
    const { current } = run([primary, gain(1, "D65", "AB"), loss(2, "D65", "000000ab")]);
    expect(current.sharedState?.rot).toEqual({});
  });

  it("updates and removes one regression record for mixed spellings", () => {
    const updated = run([primary, gain(1, "DC9", "AB"), gain(2, "DCA", "000000AB")]),
      removed = run([primary, gain(1, "DC9", "AB"), loss(2, "DC9", "000000AB")]);
    expect(updated.current.sharedState?.regression).toEqual({ "000000AB": "remote" });
    expect(removed.current.sharedState?.regression).toEqual({});
  });

  it("uses the normalized key in the delayed spread guard and cleanup", () => {
    const { current, alerts } = run([primary, gain(1, "D65", "AB", 4), tick(1001)]);
    expect(alerts).toContainEqual(expect.objectContaining({ messageKey: "spread" }));
    expect(current.sharedState?.rot).toEqual({});
  });

  it("recognizes the local rot when deciding whether to pass it", () => {
    const ability = protocol.find(({ name, line }) => name === "Ability" && line.startsWith("21|"));
    if (ability === undefined) {
      throw new Error("Missing Ability protocol fixture");
    }
    const { current, alerts } = run([
      primary,
      gain(1, "D65", "ab"),
      { kind: "log", elapsedMs: 2, line: ability.line.replace("|F67|", "|7B5F|") },
    ]);
    expect(alerts).toContainEqual(expect.objectContaining({ messageKey: "passRot" }));
    expect(alerts.filter(({ messageKey }) => messageKey === "getRotUnknown")).toEqual([]);
    expect(current.sharedState?.rot).toEqual({});
  });

  it.each(["0", "E0000000"])("does not store absent actors under %s", (target) => {
    const { current } = run([
      primary,
      gain(1, "D6D", target),
      gain(2, "D6E", target),
      gain(3, "D65", target),
      gain(4, "DC9", target),
    ]);
    expect(current.contentFailures).toEqual([]);
    expect(current.sharedState).toMatchObject({ defamation: [] });
    expect(current.sharedState?.smell).toEqual({});
    expect(current.sharedState?.rot).toEqual({});
    expect(current.sharedState?.regression).toEqual({});
  });
});
