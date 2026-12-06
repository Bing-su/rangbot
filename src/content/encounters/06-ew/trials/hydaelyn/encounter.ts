import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

type Crystal = "spread" | "partyStack";
type State = { crystal: Crystal | null };

const source = "Hydaelyn";
const echo = "Echo of Hydaelyn";

function resolveMantle(state: Readonly<State>, position: "getIn" | "getOut" | "check") {
  const { crystal } = state;
  const move = position === "check" ? "checkMantle" : `global.${position}`;
  return {
    state: { crystal: null },
    alerts: [
      crystal === null
        ? callout(move, { durationMs: 3500 })
        : callout("mantle", {
            durationMs: 6500,
            speechKey: "mantleSpeech",
            values: { position, crystal },
          }),
    ],
  };
}

export const encounter = defineEncounter({
  id: "ew-trial-hydaelyn",
  zoneId: "3E3",
  initialState: (): State => ({ crystal: null }),
  triggers: [
    onCast("radiance", { abilityId: ["65D7", "65D8", "65D0"], source }, responses.aoe()),
    {
      id: "crystallize",
      eventKind: "ActionEffect",
      match: { abilityId: ["659C", "659E"], source },
      suppressMs: 1000,
      postRun: ({ event }) => {
        const crystal = event.abilityId === "659C" ? "spread" : "partyStack";
        return {
          state: { crystal },
          alerts: [callout("crystallize", { severity: "info", values: { crystal } })],
        };
      },
    },
    {
      id: "dawn-mantle",
      eventKind: "StartsUsing",
      match: { abilityId: "6C0C", source },
      delayMs: 7400,
      task: { policy: "replacePending", cancelOn: { triggerId: "holy-marker" } },
      // An absent 8E1 marker is also consistent with a missed Anthelion or Highest Holy log.
      postRun: ({ state }) => resolveMantle(state, "check"),
    },
    {
      id: "holy-marker",
      eventKind: "GainsEffect",
      match: { effectId: "8E1", source, count: ["1B4", "1B5"] },
      delayMs: 2500,
      task: { policy: "replacePending" },
      postRun: ({ state, event }) =>
        resolveMantle(state, event.count === "1B5" ? "getIn" : "getOut"),
    },
    onCast("mousas-scorn", { abilityId: "65D6", source }, responses.sharedTankBuster()),
    {
      id: "exodus",
      eventKind: "ActionEffect",
      match: { abilityId: "65BB", source },
      delayMs: 5000,
      task: { policy: "keepPending" },
      response: responses.aoe(),
    },
    onCast(
      "heros-sundering",
      { abilityId: "65D5", source },
      responses.tankCleave({ severity: "alert" }),
    ),
    onCast(
      "echo-crystalline-stone",
      { abilityId: "6C59", source: echo },
      callout("crystal.partyStack"),
    ),
    {
      id: "echo-crystalline-blizzard",
      eventKind: "StartsUsing",
      match: { abilityId: "6C5A", source: echo },
      condition: isYou,
      response: responses.spread({ severity: "alert" }),
    },
    {
      id: "parhelic-circle",
      eventKind: "StartsUsing",
      match: { abilityId: "65AC", source },
      updateState: () => ({ crystal: null }),
      alert: callout("avoidLineEnds", { durationMs: 9000 }),
    },
    onCast(
      "echoes",
      { abilityId: ["65B5", "65B6", "65B7"], source },
      callout("echoes", { severity: "info" }),
    ),
  ],
} satisfies EncounterDefinition<State>);
