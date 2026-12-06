import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const excalibur = "Excalibur";
const systemGamma = "Orthosystem γ";
const orthotaur = "Servomechanical Orthotaur";
const orthochimera = "Servomechanical Orthochimera";
const sphinx = "Orthos Sphinx";

type Temperature = "fire" | "ice";

type State = {
  temperature: { effectId: string; sourceId: string; targetId: string } | null;
};

function reactToTemperature(
  { state, world }: RuleContext<"StartsUsing", State>,
  forge?: Temperature,
) {
  // Paradoxum invalidates the last gain. An explicit loss or elapsed duration also ends it.
  const status = state.temperature;
  if (status === null || world.statusEffect(status).kind !== "active") {
    return {
      diagnostic: "insufficientEvidence",
      alerts: forge === undefined ? [] : [callout("checkTemperature")],
    };
  }
  const temperature = status.effectId === "D52" ? "fire" : "ice";
  if (forge !== undefined && forge !== temperature) {
    return { alerts: [callout("avoidLines")] };
  }
  return { alerts: [callout(temperature === "fire" ? "getHitByIce" : "getHitByFire")] };
}

export const encounter = defineEncounter({
  id: "ew-deep-dungeon-eureka-orthos-91-100",
  zoneId: "454",
  initialState: (): State => ({ temperature: null }),
  resetOn: [
    { combatTransition: "changed" },
    { eventKind: "ActorControl", match: { command: ["4000000F", "40000010"] } },
  ],
  triggers: [
    onCast(
      "aetherochemical-cannon",
      { abilityId: "81B0", source: "Orthos Mining Drone" },
      responses.getBehind(),
    ),
    onCast("high-voltage", { abilityId: "806E", source: systemGamma }, responses.interruptOrOut()),
    onCast(
      "repelling-cannons",
      { abilityId: "806D", source: systemGamma },
      callout("global.getOut"),
    ),
    onCast("ring-cannon", { abilityId: "806C", source: systemGamma }, callout("global.getIn")),
    onCast(
      "aetherochemical-laser",
      { abilityId: "8074", source: "Orthosystem α" },
      responses.getBehind(),
    ),
    onCast("self-detonate", { abilityId: "806A", source: "Orthodrone" }, callout("global.getOut")),
    onCast(
      "citadel-buster",
      { abilityId: "8084", source: "Orthos Motherbit" },
      callout("global.awayFromFront"),
    ),
    onCast(
      "32-tonze-swipe",
      { abilityId: "8099", source: orthotaur },
      callout("global.awayFromFront"),
    ),
    onCast("128-tonze-swing", { abilityId: "809A", source: orthotaur }, callout("global.getOut")),
    onCast("engulfing-ice", { abilityId: "808A", source: orthochimera }, responses.goLeft()),
    onCast("dragon-breath", { abilityId: "808B", source: orthochimera }, responses.goRight()),
    onCast(
      "scorpion-sting",
      { abilityId: "808C", source: orthochimera },
      callout("global.goFront"),
    ),
    onCast("ram-voice", { abilityId: "808D", source: orthochimera }, callout("global.getOut")),
    onCast("dragon-voice", { abilityId: "808E", source: orthochimera }, callout("global.getUnder")),
    onCast(
      "laserblade",
      { abilityId: "8070", source: "Orthos Mithridates" },
      responses.getBehind(),
    ),
    onCast("naked-soul", { abilityId: "8093", source: sphinx }, callout("global.lookAway")),
    onCast("swinge", { abilityId: "8091", source: sphinx }, responses.getBehind()),
    onCast(
      "rotoswipe",
      { abilityId: "807D", source: "Orthonaught" },
      callout("global.awayFromFront"),
    ),
    onCast(
      "pounce-errant",
      { abilityId: "8078", source: "Orthos Zaghnal" },
      responses.awayFrom(callout("global.spread")),
    ),
    onCast(
      "allagan-fear",
      { abilityId: "8080", source: "Orthos Fitter" },
      callout("global.lookAway"),
    ),
    onCast(
      "empty-souls-caliber",
      { abilityId: "7A60", source: excalibur },
      callout("global.getUnder"),
    ),
    onCast(
      "solid-souls-caliber",
      { abilityId: "7A5F", source: excalibur },
      callout("global.getOut"),
    ),
    onCast("caliburni", { abilityId: "7A65", source: excalibur }, responses.getBehind()),
    {
      id: "paradoxum",
      eventKind: "StartsUsing",
      match: { abilityId: "7A79", source: excalibur },
      updateState: () => ({ temperature: null }),
      response: responses.aoe(),
    },
    {
      id: "paradoxum-temperature",
      eventKind: "GainsEffect",
      match: { effectId: ["D52", "D53"] },
      condition: isYou,
      updateState: ({ event: { effectId, sourceId, targetId } }) => ({
        temperature: { effectId, sourceId, targetId },
      }),
    },
    {
      id: "thermal-divide",
      eventKind: "StartsUsing",
      match: { abilityId: ["7A75", "7A76"], source: excalibur },
      postRun: reactToTemperature,
    },
    {
      id: "flameforge",
      eventKind: "StartsUsing",
      match: { abilityId: "7A61", source: excalibur },
      postRun: (context) => reactToTemperature(context, "fire"),
    },
    {
      id: "frostforge",
      eventKind: "StartsUsing",
      match: { abilityId: "7A62", source: excalibur },
      postRun: (context) => reactToTemperature(context, "ice"),
    },
  ],
} satisfies EncounterDefinition<State>);
