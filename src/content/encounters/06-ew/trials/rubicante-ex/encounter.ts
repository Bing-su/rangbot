import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

import { type State, boss, ordealTriggers } from "./ordeal";

const markerAnchor = 0x156;
const dualfireMarker = 0xe6;
const firstClaw = 0x4f;
const intercardinalFlags = new Set(["02000200", "00200020", "00020002", "00800080"]);
const flareBySafeSide = { cardinal: "outIntercard", intercardinal: "outCardinal" } as const;

function stackRole(state: Readonly<State>) {
  const marks = Object.values(state.brandMarks);
  const flares = new Set(marks.filter(({ effect }) => effect === "flare").map(({ role }) => role));
  const stacks = marks.filter(({ effect }) => effect === "stack");
  if (flares.size !== 1 || flares.has(null)) {
    return undefined;
  }
  if (flares.has("dps") && stacks.some(({ role }) => role === "support")) {
    return "supportsStack";
  }
  if (flares.has("support") && stacks.some(({ role }) => role === "dps")) {
    return "dpsStack";
  }
  return undefined;
}

export const encounter = defineEncounter({
  id: "ew-trial-rubicante-ex",
  zoneId: "448",
  initialState: (): State => ({
    markerOffset: null,
    ordeal: 0,
    ordealImpactDeadlineMs: null,
    innerRing: null,
    middleRing: null,
    rotations: {},
    stackTarget: null,
    hasFlare: false,
    brandMarks: {},
    firstSafe: null,
    dualfireOnYou: false,
    clawNumber: null,
    clawCount: 0,
  }),
  triggers: [
    ...ordealTriggers,
    onCast("inferno-raidwide", { abilityId: "7D2C", source: boss }, responses.aoe()),
    onCast("inferno-spread", { abilityId: "7D0F", source: boss }, responses.spread()),
    onCast("shattering-heat", { abilityId: "7D2D", source: boss }, responses.tankBuster()),
    {
      id: "spike-of-flame",
      eventKind: "StartsUsing",
      match: { abilityId: "7D02", source: boss },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "fourfold-flame",
      eventKind: "StartsUsing",
      match: { abilityId: "7D03", source: boss },
      suppressMs: 5000,
      alert: callout("global.healerGroups", { severity: "info" }),
    },
    {
      id: "twinfold-flame",
      eventKind: "StartsUsing",
      match: { abilityId: "7D04", source: boss },
      suppressMs: 5000,
      alert: callout("partnerStacks", { severity: "info" }),
    },
    onCast("radial-flagration", { abilityId: "7CFE", source: boss }, callout("protean")),
    {
      id: "ghastly-wind",
      eventKind: "Tether",
      match: { id: "00C0" },
      condition: isYou,
      alert: callout("faceOut"),
    },
    {
      id: "shattering-heat-tether",
      eventKind: "Tether",
      match: { id: "0054" },
      suppressMs: 15000,
      alert: callout("tankTethers", { severity: "info" }),
    },
    {
      id: "blazing-rapture",
      eventKind: "StartsUsing",
      match: { abilityId: "7D07", source: boss },
      delayMs: 4000,
      response: responses.bigAoe(),
    },
    {
      id: "flamespire-brand-debuff",
      eventKind: "GainsEffect",
      match: { effectId: ["D9B", "D9C"] },
      updateState: ({ state, event, world }) => {
        const id = world.actor(event.targetId).id;
        if (id === undefined) {
          return state;
        }
        const onYou = world.player.matches(id);
        const jobRole = onYou ? world.player.role() : world.actor(id).role();
        const role = jobRole === "tank" || jobRole === "healer" ? "support" : (jobRole ?? null);
        const isStack = event.effectId === "D9C";
        return {
          ...state,
          stackTarget: isStack ? { name: event.target, onYou } : state.stackTarget,
          hasFlare: state.hasFlare || (!isStack && onYou),
          brandMarks: { ...state.brandMarks, [id]: { effect: isStack ? "stack" : "flare", role } },
        };
      },
    },
    {
      id: "flamespire-brand-preparation",
      eventKind: "MapEffect",
      match: { location: "04" },
      suppressMs: 15000,
      postRun: ({ state, event }) => {
        const position = intercardinalFlags.has(event.flags) ? "intercardinal" : "cardinal";
        const assignment = state.hasFlare ? "flare" : "stack";
        const alerts = [callout("brandCall", { values: { position, assignment } })];
        const roles = stackRole(state);
        if (roles !== undefined) {
          alerts.push(callout(roles, { severity: "info", speechKey: undefined }));
        }
        return { state: { ...state, firstSafe: position }, alerts };
      },
    },
    {
      id: "flamespire-brand-first-impact",
      eventKind: "ActionEffect",
      match: { abilityId: "7D18", source: boss },
      suppressMs: 5000,
      postRun: ({ state }) => {
        let warning = callout("global.stackMarker");
        if (state.hasFlare) {
          const message =
            state.firstSafe === null ? "global.getOut" : flareBySafeSide[state.firstSafe];
          warning = callout(message);
        } else if (state.stackTarget?.onYou === true) {
          warning = callout("global.stackOnYou");
        } else if (state.stackTarget !== null && state.stackTarget.name !== "") {
          warning = callout("global.stackOnPlayer", { values: { player: state.stackTarget.name } });
        }
        return { alerts: [warning] };
      },
    },
    {
      id: "flamespire-brand-second-impact",
      eventKind: "ActionEffect",
      match: { abilityId: "7D1C", source: boss },
      suppressMs: 5000,
      updateState: ({ state }) => ({
        ...state,
        stackTarget: null,
        hasFlare: false,
        brandMarks: {},
        firstSafe: null,
      }),
      response: responses.spread(),
    },
    onCast("scalding-signal", { abilityId: "7D24", source: boss }, callout("outAndProtean")),
    onCast("scalding-ring", { abilityId: "7D25", source: boss }, callout("inAndProtean")),
    onCast("sweeping-spread", { abilityId: "7D20", source: boss }, callout("spreadBehind")),
    onCast(
      "sweeping-stack",
      { abilityId: "7D21", source: boss },
      callout("stackBehind", { severity: "info" }),
    ),
    {
      id: "headmarker",
      eventKind: "headMarker",
      postRun: ({ state, event, world }) => {
        const raw = Number.parseInt(event.markerId, 16);
        if (state.markerOffset === null) {
          return { state: { ...state, markerOffset: raw - markerAnchor } };
        }
        if (!world.player.matches(event.targetId)) {
          return {};
        }
        const marker = raw - state.markerOffset;
        if (marker === dualfireMarker) {
          return {
            state: { ...state, dualfireOnYou: true },
            alerts: [callout("global.tankCleaveOnYou")],
          };
        }
        const number = marker - firstClaw + 1;
        if (number < 1 || number > 8) {
          return {};
        }
        return {
          state: { ...state, clawNumber: number, clawCount: 0 },
          alerts: [
            callout(number <= 6 ? "clawOrder" : "clawOrderTether", {
              durationMs: 8300 + (number - 1) * 2000,
              values: { number },
            }),
          ],
        };
      },
    },
    {
      id: "dualfire",
      eventKind: "StartsUsing",
      match: { abilityId: "7D2E", source: boss },
      postRun: ({ state, world }) => ({
        state: { ...state, dualfireOnYou: false },
        alerts: state.dualfireOnYou
          ? []
          : [
              callout(
                world.player.isRole("healer") ? "tankBusterCleaves" : "global.avoidTankCleaves",
                { severity: "info" },
              ),
            ],
      }),
    },
    {
      id: "flamespire-claw-progress",
      eventKind: "ActionExecution",
      match: { abilityId: "7D29", source: boss },
      postRun: ({ state }) => {
        const number = state.clawCount + 1;
        return {
          state: { ...state, clawCount: number },
          alerts: [
            callout("clawCounter", {
              severity: "info",
              durationMs: 1000,
              speechKey: undefined,
              values: { number },
            }),
          ],
        };
      },
    },
    {
      id: "flamespire-claw-move",
      eventKind: "ActionEffect",
      match: { abilityId: "7E73", source: boss },
      condition: ({ state, event, world }) =>
        state.clawCount < 7 &&
        state.clawCount === state.clawNumber &&
        world.player.matches(event.targetId),
      alert: callout("getTether", { severity: "info" }),
    },
  ],
} satisfies EncounterDefinition<State>);
