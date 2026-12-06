import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const kaliya = "Proto-Kaliya";
const drone = "Weapons Drone";
const breakLineOfSight = responses.breakLineOfSight();

type Charge = {
  targetId: string;
  sourceId: string;
  effectId: string;
  applicationSequence: number;
};
type State = {
  playerCharge: Charge | null;
  droneCharges: Readonly<Record<string, Charge | null>>;
  tetheredPair: { player: Charge; drone: Charge } | null;
};

function initialState(): State {
  return { playerCharge: null, droneCharges: {}, tetheredPair: null };
}

function observedCharge({ event, world }: RuleContext<"GainsEffect", State>): Charge | null {
  const status = world.statusEffect(event);
  if (status.kind !== "active") {
    return null;
  }
  const { targetId, sourceId, effectId } = event;
  return {
    targetId,
    sourceId,
    effectId,
    applicationSequence: status.observation.applicationSequence,
  };
}

function ringDecision({ state, world }: RuleContext<"StartsUsing", State>) {
  const pair = state.tetheredPair;
  // The next Ring must use a new tether and charge observations, even if cleanup is missed.
  if (
    pair === null ||
    world.statusEffect(pair.player, pair.player.applicationSequence).kind !== "active" ||
    world.statusEffect(pair.drone, pair.drone.applicationSequence).kind !== "active"
  ) {
    return { state: initialState(), diagnostic: "insufficientEvidence" };
  }
  const matchingCharge = (pair.player.effectId === "D5A") === (pair.drone.effectId === "D58");
  return {
    state: initialState(),
    alerts: [callout(matchingCharge ? "pushIntoSafeSpot" : "pullIntoSafeSpot")],
  };
}

export const encounter = defineEncounter({
  id: "ew-deep-dungeon-eureka-orthos-71-80",
  zoneId: "452",
  initialState,
  resetOn: [
    { combatTransition: "changed" },
    { eventKind: "ActorControl", match: { command: ["4000000F", "40000010"] } },
  ],
  triggers: [
    onCast(
      "slowcall",
      { abilityId: "7F7B", source: "Orthos Toco Toco" },
      callout("global.awayFromFront"),
    ),
    onCast(
      "rear",
      { abilityId: "81A8", source: "Orthos Primelephas" },
      callout("global.outOfMelee"),
    ),
    onCast("wide-blaster", { abilityId: "81A6", source: "Orthos Coeurl" }, responses.getBehind()),
    onCast("tail-swing", { abilityId: "7F87", source: "Orthos Coeurl" }, callout("frontOrSides")),
    onCast(
      "scythe-tail",
      { abilityId: "7F90", source: "Orthos Thunderbeast" },
      callout("global.getOut"),
    ),
    onCast("spark", { abilityId: "7F94", source: "Orthos Thunderbeast" }, callout("global.getIn")),
    onCast(
      "the-killing-paw",
      { abilityId: "81A9", source: "Orthos Gulo Gulo" },
      callout("stayBehind", { durationMs: 5000 }),
    ),
    onCast("chirp", { abilityId: "7F7D", source: "Orthos Skatene" }, callout("global.outOfMelee")),
    onCast(
      "blistering-roar",
      { abilityId: "81AF", source: "Orthos Flamebeast" },
      responses.getBehind(),
    ),
    onCast(
      "eye-of-the-fierce",
      { abilityId: "7F9B", source: "Bird of Orthos" },
      callout("global.lookAway"),
    ),
    onCast(
      "revelation",
      { abilityId: "7F9A", source: "Bird of Orthos" },
      responses.awayFrom(callout("global.avoidAoe")),
    ),
    {
      id: "winds-of-winter",
      eventKind: "StartsUsing",
      match: { abilityId: "81AA", source: "Orthos Kargas" },
      response: {
        evaluate: (context) =>
          context.world.player.hasCapability("stun")
            ? {
                alerts: [
                  callout("stunOrBreakLineOfSight", { values: { target: context.event.source } }),
                ],
              }
            : breakLineOfSight.evaluate(context),
      },
    },
    onCast("ripe-banana", { abilityId: "81AB", source: "Orthos Sasquatch" }, breakLineOfSight),
    onCast("resonance", { abilityId: "7ABE", source: kaliya }, responses.tankCleave()),
    onCast("centralized-nerve-gas", { abilityId: "7ABF", source: kaliya }, responses.getBehind()),
    onCast("leftward-nerve-gas", { abilityId: "7AC0", source: kaliya }, responses.goRight()),
    onCast("rightward-nerve-gas", { abilityId: "7AC1", source: kaliya }, responses.goLeft()),
    {
      id: "player-charge",
      eventKind: "GainsEffect",
      match: { effectId: ["D5A", "D5B"] },
      condition: isYou,
      updateState: (context) => ({
        ...context.state,
        playerCharge: observedCharge(context),
        tetheredPair: null,
      }),
    },
    {
      id: "drone-charge",
      eventKind: "GainsEffect",
      match: { effectId: ["D58", "D59"], target: drone },
      updateState: (context) => {
        const { event, state, world } = context;
        const actor = world.actor(event.targetId);
        const { id } = actor;
        if (id === undefined) {
          return state;
        }
        const { tetheredPair } = state;
        return {
          ...state,
          droneCharges: { ...state.droneCharges, [id]: observedCharge(context) },
          tetheredPair: actor.matches(tetheredPair?.drone.targetId) ? null : tetheredPair,
        };
      },
    },
    {
      id: "charge-tether",
      eventKind: "Tether",
      match: { id: "0026", source: drone },
      condition: isYou,
      updateState: ({ event, state, world }) => {
        const tetheredDrone = world.actor(event.sourceId);
        // Either participant gaining a new charge invalidates the pair before this rule runs.
        if (tetheredDrone.matches(state.tetheredPair?.drone.targetId)) {
          return state;
        }
        const { id } = tetheredDrone;
        const droneCharge = id === undefined ? null : (state.droneCharges[id] ?? null);
        const { playerCharge } = state;
        // The next tether needs newly observed charges even when Ring and cleanup are missed.
        return {
          ...initialState(),
          tetheredPair:
            playerCharge === null || droneCharge === null
              ? null
              : { player: playerCharge, drone: droneCharge },
        };
      },
    },
    {
      id: "nerve-gas-ring",
      eventKind: "StartsUsing",
      match: { abilityId: "7AC2", source: kaliya },
      postRun: ringDecision,
    },
    {
      id: "nerve-gas-ring-cleanup",
      eventKind: "StartsUsing",
      match: { abilityId: "7AC5", source: kaliya },
      updateState: initialState,
    },
  ],
} satisfies EncounterDefinition<State>);
