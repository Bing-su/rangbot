/* oxlint-disable max-statements, id-length -- Fixture x/y fields mirror packets; explicit times are synthetic replay evidence. */
import type { Event } from "../../../engine/mechanic-pilot";

type Observation = Readonly<{ atMs: number; event: Event }>;
const party = [
    { id: "D1", role: "dps" },
    { id: "S1", role: "support" },
    { id: "A1", role: "support" },
    { id: "D2", role: "dps" },
    { id: "S2", role: "support" },
    { id: "A2", role: "dps" },
    { id: "D3", role: "dps" },
    { id: "S3", role: "support" },
  ] as const,
  blackHole: readonly Observation[] = [
    { atMs: 0, event: { durationMs: 5000, id: "BAE5", kind: "StartsUsing", sourceId: "Kefka" } },
    ...party.map((member): Observation => ({
      atMs: 0,
      event: {
        durationMs: 120_000,
        id: ["BBC", "BBD", "BBE"][Number(member.id[1]) - 1] ?? "BBC",
        kind: "GainsEffect",
        targetId: member.id,
      },
    })),
    ...["A1", "A2"].map((targetId): Observation => ({
      atMs: 0,
      event: { durationMs: 40_000, id: "644", kind: "GainsEffect", targetId },
    })),
    { atMs: 0, event: { actorId: "Kefka", heading: 0, kind: "ActorSetPos" } },
    { atMs: 0, event: { actorId: "Kefka", id: "0197", kind: "ActorControlExtra", param1: "1E44" } },
    ...[
      [100, 80],
      [120, 100],
      [100, 120],
    ].map(([x, y], index): Observation => ({
      atMs: 0,
      event: {
        actorId: `hole${index}`,
        kind: "AddedCombatant",
        name: "Black Hole",
        x: x ?? 0,
        y: y ?? 0,
      },
    })),
    { atMs: 100, event: { kind: "tick" } },
    { atMs: 200, event: { actorId: "hole0", id: "0054", kind: "SpawnNpcExtra" } },
    { atMs: 300, event: { kind: "tick" } },
    ...Array.from({ length: 9 }, (_, index): readonly Observation[] => {
      const round = index + 2,
        atMs = round * 2000,
        observations: Observation[] = [
          { atMs, event: { id: "BAFC", kind: "Ability", sourceId: "Black Hole" } },
        ];
      if ([2, 3, 6, 9, 10].includes(round)) {
        let count = 3;
        if ([2, 9].includes(round)) {
          count = 2;
        }
        if (round === 10) {
          count = 1;
        }
        for (let actor = 0; actor < count; actor += 1) {
          observations.push({
            atMs,
            event: { actorId: `hole${actor}`, id: "0054", kind: "SpawnNpcExtra" },
          });
        }
      }
      observations.push({ atMs: atMs + 100, event: { kind: "tick" } });
      return observations;
    }).flat(),
  ],
  grandCross: readonly Observation[] = [
    ...["462", "45F", "461", "460"].map((count, index): Observation => ({
      atMs: index * 1000,
      event: {
        count,
        durationMs: 120_000,
        id: "808",
        kind: "GainsEffect",
        targetId: `boss${index}`,
      },
    })),
    {
      atMs: 3100,
      event: { durationMs: 8700, id: "BB14", kind: "StartsUsing", sourceId: "Neo Exdeath" },
    },
    { atMs: 3200, event: { durationMs: 51_000, id: "15A8", kind: "GainsEffect", targetId: "P1" } },
    { atMs: 3200, event: { durationMs: 76_000, id: "15A9", kind: "GainsEffect", targetId: "P1" } },
    { atMs: 3200, event: { durationMs: 51_000, id: "15AA", kind: "GainsEffect", targetId: "P1" } },
    {
      atMs: 3200,
      event: { durationMs: 60_000, id: "15A7", kind: "GainsEffect", targetId: "Gaze1" },
    },
    {
      atMs: 3200,
      event: { durationMs: 69_000, id: "15A7", kind: "GainsEffect", targetId: "Gaze2" },
    },
    {
      atMs: 3200,
      event: { durationMs: 50_000, id: "15AB", kind: "GainsEffect", targetId: "Chaos" },
    },
    {
      atMs: 3200,
      event: { durationMs: 86_000, id: "15AC", kind: "GainsEffect", targetId: "Chaos" },
    },
    { atMs: 3300, event: { kind: "tick" } },
    { atMs: 4000, event: { durationMs: 80_000, id: "15A5", kind: "GainsEffect", targetId: "P1" } },
    { atMs: 4000, event: { durationMs: 80_000, id: "566", kind: "GainsEffect", targetId: "P1" } },
    {
      atMs: 5000,
      event: { durationMs: 8000, id: "C393", kind: "StartsUsing", sourceId: "Neo Exdeath" },
    },
    { atMs: 13_000, event: { id: "C394", kind: "Ability", sourceId: "Neo Exdeath" } },
    { atMs: 100_000, event: { kind: "tick" } },
  ],
  helloWorld: readonly Observation[] = [
    ...["P1", "P2"].flatMap((targetId): readonly Observation[] => [
      { atMs: 0, event: { durationMs: 20_000, id: "D6D", kind: "GainsEffect", targetId } },
      { atMs: 0, event: { durationMs: 20_000, id: "D6E", kind: "GainsEffect", targetId } },
    ]),
    { atMs: 500, event: { kind: "tick" } },
    { atMs: 1000, event: { durationMs: 86_000, id: "DAF", kind: "GainsEffect", targetId: "P1" } },
    ...Array.from({ length: 4 }, (_, cycle): readonly Observation[] => {
      const atMs = 2000 + cycle * 21_000;
      return [
        { atMs, event: { durationMs: 27_000, id: "DC6", kind: "GainsEffect", targetId: "P1" } },
        {
          atMs: atMs + 1000,
          event: { durationMs: 5000, id: "7B6F", kind: "StartsUsing", sourceId: "Omega" },
        },
        { atMs: atMs + 7000, event: { id: "7B5F", kind: "Ability", sourceId: "Omega" } },
      ];
    }).flat(),
    { atMs: 80_000, event: { kind: "tick" } },
    { atMs: 90_000, event: { kind: "tick" } },
  ],
  fixtures = { blackHole, grandCross, helloWorld, party };
// oxlint-disable-next-line import/no-named-export -- Replay consumers share the fixture observation contract.
export type { Observation };
export default fixtures;
