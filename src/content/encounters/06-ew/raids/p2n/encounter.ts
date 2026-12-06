import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  direction4,
  hasCoordinate,
  headingBearingRadians,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

type State = { hasCoherenceFlare: boolean };
const source = "Hippokampos";
const hippoBodyNpcId = 13721;

function cataractCallout(abilityId: string, heading: number) {
  const bearing = headingBearingRadians(heading);
  if (abilityId === "67F8") {
    return callout(`corners.${direction4(bearing)}`);
  }
  const turn = abilityId === "67F7" ? -Math.PI / 2 : Math.PI / 2;
  return callout(`direction.${direction4(bearing + turn)}`);
}

export const encounter = defineEncounter({
  id: "ew-raid-p2n",
  zoneId: "3EC",
  initialState: (): State => ({ hasCoherenceFlare: false }),
  triggers: [
    onCast("raidwide", { abilityId: ["680F", "67F6"], source }, responses.aoe()),
    onCast("doubled-impact", { abilityId: "680E", source }, responses.sharedTankBuster()),
    {
      id: "spoken-cataract",
      eventKind: "StartsUsing",
      match: { abilityId: ["67F8", "67F7", "67F9"], source },
      delayMs: 1000,
      request: ({ nowMs }) => ({
        bnpcId: hippoBodyNpcId,
        maxAgeMs: 500,
        timeoutMs: 500,
        notBeforeMs: nowMs,
        required: ["heading"],
      }),
      postRun: ({ event, query }) => {
        const body =
          query?.kind === "positions" && query.positions.length === 1
            ? query.positions[0]
            : undefined;
        return body?.heading === undefined
          ? { diagnostic: "insufficientEvidence" }
          : { alerts: [cataractCallout(event.abilityId, body.heading)] };
      },
    },
    {
      id: "tainted-flood",
      eventKind: "StartsUsing",
      match: { abilityId: "6809", source },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "predatory-sight",
      eventKind: "StartsUsing",
      match: { abilityId: "680A", source },
      delayMs: 3000,
      alert: callout("global.doritoStack"),
    },
    {
      id: "coherence-flare",
      eventKind: "headMarker",
      match: { markerId: "0057" },
      updateState: () => ({ hasCoherenceFlare: true }),
      condition: isYou,
      alert: callout("flareOnYou"),
    },
    {
      id: "coherence-stack",
      eventKind: "ActionEffect",
      match: { abilityId: "6D14", targetIndex: 0 },
      postRun: ({ event, state }) => ({
        // A flare belongs to this stack assignment only.
        state: { hasCoherenceFlare: false },
        alerts: state.hasCoherenceFlare
          ? []
          : [callout("lineStackOn", { values: { player: event.target } })],
      }),
    },
    {
      id: "coherence-start",
      eventKind: "StartsUsing",
      match: { abilityId: "6801", source },
      updateState: () => ({ hasCoherenceFlare: false }),
    },
    onCast("shockwave", { abilityId: "6807", source }, responses.knockback()),
    {
      id: "dissociation",
      eventKind: "StartsUsing",
      match: { abilityId: "6806", source },
      postRun: ({ event }) => {
        if (!hasCoordinate(event.x) || event.x === 100) {
          return { diagnostic: "insufficientEvidence" };
        }
        return { alerts: [callout(event.x > 100 ? "direction.W" : "direction.E")] };
      },
    },
  ],
} satisfies EncounterDefinition<State>);
