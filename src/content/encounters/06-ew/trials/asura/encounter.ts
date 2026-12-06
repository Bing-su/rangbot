import {
  type ActorReference,
  type Direction8,
  type EncounterDefinition,
  type EncounterTrigger,
  bearingRadians,
  callout,
  defineEncounter,
  direction4,
  direction8,
  matchTable,
  missingPositionRequest,
  onCast,
  positionEvidence,
  responses,
  rotate8,
} from "$src/content/api";

type Icon = "out" | "in" | "sides";
type Khadga = { startedAtMs: number; side: "E" | "W" | null };
type State = {
  image: ActorReference | null;
  icon: Icon | null;
  openingReleases: string[];
  sawJump: boolean;
  khadga: Khadga | null;
};
type MarkerCapture = { actor: ActorReference | null; startedAtMs: number | null };

const source = "Asura";
const center = { x: 100, y: 100 };
const iconForCast = matchTable("abilityId", [
  ["8C81", "out"],
  ["8C83", "in"],
  ["8C85", "sides"],
]);
const iconography = { abilityId: iconForCast.keys, source };
const markerTiming = { maxAgeMs: 1000, timeoutMs: 800 };

function iconReminder(icon: Icon, image: Direction8) {
  if (icon === "sides") {
    const sides =
      image === "N" || image === "S" ? { first: "E", second: "W" } : { first: "N", second: "S" };
    return callout("iconSides", { values: sides, speechKey: "iconSidesSpeech" });
  }
  const direction = icon === "in" ? image : rotate8(image, 4);
  return callout("iconDirection", { values: { icon, direction } });
}

const khadgaMarker = {
  id: "khadga-second-marker",
  eventKind: "headMarker",
  match: { markerId: "01C7" },
  condition: ({ state }) => state.khadga !== null,
  capture: ({ state, world, event }) => ({
    actor: world.actor(event.targetId).reference,
    startedAtMs: state.khadga?.startedAtMs ?? null,
  }),
  guard: ({ state, capture }) => state.khadga?.startedAtMs === capture.startedAtMs,
  request: ({ world, capture }) =>
    missingPositionRequest(
      world,
      [capture.actor],
      {
        maxAgeMs: 4500,
        notBeforeMs: capture.startedAtMs ?? 0,
      },
      markerTiming,
    ),
  postRun: ({ state, world, capture, query }) => {
    const { khadga } = state;
    if (khadga === null) {
      return {};
    }
    const point = positionEvidence(
      world,
      capture.actor,
      { maxAgeMs: 4500, notBeforeMs: khadga.startedAtMs },
      query,
    );
    const bearing = point === undefined ? undefined : bearingRadians(center, point);
    const direction = bearing === undefined ? undefined : direction8(bearing);
    return direction === "E" || direction === "W"
      ? { state: { ...state, khadga: { ...khadga, side: direction } } }
      : { diagnostic: "insufficientEvidence" };
  },
} satisfies EncounterTrigger<State, MarkerCapture>;

export const encounter = defineEncounter({
  id: "ew-trial-asura",
  zoneId: "470",
  initialState: (): State => ({
    image: null,
    icon: null,
    openingReleases: [],
    sawJump: false,
    khadga: null,
  }),
  triggers: [
    onCast("lower-realm", { abilityId: "8CA1", source }, responses.aoe()),
    onCast("cutting-jewel", { abilityId: "8CA0", source }, responses.tankCleave()),
    {
      id: "ephemerality",
      eventKind: "ActionEffect",
      match: { abilityId: "8C96", source },
      suppressMs: 2000,
      alert: callout("avoidClones"),
    },
    {
      id: "rotation-image",
      eventKind: "StartsUsing",
      // Both observed and timed entries can establish the rotation before this cast.
      match: { ...iconography, phase: "fight/rotation" },
      updateState: ({ state }) => ({ ...state, sawJump: true }),
    },
    {
      id: "iconography",
      eventKind: "StartsUsing",
      match: iconography,
      postRun: ({ event, state }) => {
        const icon = iconForCast.get(event.abilityId);
        if (icon === undefined) {
          return {};
        }
        const key = state.sawJump ? `jump.${icon}` : `icon.${icon}`;
        return {
          state: { ...state, icon },
          alerts: [callout(key, { speechKey: `${key}Speech` })],
        };
      },
    },
    {
      id: "image",
      eventKind: "ActionEffect",
      match: { abilityId: "8C80", source: "Asura Image" },
      updateState: ({ event, world, state }) => ({
        ...state,
        image: world.actor(event.sourceId).reference,
      }),
    },
    {
      id: "iconic-execution-release",
      eventKind: "ActionEffect",
      match: { abilityId: "8CB1", source, phase: "fight/opening" },
      updateState: ({ event, state }) => {
        // The third release ends the fixed set before the next Iconography cast.
        if (state.sawJump || state.openingReleases.includes(event.actionSequence)) {
          return state;
        }
        const openingReleases = [...state.openingReleases, event.actionSequence];
        return { ...state, openingReleases, sawJump: openingReleases.length === 3 };
      },
    },
    {
      id: "iconic-execution-store",
      eventKind: "ActionEffect",
      match: { abilityId: "8CB2", source },
      updateState: ({ state }) => ({ ...state, sawJump: true }),
    },
    {
      id: "iconic-execution-fixed",
      // The source places the first three images north. The position event
      // provides the direction for later sets, even if an earlier cast was missed.
      scope: "phase",
      eventKind: "ActionEffect",
      match: { ...iconography, phase: "fight/opening" },
      suppressMs: 1500,
      delayMs: 2000,
      postRun: ({ event, state }) => {
        const icon = iconForCast.get(event.abilityId);
        return state.sawJump || icon === undefined
          ? {}
          : {
              state: { ...state, icon: null },
              alerts: [iconReminder(icon, "N")],
            };
      },
    },
    {
      id: "image-jump",
      eventKind: "ActorSetPos",
      condition: ({ event, world, state }) =>
        state.image !== null &&
        state.icon !== null &&
        world.actor(event.id).matchesReference(state.image),
      postRun: ({ state, event }) => {
        const bearing = bearingRadians(center, event);
        if (state.icon === null || bearing === undefined) {
          return { diagnostic: "insufficientEvidence" };
        }
        return {
          state: { ...state, icon: null, sawJump: true },
          alerts: [iconReminder(state.icon, direction4(bearing))],
        };
      },
    },
    onCast("face-of-wrath", { abilityId: ["8C90", "8C92"], source }, callout("blueHalf")),
    onCast("face-of-delight", { abilityId: ["8C93", "8C95"], source }, callout("redHalf")),
    khadgaMarker,
    {
      id: "khadga",
      eventKind: "StartsUsing",
      match: { abilityId: "8C88", source },
      updateState: ({ state, nowMs }) => ({ ...state, khadga: { startedAtMs: nowMs, side: null } }),
      delayMs: 4500,
      task: { policy: "replacePending" },
      postRun: ({ state }) => {
        const side = state.khadga?.side;
        const next = { ...state, khadga: null };
        if (side === undefined || side === null) {
          return { state: next, diagnostic: "insufficientEvidence" };
        }
        const values =
          side === "W"
            ? { first: "SE", second: "SW", third: "E", fourth: "W" }
            : { first: "SW", second: "SE", third: "W", fourth: "E" };
        return {
          state: next,
          alerts: [callout("khadga", { durationMs: 19500, speechKey: "khadgaSpeech", values })],
        };
      },
    },
  ],
} satisfies EncounterDefinition<State>);
