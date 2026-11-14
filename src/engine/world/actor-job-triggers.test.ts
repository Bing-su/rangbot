import type { ActorReference } from "$src/content/api";
import type { EncounterDefinition, EncounterTrigger, SharedState } from "$src/content/authoring";
import { compileEncounter } from "$src/content/compile-encounter";
import { inputAdapter } from "$src/engine/input/input-adapter";
import { replay } from "$src/engine/replay";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

// Exercise actor-aware authoring through compilation, ordered receipt and delayed execution.
const definition = {
    id: "actor-job-reminder",
    zoneId: "86",
    triggers: [
      {
        id: "healer-reminder",
        eventKind: "StartsUsing",
        match: { abilityId: "934A" },
        delayMs: 10,
        capture: ({ world, event }) => {
          const generation = world.actor(event.targetId).generation;
          return generation === undefined ? {} : { targetGeneration: generation };
        },
        guard: ({ world, event, capture }) => {
          const recipient = world.actor(event.targetId);
          return (
            typeof capture.targetGeneration === "number" &&
            recipient.generation === capture.targetGeneration &&
            recipient.isRole("tank") &&
            world.player.isRole("healer")
          );
        },
        alert: { messageKey: "heal" },
        resolve: ({ event }) => ({ player: event.target }),
      } satisfies EncounterTrigger,
    ],
  } satisfies EncounterDefinition,
  { encounter } = compileEncounter(definition, undefined, {
    en: '[messages]\nheal = "Prepare to heal {{player}}"',
    ko: '[messages]\nheal = "{{player, josa-을/를}} 회복할 준비"',
  }),
  sourceId = "actor-job-trigger",
  log = (line: string, sequence: number, elapsedMs: number) => ({
    sourceId,
    kind: "log",
    imported: false,
    sequence,
    elapsedMs,
    line: `[12:00:00.000] ${line}`,
  }),
  stats = (job: number) =>
    `PlayerStats 0C:${job}:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF`,
  beginning = [
    { sourceId, kind: "zoneSnapshot", zoneId: "86", elapsedMs: 0, sequence: 1 },
    log(stats(24), 2, 1),
    log("261 105:Add:10000002:Job:19", 3, 2),
    log("StartsCasting 14:40000001:Black Cat:934A:Biscuit Maker:10000002:Tank:5.0:0:0:0:0", 4, 3),
  ],
  tick = (sequence: number) => ({ sourceId, kind: "tick", elapsedMs: 13, sequence });

describe("actor-aware trigger authoring", () => {
  it.each([
    { lines: [], expected: true },
    { lines: ["261 105:Remove:10000002"], expected: false },
    { lines: ["261 105:Add:10000002", "261 105:Remove:10000002"], expected: false },
    { lines: ["261 105:Add:10000002", "261 105:Change:10000002:Job:invalid"], expected: false },
  ])(
    "does not revive delayed work with an initially unobserved target %#",
    ({ lines, expected }) => {
      const compiled = compileEncounter(
        {
          id: "actor-reference-reminder",
          zoneId: "86",
          triggers: [
            {
              id: "reminder",
              eventKind: "StartsUsing",
              match: { abilityId: "934A" },
              capture: ({ world, event }) => ({ actor: world.actor(event.targetId).reference }),
              guard: ({ world, event, capture }) =>
                world.actor(event.targetId).matchesReference(capture.actor),
              delayMs: 10,
              alert: { messageKey: "ready" },
            } satisfies EncounterTrigger<SharedState, { actor: ActorReference | null }>,
          ],
        },
        undefined,
        { en: '[messages]\nready = "Ready"', ko: '[messages]\nready = "준비"' },
      );
      const result = replay.runOrdered(compiled.encounter, sourceId, [
        { sourceId, kind: "zoneSnapshot", zoneId: "86", elapsedMs: 0, sequence: 1 },
        log(
          "StartsCasting 14:40000001:Black Cat:934A:Biscuit Maker:10000002:Tank:5.0:0:0:0:0",
          2,
          3,
        ),
        ...lines.map((line, index) => log(line, index + 3, 5)),
        tick(lines.length + 3),
      ]);
      expect(result.current.session.contentFailures).toEqual([]);
      expect(result.current.session.alerts.map(({ messageKey }) => messageKey)).toEqual(
        expected ? ["ready"] : [],
      );
    },
  );

  it.each([
    { lines: [], expected: true },
    { lines: ["261 105:Change:10000002:Job:21"], expected: true },
    { lines: ["261 105:Change:10000002:Job:24"], expected: false },
    { lines: ["261 105:Remove:10000002", "261 105:Add:10000002:Job:19"], expected: false },
    { lines: [stats(25)], expected: false },
  ])("rechecks current roles and target generation at the deadline %#", ({ lines, expected }) => {
    const result = replay.runOrdered(encounter, sourceId, [
      ...beginning,
      ...lines.map((line, index) => log(line, index + 5, 5)),
      tick(lines.length + 5),
    ]);
    expect(result.current.session.contentFailures).toEqual([]);
    expect(
      result.current.session.alerts.map(({ messageKey, values }) => ({ messageKey, values })),
    ).toEqual(expected ? [{ messageKey: "heal", values: { player: "Tank" } }] : []);
  });

  it("does not let a later observation travel back across a crossed deadline", () => {
    const result = replay.runOrdered(encounter, sourceId, [
      ...beginning,
      log("261 105:Remove:10000002", 5, 20),
    ]);
    expect(result.current.session.alerts).toMatchObject([{ messageKey: "heal", dueMs: 13 }]);
  });

  it("lets a removal at the deadline invalidate the target before the closing tick", () => {
    const result = replay.runOrdered(encounter, sourceId, [
      ...beginning,
      log("261 105:Remove:10000002", 5, 13),
      tick(6),
    ]);
    expect(result.current.session.alerts).toEqual([]);
  });

  it("uses the same actor observations through live adapter steps and replay", () => {
    const inputs = [...beginning, tick(5)],
      replayed = replay.runOrdered(encounter, sourceId, inputs);
    let live = inputAdapter.create(encounter, sourceId);
    for (const input of inputs) {
      live = inputAdapter.step(live, input).state;
    }
    expect(live.session.alerts).toEqual(replayed.current.session.alerts);
    expect(live.session.world).toEqual(replayed.current.session.world);
  });
});
