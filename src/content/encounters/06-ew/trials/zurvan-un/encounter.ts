import {
  type EncounterDefinition,
  callout,
  classifyTarget,
  defineEncounter,
  isYou,
  onCast,
  responses,
  tankCleaveCue,
} from "$src/content/api";

const boss = "Zurvan";
const diveStack = responses.stack();
const emptySealAssignment = { buddy: null, element: null } as const;
const openingCutters = [64, 105, 219, 280] as const;
const laterCutters = [
  617, 668, 800, 851, 902, 953, 1085, 1136, 1187, 1238, 1370, 1421, 2061, 2112, 2416, 2467, 2680,
  2731, 3034, 3247, 3298, 4072, 4112, 4152, 4346, 4488, 4529, 4570, 4765, 4949, 10562, 10863, 11241,
  11540, 12343, 12645, 13043, 13348, 14171, 14474, 14872, 15177,
] as const;

function metalCutterEvents([first, ...rest]: readonly [number, ...number[]]): [
  string,
  ...string[],
] {
  return [
    `fight/main/metal-cutter-${first}`,
    ...rest.map((time) => `fight/main/metal-cutter-${time}`),
  ];
}

type State = {
  waveTarget: { id: string; name: string } | null;
  coolFlameOnYou: boolean;
  sealAssignment: { buddy: string | null; element: "fire" | "ice" | null };
};

