import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  matchTable,
  onCast,
  responses,
} from "$src/content/api";

import {
  type State,
  boss,
  firstMarker,
  limitCutTriggers,
  markerNumber,
  newLimitCut,
} from "./limit-cut";

const partnersCasts = ["8154", "8184"] as const;
const combinationCasts = matchTable<{ facing: "front" | "rear"; message: string }>("abilityId", [
  ["8167", { facing: "front", message: "outThenBack" }],
  ["8168", { facing: "front", message: "inThenBack" }],
  ["8169", { facing: "rear", message: "outThenFront" }],
  ["816A", { facing: "rear", message: "inThenFront" }],
]);

export const encounter = defineEncounter({
  id: "ew-raid-p9s",
  zoneId: "47C",
  initialState: (): State => ({
    offset: null,
    busterOnYou: false,
    dualspell: null,
    combination: null,
    limitCut: newLimitCut(),
  }),
  triggers: [
    {
      id: "marker-offset",
      eventKind: "headMarker",
      condition: ({ state }) => state.offset === null,
      updateState: ({ state, event }) => ({
        ...state,
        offset: Number.parseInt(event.markerId, 16) - firstMarker,
      }),
    },
    {
      id: "duality-marker",
      eventKind: "headMarker",
      condition: (context) =>
        isYou(context) && markerNumber(context.state, context.event.markerId) === firstMarker,
      updateState: ({ state }) => ({ ...state, busterOnYou: true }),
    },
    {
      id: "duality-of-death",
      eventKind: "StartsUsing",
      match: { abilityId: "8151", source: boss },
      postRun: ({ state, world }) => {
        const player = world.player;
        const onTank = player.isRole("tank") || player.isJob("BLU");
        let warning = callout("tankBusters", { severity: "info" });
        if (state.busterOnYou) {
          warning = onTank
            ? callout("global.tankSwap")
            : callout("global.tankBusterOnYou", { severity: "alarm" });
        }
        return { state: { ...state, busterOnYou: false }, alerts: [warning] };
      },
    },
    onCast("raidwide", { abilityId: ["814C", "8186"], source: boss }, responses.aoe()),
    {
      id: "soul-surge",
      eventKind: "ActionEffect",
      match: { abilityId: ["8118", "8119", "817B", "811A"], source: boss },
      response: responses.aoe(),
    },
    {
      id: "dualspell",
      eventKind: "StartsUsing",
      match: { abilityId: [...partnersCasts, "8155", "8185"], source: boss },
      postRun: ({ state, event }) => {
        const partners = partnersCasts.some((id) => id === event.abilityId);
        return {
          state: { ...state, dualspell: partners ? "partners" : "protean" },
          alerts: [
            callout(partners ? "partnersDonut" : "proteanDonut", {
              severity: "info",
              durationMs: 5000,
            }),
          ],
        };
      },
    },
    {
      id: "dualspell-symbol",
      eventKind: "ActionExecution",
      match: { abilityId: ["8122", "8123", "815C"], source: boss },
      postRun: ({ state, event }) => {
        const ice = event.abilityId === "8123";
        let key = ice ? "global.getIn" : "global.getOut";
        if (state.dualspell === "partners" && event.abilityId !== "815C") {
          key = ice ? "inPartners" : "outPartners";
        } else if (state.dualspell === "protean" && event.abilityId !== "8122") {
          key = ice ? "inProtean" : "outProtean";
        }
        return {
          state: { ...state, dualspell: null },
          alerts: [callout(key)],
        };
      },
    },
    onCast(
      "ascendant-fist",
      { abilityId: "816F", source: boss },
      responses.tankBusterSwap({ swapWithoutTarget: true }),
    ),
    onCast(
      "rockbreaker",
      { abilityId: "815F", source: boss },
      callout("knockbackIntoWall", { severity: "info" }),
    ),
    onCast("demolish", { abilityId: "816D", source: boss }, callout("global.healerGroups")),
    onCast("charybdis", { abilityId: "8170", source: boss }, callout("getMiddle")),
    {
      id: "combination",
      eventKind: "StartsUsing",
      match: { abilityId: combinationCasts.keys, source: boss },
      postRun: ({ state, event }) => {
        const move = combinationCasts.get(event.abilityId);
        return move === undefined
          ? {}
          : { state: { ...state, combination: move.facing }, alerts: [callout(move.message)] };
      },
    },
    {
      id: "roundhouse",
      eventKind: "ActionEffect",
      match: { abilityId: ["8238", "8239"], source: boss },
      suppressMs: 15000,
      postRun: ({ state, event }) => {
        const out = event.abilityId === "8239";
        const facing = state.combination;
        let message = out ? "global.getOut" : "global.getIn";
        if (facing === "front") {
          message = out ? "outAndBack" : "inAndBack";
        } else if (facing === "rear") {
          message = out ? "outAndFront" : "inAndFront";
        }
        return { state: { ...state, combination: null }, alerts: [callout(message)] };
      },
    },
    onCast("front-firestrikes", { abilityId: "878E", source: boss }, callout("chargeStay")),
    onCast("rear-firestrikes", { abilityId: "878F", source: boss }, callout("chargeRunThrough")),
    ...limitCutTriggers,
  ],
} satisfies EncounterDefinition<State>);
