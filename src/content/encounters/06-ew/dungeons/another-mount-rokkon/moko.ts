import { type EncounterTriggers, callout } from "$src/content/api";
import { criterionActionTable } from "$src/content/criterion-action-table";

import { actionFor } from "./actions";
import type { Settings } from "./settings";
import { collectStatus, groupWarning, stackSequence } from "./stacks";
import type { Rotation, State } from "./state";

const boss = "Moko the Restless";
const invocationEffects = { effectId: ["E1A", "E1B"] } as const;
type KasumiHit = { kind: "opening" | "followup"; rotation: Rotation };
const kasumiRotations = [
  {
    count: "24C",
    rotation: { direction: "back", color: "red" },
    opening: ["85B0", "85E4"],
    followup: ["85B4", "85E8"],
  },
  {
    count: "24D",
    rotation: { direction: "left", color: "red" },
    opening: ["85B1", "85E5"],
    followup: ["85B5", "85E9"],
  },
  {
    count: "24E",
    rotation: { direction: "front", color: "red" },
    opening: ["85B2", "85E6"],
    followup: ["85B6", "85EA"],
  },
  {
    count: "24F",
    rotation: { direction: "right", color: "red" },
    opening: ["85B3", "85E7"],
    followup: ["85B7", "85EB"],
  },
  {
    count: "250",
    rotation: { direction: "back", color: "blue" },
    opening: ["85BA", "85EE"],
    followup: ["85BE", "85F2"],
  },
  {
    count: "251",
    rotation: { direction: "left", color: "blue" },
    opening: ["85BB", "85EF"],
    followup: ["85BF", "85F3"],
  },
  {
    count: "252",
    rotation: { direction: "front", color: "blue" },
    opening: ["85BC", "85F0"],
    followup: ["85C0", "85F4"],
  },
  {
    count: "253",
    rotation: { direction: "right", color: "blue" },
    opening: ["85BD", "85F1"],
    followup: ["85C1", "85F5"],
  },
] as const;

function kasumiHits({ opening, followup, rotation }: (typeof kasumiRotations)[number]) {
  return [
    [opening, { kind: "opening", rotation }],
    [followup, { kind: "followup", rotation }],
  ] as const;
}

function matchesRotation(expected: Rotation | undefined, actual: Rotation) {
  return expected?.direction === actual.direction && expected.color === actual.color;
}

function kasumiAfterOpening(
  [first, second, third]: readonly Rotation[],
  opening: Rotation,
): State["kasumiFollowups"] {
  if (first === undefined || second === undefined) {
    return null;
  }
  // With two statuses, a different opening proves both came from later slashes.
  if (!matchesRotation(first, opening)) {
    return third === undefined ? [first, second] : null;
  }
  return third === undefined ? null : [second, third];
}

function kasumiWarning(round: readonly Rotation[]) {
  const [first, second, third] = round;
  if (first === undefined) {
    return [];
  }
  if (second === undefined) {
    return [callout("kasumiOpening", { durationMs: 10000, values: first })];
  }
  if (third === undefined) {
    return [callout("kasumiPreview", { severity: "info", values: second })];
  }
  return [
    callout("kasumiSequence", {
      severity: "info",
      durationMs: 10000,
      values: {
        direction: first.direction,
        color: first.color,
        secondDirection: second.direction,
        secondColor: second.color,
        thirdDirection: third.direction,
        thirdColor: third.color,
      },
    }),
  ];
}

export function mokoRules(savage: boolean): EncounterTriggers<State, never, Settings> {
  const idFor = actionFor(savage);
  const [firstRotation, ...otherRotations] = kasumiRotations;
  const counts = [firstRotation.count, ...otherRotations.map(({ count }) => count)] as const;
  const hits = criterionActionTable<KasumiHit>(savage, [
    ...kasumiHits(firstRotation),
    ...otherRotations.flatMap(kasumiHits),
  ]);
  return [
    {
      id: "triple-kasumi",
      eventKind: "GainsEffect",
      match: { effectId: "B9A", count: counts },
      postRun: ({ state, event }) => {
        const rotation = kasumiRotations.find(({ count }) => count === event.count)?.rotation;
        if (rotation === undefined || state.kasumi.length >= 3) {
          return {};
        }
        const kasumi = [...state.kasumi, rotation];
        return {
          state: { ...state, kasumi, kasumiFollowups: null },
          alerts: kasumiWarning(kasumi),
        };
      },
    },
    {
      id: "triple-kasumi-followup",
      eventKind: "ActionEffect",
      match: { abilityId: hits.keys, source: boss },
      suppressMs: 1000,
      postRun: ({ state, event }) => {
        const { kasumi, kasumiFollowups } = state;
        const hit = hits.get(event.abilityId);
        if (hit === undefined) {
          return {};
        }
        const nextFollowups =
          hit.kind === "opening" ? kasumiAfterOpening(kasumi, hit.rotation) : null;
        const [, second, third] = kasumi;
        const [expected, last] = kasumiFollowups ?? [second, third];
        // Without the opening impact, the short slash must distinguish the second from the third.
        const secondLanded =
          hit.kind === "followup" &&
          matchesRotation(expected, hit.rotation) &&
          (kasumiFollowups !== null || !matchesRotation(last, hit.rotation));
        const warning = secondLanded ? last : nextFollowups?.[0];
        return {
          state: { ...state, kasumi: [], kasumiFollowups: nextFollowups },
          alerts: warning === undefined ? [] : [callout("kasumiFollowup", { values: warning })],
        };
      },
    },
    {
      id: "moko-fire-lines",
      eventKind: "MapEffect",
      match: { flags: "00100020", location: ["2C", "2D", "2E", "2F"] },
      postRun: ({ state, event }) => {
        if (state.fireLines.includes(event.location) || state.fireLines.length >= 2) {
          return {};
        }
        const fireLines = [...state.fireLines, event.location];
        if (fireLines.length !== 2) {
          return { state: { ...state, fireLines } };
        }
        const north = fireLines.includes("2F");
        const east = fireLines.includes("2D") === north;
        const direction = north ? "N" : "S";
        return {
          state: { ...state, fireLines },
          alerts: [callout(`global.dir${direction}${east ? "E" : "W"}`, { durationMs: 5000 })],
        };
      },
    },
    {
      id: "moko-invocation-status",
      eventKind: "GainsEffect",
      match: invocationEffects,
      updateState: ({ state, event }) => ({
        ...state,
        invocation: collectStatus(state.invocation, event),
      }),
    },
    {
      id: "moko-invocation",
      eventKind: "GainsEffect",
      match: invocationEffects,
      condition: ({ state }) => !state.invocationAnnounced,
      delayMs: 500,
      suppressMs: 1000,
      postRun: ({ state, world, context }) => {
        const groups = stackSequence(
          state.invocation,
          "E1B",
          "E1A",
          world,
          context.options.stackOrder,
        );
        return groups === undefined
          ? {}
          : {
              state: { ...state, invocationAnnounced: true, invocationFollowup: groups.second },
              alerts: [
                callout("groupSequence", {
                  durationMs: 5000,
                  values: { first: groups.first, second: groups.second },
                }),
              ],
            };
      },
    },
    {
      id: "moko-invocation-followup",
      eventKind: "ActionEffect",
      match: { abilityId: [idFor("85DC"), idFor("85DD")] },
      suppressMs: 1000,
      postRun: ({ state }) => {
        const group = state.invocationFollowup;
        return group === null
          ? {}
          : {
              state: { ...state, invocationFollowup: null },
              alerts: [groupWarning(group, "info")],
            };
      },
    },
  ];
}