export const encounter = defineEncounter({
  id: "ew-trial-zurvan-un",
  zoneId: "485",
  initialState: (): State => ({
    waveTarget: null,
    coolFlameOnYou: false,
    sealAssignment: emptySealAssignment,
  }),
  triggers: [
    {
      id: "opening-metal-cutter",
      on: {
        kind: "timelineCue",
        eventId: metalCutterEvents(openingCutters),
        beforeMs: 4000,
        suppressMs: 10000,
      },
      alert: tankCleaveCue(),
    },
    {
      id: "later-metal-cutter",
      on: {
        kind: "timelineCue",
        eventId: metalCutterEvents(laterCutters),
        beforeMs: 4000,
        suppressMs: 16000,
      },
      alert: tankCleaveCue(),
    },
    {
      id: "wave-cannon-avoid",
      eventKind: "headMarker",
      match: { markerId: "000E" },
      postRun: (context) => {
        const { relation, name } = classifyTarget(context);
        if (relation === "self") {
          return { alerts: [callout("waveCannonTarget", { severity: "alarm" })] };
        }
        if (relation === "other" && name !== undefined) {
          return { alerts: [callout("avoidWaveCannon", { values: { target: name } })] };
        }
        return { alerts: [callout("waveCannon")] };
      },
    },
    {
      id: "demon-claw",
      eventKind: "StartsUsing",
      match: { abilityId: "857A", source: boss },
      postRun: ({ event, state, world }) => {
        const id = world.actor(event.targetId).id;
        const { name } = classifyTarget({ event, world });
        return {
          state: { ...state, waveTarget: id === undefined ? null : { id, name: name ?? "" } },
          alerts: isYou({ event, world }) ? [callout("demonClawYou")] : [],
        };
      },
    },
    {
      id: "wave-cannon-stack",
      eventKind: "StartsUsing",
      match: { abilityId: "857B", source: boss },
      postRun: ({ state, world }) => {
        const { waveTarget } = state;
        const nextState = { ...state, waveTarget: null };
        if (waveTarget !== null && world.player.matches(waveTarget.id)) {
          return { state: nextState };
        }
        if (waveTarget === null || waveTarget.name === "") {
          return { state: nextState, alerts: [callout("global.stackMarker")] };
        }
        return {
          state: nextState,
          alerts: [callout("global.stackOnPlayer", { values: { player: waveTarget.name } })],
        };
      },
    },
    {
      id: "wave-cannon-resolved",
      eventKind: "ActionEffect",
      match: { abilityId: "857B", source: boss },
      updateState: ({ state }) => ({ ...state, waveTarget: null }),
    },
    {
      id: "flaming-halberd",
      eventKind: "headMarker",
      match: { markerId: "002C" },
      condition: isYou,
      suppressMs: 1000,
      response: responses.spread(),
    },
    {
      id: "demonic-dive",
      eventKind: "headMarker",
      match: { markerId: "003E" },
      delayMs: 1000,
      task: { policy: "keepPending", cancelOn: { triggerId: "cool-flame-boundary" } },
      postRun: (context) => {
        const { state } = context;
        if (state.coolFlameOnYou) {
          return { state: { ...state, coolFlameOnYou: false } };
        }
        return diveStack.evaluate(context);
      },
    },
    {
      id: "cool-flame",
      eventKind: "headMarker",
      match: { markerId: "0017" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, coolFlameOnYou: true }),
      alert: callout("demonicSpread"),
    },
    {
      id: "cool-flame-boundary",
      eventKind: "ActionEffect",
      match: { abilityId: ["855F", "857E"], source: boss },
      updateState: ({ state }) => ({ ...state, coolFlameOnYou: false }),
    },
    onCast("biting-halberd", { abilityId: "8562", source: boss }, responses.getBehind()),
    onCast("tail-end", { abilityId: "8563", source: boss }, callout("global.getOut")),
    onCast("ciclicle", { abilityId: "8564", source: boss }, callout("global.getIn")),
    {
      id: "ice-and-fire",
      eventKind: "ActionExecution",
      match: { abilityId: "8561", source: boss },
      alert: callout("outsideHitbox"),
    },
    onCast(
      "meracydian-fear",
      { abilityId: "856F", source: "Execrated Wile" },
      responses.lookAwayFromSource(),
    ),
    onCast("tyrfing", { abilityId: "8576", source: boss }, responses.tankCleave()),
    {
      id: "southern-cross-bait",
      eventKind: "StartsUsing",
      match: { abilityId: "8565", source: boss },
      suppressMs: 1000,
      alert: callout("baitSouthernCross", { severity: "alarm" }),
    },
    {
      id: "southern-cross-move",
      eventKind: "StartsUsing",
      match: { abilityId: "8566", source: boss },
      suppressMs: 5000,
      response: responses.moveAway(),
    },
    {
      id: "infinite-tether",
      eventKind: "Tether",
      match: { id: ["0005", "0008"] },
      condition: ({ event, world }) =>
        world.player.matches(event.sourceId) || world.player.matches(event.targetId),
      postRun: ({ event, state, world }) => {
        const name = world.player.matches(event.sourceId) ? event.target : event.source;
        const buddy = name || null;
        return {
          state: { ...state, sealAssignment: { ...state.sealAssignment, buddy } },
          alerts:
            buddy === null
              ? [callout("tethered")]
              : [callout("tetherBuddy", { values: { buddy } })],
        };
      },
    },
    {
      id: "infinite-debuff",
      eventKind: "GainsEffect",
      match: { effectId: ["477", "478"] },
      condition: isYou,
      delayMs: 2000,
      updateState: ({ event, state }) => ({
        ...state,
        sealAssignment: {
          ...state.sealAssignment,
          element: event.effectId === "477" ? "fire" : "ice",
        },
      }),
      postRun: ({ state }) => {
        const { element } = state.sealAssignment;
        if (element === null) {
          return {};
        }
        return {
          alerts: [
            callout(element === "fire" ? "fireOnYou" : "iceOnYou", {
              severity: "info",
            }),
          ],
        };
      },
    },
    {
      id: "broken-seal",
      eventKind: "StartsUsing",
      match: { abilityId: "857D", source: boss },
      postRun: ({ state }) => {
        const { buddy, element } = state.sealAssignment;
        const nextState = { ...state, sealAssignment: emptySealAssignment };
        if (element === null || buddy === null) {
          return { state: nextState, alerts: [callout("checkSeal")] };
        }
        return {
          state: nextState,
          alerts: [
            callout(element === "fire" ? "sealFire" : "sealIce", {
              values: { buddy },
            }),
          ],
        };
      },
    },
    {
      id: "broken-seal-resolved",
      eventKind: "ActionEffect",
      match: { abilityId: "857D", source: boss },
      updateState: ({ state }) => ({ ...state, sealAssignment: emptySealAssignment }),
    },
  ],
} satisfies EncounterDefinition<State>);
