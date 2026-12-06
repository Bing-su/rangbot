import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  classifyTarget,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const grebuloff = "Caustic Grebuloff";
const peacekeeper = "Peacekeeper";
const rala = "Ra-la";
// Opening Benevolence precedes the center cleave by about 13s. The next cleave is over 70s later.
const centerEvidenceMs = 25_000;

type State = { embrace: { kind: "center"; expiresAtMs: number } | { kind: "edge" } | null };
type EmbraceEvidence = Record<
  "openingBenevolence" | "stillEmbrace",
  "StartsUsing" | "ActionEffect"
>;

function rememberCenter({
  nowMs,
  state,
}: Pick<RuleContext<"StartsUsing", State>, "nowMs" | "state">): State {
  if (state.embrace?.kind === "edge") {
    return state;
  }
  return { embrace: { kind: "center", expiresAtMs: nowMs + centerEvidenceMs } };
}

const rememberEdge = (): State => ({ embrace: { kind: "edge" } });
const initialState = (): State => ({ embrace: null });

function elimination({ event, world }: RuleContext<"StartsUsing">) {
  const { relation, name } = classifyTarget({ event, world });
  if (relation === "self") {
    return { alerts: [callout("tankLaserOnYou")] };
  }
  const role = world.player.role();
  if (relation === "unknown" || name === undefined || role === undefined) {
    return { alerts: [callout("tankLaser", { severity: "info" })] };
  }
  const values = { player: name };
  return {
    alerts: [
      role === "healer"
        ? callout("tankLaserOnPlayer", { values })
        : callout("avoidLaserOnPlayer", { severity: "info", values }),
    ],
  };
}

function lovingEmbrace({ event, nowMs, state }: RuleContext<"StartsUsing", State>) {
  const { embrace } = state;
  const rightCleave = event.abilityId === "6557";
  if (embrace?.kind === "edge") {
    return { alerts: [callout(rightCleave ? "global.goRight" : "global.goLeft")] };
  }
  if (embrace?.kind === "center" && nowMs < embrace.expiresAtMs) {
    return {
      state: rememberEdge(),
      alerts: [callout(rightCleave ? "global.goLeft" : "global.goRight")],
    };
  }
  return { alerts: [callout("dodgeCleave")] };
}

export const encounter = defineEncounter({
  id: "ew-dungeon-the-dead-ends",
  zoneId: "3CD",
  initialState,
  triggers: [
    onCast("miasmata", { abilityId: "653C", source: grebuloff }, responses.aoe()),
    {
      id: "certain-solitude",
      eventKind: "ActionEffect",
      match: { abilityId: "6EBD", source: grebuloff },
      condition: isYou,
      alert: callout("global.doritoStack"),
    },
    onCast("blighted-water", { abilityId: "6542", source: grebuloff }, responses.stack()),
    {
      id: "befoulment",
      eventKind: "StartsUsing",
      match: { abilityId: "6544", source: grebuloff },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "necrosis",
      eventKind: "GainsEffect",
      match: { effectId: "B95" },
      condition: ({ world }) => world.player.hasCapability("cleanse"),
      alert: callout("global.esunaPlayer", { severity: "info" }),
      resolve: ({ event }) => ({ player: event.target }),
    },
    onCast("pox-flail", { abilityId: "6540", source: grebuloff }, responses.tankBuster()),
    onCast("decimation", { abilityId: "6550", source: peacekeeper }, responses.aoe()),
    {
      id: "peacekeeper-spread",
      eventKind: "StartsUsing",
      match: { abilityId: ["6EC7", "6548"], source: peacekeeper },
      condition: isYou,
      response: responses.spread(),
    },
    onCast(
      "order-to-fire",
      { abilityId: "6EBF", source: peacekeeper },
      callout("betweenBits", { severity: "info" }),
    ),
    onCast("eclipsing-exhaust", { abilityId: "654B", source: peacekeeper }, responses.knockback()),
    {
      id: "elimination",
      eventKind: "StartsUsing",
      match: { abilityId: "654F", source: peacekeeper },
      postRun: elimination,
    },
    {
      id: "ra-la-arena-seal",
      eventKind: "SystemLogMessage",
      match: { id: "7DC", param1: "100A" },
      updateState: initialState,
    },
    onCast("warm-glow", { abilityId: "655E", source: rala }, responses.aoe()),
    onCast("pity", { abilityId: "655D", source: rala }, responses.tankBuster()),
    onCast("benevolence", { abilityId: "655A", source: rala }, responses.stack()),
    {
      id: "center-embrace-evidence",
      eventGroup: "openingBenevolence",
      match: { source: rala, phase: "ra-la/opening" },
      events: {
        StartsUsing: { match: { abilityId: "655A" }, updateState: rememberCenter },
        ActionEffect: { match: { abilityId: "6559" }, updateState: rememberCenter },
      },
    },
    {
      id: "edge-embrace-evidence",
      eventKind: "ActionEffect",
      match: { abilityId: "6554", source: rala, phase: "ra-la/rotation" },
      updateState: rememberEdge,
    },
    {
      // Still Embrace only precedes edge cleaves, so it also works without a timeline clock.
      id: "still-embrace-evidence",
      eventGroup: "stillEmbrace",
      match: { source: rala },
      events: {
        StartsUsing: { match: { abilityId: "655C" }, updateState: rememberEdge },
        ActionEffect: { match: { abilityId: "655B" }, updateState: rememberEdge },
      },
    },
    {
      id: "loving-embrace",
      eventKind: "StartsUsing",
      match: { abilityId: ["6557", "6558"], source: rala },
      postRun: lovingEmbrace,
    },
    {
      id: "still-embrace",
      eventKind: "StartsUsing",
      match: { abilityId: "655C", source: rala },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "doom",
      eventKind: "GainsEffect",
      match: { effectId: "6E9" },
      condition: ({ world }) => world.player.hasCapability("cleanse"),
      alert: callout("healPlayerToFull"),
      resolve: ({ event }) => ({ player: event.target }),
    },
  ],
} satisfies EncounterDefinition<State, EmbraceEvidence>);
