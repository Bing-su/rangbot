import {
  type EncounterDefinition,
  type Point2,
  type RuleContext,
  bearingRadians,
  callout,
  canCleanse,
  canInterrupt,
  cardinals,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

import { type RemainsState, remainsTriggers } from "./remains";

const chirurgeon = "Chirurgeon General";
const info = { severity: "info" } as const;

export type State = RemainsState & { spheres: Point2[]; executionerId: string | null };

const assignedExecutioner = ({
  event,
  state,
  world,
}: RuleContext<"StartsUsing" | "ActionEffect", State>) =>
  world.actor(event.sourceId).matches(state.executionerId ?? undefined);

export const encounter = defineEncounter({
  id: "dt-dungeon-meso-terminal",
  zoneId: "50C",
  initialState: (): State => ({
    spheres: [],
    executionerId: null,
    bombardment: "beforeStorm",
    bombardmentSide: null,
    diagonal: null,
    orthogonal: null,
  }),
  triggers: [
    {
      id: "medicine-field",
      eventKind: "StartsUsing",
      match: { abilityId: "AB16", source: chirurgeon },
      response: responses.aoe(),
    },
    {
      id: "biochemical-front",
      eventKind: "StartsUsing",
      match: { abilityId: "AB1A", source: chirurgeon },
      response: responses.getBehind(),
    },
    {
      id: "pungent-aerosol",
      eventKind: "StartsUsingExtra",
      match: { id: "AB1F" },
      postRun: ({ event }) => {
        const from = bearingRadians({ x: 270, y: 12 }, event);
        const direction =
          from === undefined ? undefined : cardinals[Math.round(from / (Math.PI / 2)) % 4];
        if (direction === undefined) {
          return { diagnostic: "insufficientEvidence" };
        }
        return { alerts: [callout("knockbackFrom", { ...info, values: { direction } })] };
      },
    },
    {
      id: "collect-sterile-spheres",
      eventKind: "StartsUsingExtra",
      match: { id: "AB1D" },
      updateState: ({ event, state }) => {
        const point = { x: Math.round(event.x), y: Math.round(event.y) };
        return state.spheres.some(({ x, y }) => x === point.x && y === point.y)
          ? state
          : { ...state, spheres: [...state.spheres, point] };
      },
    },
    {
      id: "sterile-spheres",
      eventKind: "StartsUsing",
      match: { abilityId: "AB1D", source: chirurgeon },
      delayMs: 1000,
      suppressMs: 1000,
      postRun: ({ state }) => {
        const next = { ...state, spheres: [] };
        const [first, second] = state.spheres;
        if (state.spheres.length !== 2 || first === undefined || second === undefined) {
          return { state: next, diagnostic: "insufficientEvidence" };
        }
        if (first.x === second.x && first.x !== 270) {
          return { state: next, alerts: [callout(first.x < 270 ? "direction.E" : "direction.W")] };
        }
        if (first.y === second.y && first.y !== 12) {
          return { state: next, alerts: [callout(first.y > 12 ? "direction.N" : "direction.S")] };
        }
        return { state: next, alerts: [callout("global.dirUnknown")] };
      },
    },
    {
      id: "concentrated-dose",
      eventKind: "StartsUsing",
      match: { abilityId: "AB17", source: chirurgeon },
      response: responses.tankBuster(),
    },
    {
      id: "poison",
      eventKind: "GainsEffect",
      match: { effectId: "838", source: chirurgeon },
      condition: canCleanse,
      alert: callout("cleanseTarget", info),
      resolve: ({ event }) => ({ target: event.target }),
    },
    {
      id: "shackles-of-fate",
      eventKind: "StartsUsing",
      match: { abilityId: "AA3D" },
      condition: isYou,
      updateState: ({ event, state }) => ({ ...state, executionerId: event.sourceId }),
    },
    {
      id: "head-splitting-roar",
      eventKind: "StartsUsing",
      match: { abilityId: "AA3B", source: "Hooded Headsman" },
      response: responses.aoe(),
    },
    {
      id: "chopping-block",
      eventKind: "StartsUsing",
      match: { abilityId: "AA4B" },
      condition: assignedExecutioner,
      alert: callout("global.getOut"),
    },
    {
      id: "execution-wheel",
      eventKind: "StartsUsing",
      match: { abilityId: "AA4C" },
      condition: assignedExecutioner,
      alert: callout("global.getIn"),
    },
    {
      id: "flaying-flail",
      eventKind: "ActionEffect",
      match: { abilityId: "AA47" },
      condition: assignedExecutioner,
      delayMs: 1000,
      alert: callout("avoidFlails", info),
    },
    {
      id: "hellmaker-adds",
      eventKind: "AddedCombatant",
      match: { npcBaseId: "48D2" },
      condition: ({ world }) => world.player.isRole("dps"),
      suppressMs: 1000,
      alert: callout("killAdds", info),
    },
    {
      id: "will-breaker",
      eventKind: "StartsUsing",
      match: { abilityId: "AF38" },
      condition: (context) => assignedExecutioner(context) && canInterrupt(context),
      alert: callout("interruptTarget"),
      resolve: ({ event }) => ({ name: event.source }),
    },
    {
      id: "relentless-torment",
      eventKind: "StartsUsing",
      match: { abilityId: "AA45" },
      condition: assignedExecutioner,
      response: responses.tankBuster(),
    },
    {
      id: "death-penalty",
      eventKind: "GainsEffect",
      match: { effectId: ["11F2", "1441"] },
      condition: canCleanse,
      alert: callout("cleanseTarget", { severity: "alarm" }),
      resolve: ({ event }) => ({ target: event.target }),
    },
    ...remainsTriggers,
  ],
} satisfies EncounterDefinition<State>);
