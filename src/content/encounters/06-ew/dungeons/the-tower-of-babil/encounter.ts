import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  defineEncounter,
  isYou,
  matchTable,
  onCast,
  responses,
} from "$src/content/api";

type PolarityMark = { negative: boolean; observedAtMs: number };
type State = { playerMark: PolarityMark | null; barnabasMark: PolarityMark | null };

const barnabas = "Barnabas";
const lugae = "Lugae";
const anima = "Anima";
const emptyMarks = (): State => ({ playerMark: null, barnabasMark: null });
const polarityCasts = matchTable("abilityId", [
  ["6246", { mechanic: "scrapline" }],
  ["62F0", { mechanic: "scrapline" }],
  ["6245", { mechanic: "pound", bossNegative: true }],
  ["62EE", { mechanic: "pound", bossNegative: false }],
]);
// The markers precede or accompany the 6.7s casts. The source separates the two casts by about 30s.
const polarityMarkLifetimeMs = 10_000;

function freshPolarity(mark: PolarityMark | null, nowMs: number) {
  if (mark === null || nowMs - mark.observedAtMs >= polarityMarkLifetimeMs) {
    return undefined;
  }
  return mark.negative;
}

function resolvePolarity({ event, nowMs, state }: RuleContext<"StartsUsing", State>) {
  const cast = polarityCasts.get(event.abilityId);
  if (cast === undefined) {
    return {};
  }
  const barnabasNegative =
    cast.mechanic === "pound" ? cast.bossNegative : freshPolarity(state.barnabasMark, nowMs);
  const playerNegative = freshPolarity(state.playerMark, nowMs);
  if (playerNegative === undefined || barnabasNegative === undefined) {
    return { state: emptyMarks(), diagnostic: "insufficientEvidence" as const };
  }

  const distance = playerNegative === barnabasNegative ? "Close" : "Far";
  return {
    state: emptyMarks(),
    alerts: [callout(`${cast.mechanic}${distance}`, { severity: "info" })],
  };
}

export const encounter = defineEncounter({
  id: "ew-dungeon-the-tower-of-babil",
  zoneId: "3C9",
  initialState: emptyMarks,
  triggers: [
    onCast(
      "ground-and-pound",
      { abilityId: ["6247", "62EA"], source: barnabas },
      callout("global.awayFromFront"),
    ),
    {
      id: "player-polarity",
      eventKind: "headMarker",
      match: { markerId: ["00A2", "00A3"] },
      condition: isYou,
      updateState: ({ state, event, nowMs }) => ({
        ...state,
        playerMark: { negative: event.markerId === "00A3", observedAtMs: nowMs },
      }),
    },
    {
      id: "barnabas-polarity",
      eventKind: "headMarker",
      match: { markerId: ["0122", "0123"], target: barnabas },
      updateState: ({ state, event, nowMs }) => ({
        ...state,
        barnabasMark: { negative: event.markerId === "0122", observedAtMs: nowMs },
      }),
    },
    {
      id: "dynamic-polarity",
      eventKind: "StartsUsing",
      match: { abilityId: polarityCasts.keys, source: barnabas },
      delayMs: 500,
      postRun: resolvePolarity,
    },
    onCast(
      "rolling-scrapline",
      { abilityId: "62EB", source: barnabas },
      callout("global.outOfMelee", { severity: "info" }),
    ),
    {
      id: "shocking-force",
      eventKind: "headMarker",
      match: { markerId: "003E" },
      response: responses.stack(),
    },
    {
      id: "magitek-chakram",
      eventKind: "ActionEffect",
      match: { abilityId: "62F3", source: lugae },
      suppressMs: 10000,
      alert: callout("shrink", { severity: "info" }),
    },
    {
      id: "downpour",
      eventKind: "ActionEffect",
      match: { abilityId: "62F5", source: lugae },
      alert: callout("frog", { severity: "info" }),
    },
    onCast("thermal-suppression", { abilityId: "62FA", source: lugae }, responses.aoe()),
    {
      id: "magitek-explosive",
      eventKind: "ActionEffect",
      match: { abilityId: "62F8", source: lugae },
      alert: callout("avoidBombLines", { severity: "info" }),
    },
    {
      id: "lunar-nail",
      eventKind: "ActionEffect",
      match: { abilityId: "62FE", source: anima },
      alert: callout("safeQuadrant", { severity: "info" }),
    },
    onCast("mega-graviton", { abilityId: "6300", source: anima }, responses.aoe()),
    {
      id: "aetherial-pull",
      eventKind: "StartsUsing",
      match: { abilityId: "6301", source: "Mega-graviton" },
      condition: isYou,
      alert: callout("awayFromTether"),
    },
    {
      id: "boundless-pain",
      eventKind: "ActionEffect",
      match: { abilityId: "6303", source: anima },
      alert: callout("getToCorner"),
    },
    {
      id: "coffin-scratch",
      eventKind: "headMarker",
      match: { markerId: "00C5" },
      condition: isYou,
      alert: callout("chasingPuddles"),
    },
  ],
} satisfies EncounterDefinition<State>);
