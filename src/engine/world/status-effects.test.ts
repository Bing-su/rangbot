import { session } from "$src/engine/session/session";
import { expect, it, vi } from "vite-plus/test";

import { world } from "./world";

vi.setConfig({ testTimeout: 5000 });

const stepLog = (previous: ReturnType<typeof session.create>, line: string, sequence: number) =>
  session.step(previous, { elapsedMs: sequence, kind: "log", line, sequence });

it("tracks effect applications independently by target, effect and source", () => {
  const initial = session.create({ entries: [], zoneId: "123" }),
    entered = stepLog(initial, "[12:00:00.000] Territory 01:123:Example", 1),
    first = stepLog(
      entered,
      "[12:00:00.000] StatusAdd 1A:D71:Effect:1.00:40000001:Boss:10000001:Player:0A:50000:60000",
      2,
    ),
    second = stepLog(
      first,
      "[12:00:00.000] StatusAdd 1A:D71:Effect:1.00:40000002:Boss:10000001:Player:0A:50000:60000",
      3,
    ),
    removed = stepLog(
      second,
      "[12:00:00.000] StatusRemove 1E:D71:Effect:0.00:40000001:Boss:10000001:Player:0A:50000:60000",
      4,
    ),
    refreshed = stepLog(
      removed,
      "[12:00:00.000] StatusAdd 1A:D71:Effect:1.00:40000001:Boss:10000001:Player:0A:50000:60000",
      5,
    ),
    departed = stepLog(refreshed, "[12:00:00.000] 261 105:Remove:10000001", 6),
    identity = { effectId: "0d71", sourceId: "40000001", targetId: "10000001" },
    query = world.queries(removed.world, removed.elapsedMs);
  expect(query.statusEffect(identity, 2)).toMatchObject({
    kind: "removed",
    observation: { applicationSequence: 2, sequence: 4 },
  });
  expect(query.statusEffect({ ...identity, sourceId: "40000002" })).toMatchObject({
    kind: "active",
  });
  expect(world.queries(first.world, 1002).statusEffect(identity)).toMatchObject({
    kind: "estimatedExpired",
  });
  expect(world.queries(refreshed.world, 5).statusEffect(identity)).toMatchObject({
    kind: "active",
    observation: { sequence: 5 },
  });
  expect(world.queries(refreshed.world, 5).statusEffect(identity, 2)).toMatchObject({
    kind: "differentApplication",
    observation: { applicationSequence: 5 },
  });
  expect(world.queries(departed.world, 6).statusEffect(identity)).toEqual({ kind: "unobserved" });
});

it.each(["Add:10000001:Name:Replacement", "Remove:10000001"])(
  "keeps status snapshots separate and drops target evidence on %s",
  (boundary) => {
    const entered = stepLog(
        session.create({ entries: [], zoneId: "123" }),
        "[12:00:00.000] Territory 01:123:Example",
        1,
      ),
      gain = stepLog(
        entered,
        "[12:00:00.000] StatusAdd 1A:D71:Effect:1.00:40000001:Boss:10000001:Player:0A:50000:60000",
        2,
      ),
      snapshot = stepLog(
        gain,
        "[12:00:00.000] StatusList3 2A:10000001:Player:0A0168:41F00000:E0000000",
        3,
      ),
      query = world.queries(snapshot.world, 3),
      departed = stepLog(snapshot, `[12:00:00.000] 261 105:${boundary}`, 4);
    expect(query.statusSnapshot("10000001", "StatusList3")).toMatchObject({
      coverage: "unknown",
      elapsedMs: 3,
      event: { statusWords: ["0A0168", "41F00000", "E0000000"] },
      sequence: 3,
    });
    expect(query.statusSnapshot("10000001", "StatusEffect")).toBeUndefined();
    expect(
      query.statusEffect({ effectId: "D71", sourceId: "40000001", targetId: "10000001" }),
    ).toMatchObject({ kind: "active" });
    expect(
      world.queries(departed.world, 4).statusSnapshot("10000001", "StatusList3"),
    ).toBeUndefined();
    expect(
      world.queries(departed.world, 4).statusEffect({
        effectId: "D71",
        sourceId: "40000001",
        targetId: "10000001",
      }),
    ).toEqual({ kind: "unobserved" });
  },
);

it("retains an observed loss when the recording missed its application", () => {
  const initial = stepLog(
      session.create({ entries: [], zoneId: "123" }),
      "[12:00:00.000] Territory 01:123:Example",
      0,
    ),
    removed = stepLog(
      initial,
      "[12:00:00.000] StatusRemove 1E:D71:Effect:0.00:40000001:Boss:10000001:Player:0A:50000:60000",
      1,
    ),
    identity = { effectId: "D71", sourceId: "40000001", targetId: "10000001" },
    query = world.queries(removed.world, 1);
  expect(query.statusEffect(identity, 0)).toMatchObject({
    kind: "unpairedRemoval",
    observation: { applicationSequence: undefined, sequence: 1 },
  });
  expect(query.statusEffect(identity)).toEqual(query.statusEffect(identity, 0));
});
