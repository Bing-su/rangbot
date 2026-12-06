import {
  type EncounterDefinition,
  type EncounterTrigger,
  actionExecutionKey,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const byregot = "Byregot";
const emissary = "Rhalgr's Emissary";
const rhalgr = "Rhalgr";
const azeyma = "Azeyma";
const naldthal = "Nald'thal";
const lion = "Lion of Aglaia";
const lioness = "Lioness of Aglaia";
const lineWaitMs = 500;
type State = {
  cleaves: Readonly<Record<string, boolean>>;
  seenBeacon: boolean;
  brokenWorldUntilMs: number;
  smelting: boolean;
  arrow: boolean;
  stackColor: { orange: boolean; atMs: number } | null;
  lineExecution: string | null;
};

const cleaveRules = [
  { id: "destructive-bolt", source: rhalgr, abilityId: "70B4" },
  { id: "wardens-warmth", source: azeyma, abilityId: "709F" },
  { id: "stygian-tenet", source: naldthal, abilityId: "711D" },
].flatMap(({ id, source, abilityId }): EncounterTrigger<State>[] => [
  {
    id: `${id}-on-you`,
    eventKind: "StartsUsing",
    match: { abilityId, source },
    condition: isYou,
    updateState: ({ state }) => ({ ...state, cleaves: { ...state.cleaves, [id]: true } }),
  },
  {
    id,
    eventKind: "StartsUsing",
    match: { abilityId, source },
    delayMs: 300,
    suppressMs: 1000,
    postRun: ({ state }) => ({
      state: { ...state, cleaves: { ...state.cleaves, [id]: false } },
      alerts: [
        state.cleaves[id] === true
          ? callout("global.tankCleaveOnYou")
          : callout("global.avoidTankCleaves", { severity: "info" }),
      ],
    }),
  },
]);

export const encounter = defineEncounter({
  id: "ew-alliance-aglaia",
  zoneId: "41E",
  initialState: (): State => ({
    cleaves: {},
    seenBeacon: false,
    brokenWorldUntilMs: 0,
    smelting: false,
    arrow: false,
    stackColor: null,
    lineExecution: null,
  }),
  triggers: [
    onCast("ordeal-of-thunder", { abilityId: "7176", source: byregot }, responses.aoe()),
    onCast(
      "byregots-strike",
      { abilityId: "725A", source: byregot },
      responses.knockback({ severity: "info" }),
    ),
    onCast(
      "strike-lightning",
      { abilityId: "7167", source: byregot },
      callout("knockbackLightning"),
    ),
    onCast("byregots-ward", { abilityId: "7175", source: byregot }, responses.tankCleave()),
    onCast(
      "reproduce",
      { abilityId: "716B", source: byregot },
      callout("dodgeGlowing", { severity: "info" }),
    ),
    onCast("destructive-static", { abilityId: "70E0", source: emissary }, responses.getBehind()),
    onCast("bolts-from-blue", { abilityId: "70E3", source: emissary }, responses.aoe()),
    onCast("destructive-strike", { abilityId: "70D9", source: emissary }, responses.tankCleave()),
    onCast("lightning-reign", { abilityId: "70A5", source: rhalgr }, responses.aoe()),
    ...cleaveRules,
    {
      id: "rhalgr-beacon",
      eventKind: "StartsUsing",
      match: { abilityId: "70B8", source: rhalgr },
      delayMs: 5000,
      postRun: ({ state }) => ({
        state: { ...state, seenBeacon: true },
        alerts: [callout(state.seenBeacon ? "knockbackOrbs" : "global.knockback")],
      }),
    },
    onCast("lightning-storm", { abilityId: "70BA", source: rhalgr }, responses.spread(), {
      condition: isYou,
    }),
    {
      id: "broken-world",
      eventKind: "StartsUsing",
      match: { abilityId: "70A6", source: rhalgr },
      updateState: ({ state, nowMs }) => ({ ...state, brokenWorldUntilMs: nowMs + 20000 }),
    },
    {
      id: "hand-of-destroyer-blue",
      eventKind: "StartsUsing",
      match: { abilityId: "70A9", source: rhalgr },
      postRun: ({ state, nowMs }) => ({
        alerts: [callout(nowMs < state.brokenWorldUntilMs ? "redHalfAway" : "redHalf")],
      }),
    },
    onCast("hand-of-destroyer-red", { abilityId: "70A8", source: rhalgr }, callout("blueHalf")),
    onCast("red-portal", { abilityId: "70AC", source: rhalgr }, callout("nearRedPortal")),
    onCast("double-immolation", { abilityId: "71D7", source: [lion, lioness] }, responses.aoe()),
    onCast("under-then-out", { abilityId: "71D2", source: lioness }, callout("underLionessOut")),
    onCast("out-then-under", { abilityId: "71D0", source: lion }, callout("outUnderLioness")),
    onCast("wardens-prominence", { abilityId: "70A0", source: azeyma }, responses.aoe()),
    onCast("solar-wings", { abilityId: "7081", source: azeyma }, callout("frontBack")),
    onCast("fleeting-spark", { abilityId: "709C", source: azeyma }, responses.getBehind()),
    onCast("sublime-sunset", { abilityId: "7098", source: azeyma }, callout("awayFromOrb")),
    onCast(
      "naldthal-raidwide",
      { abilityId: ["70E8", "70E9", "7121"], source: naldthal },
      responses.aoe(),
    ),
    onCast(
      "flames-out",
      { abilityId: "73A4", source: naldthal },
      callout("global.getOut", { durationMs: 6000 }),
    ),
    onCast(
      "flames-under",
      { abilityId: "73A5", source: naldthal },
      callout("getUnder", { durationMs: 6000 }),
    ),
    {
      id: "smelting",
      eventKind: "headMarker",
      match: { markerId: "00ED" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, smelting: true }),
      alert: callout("proteanOnYou"),
    },
    {
      id: "heavens-trial",
      eventKind: "StartsUsing",
      match: { abilityId: "711F", source: ["Thal", naldthal] },
      postRun: ({ state, event }) => {
        const stack =
          event.target === ""
            ? callout("global.stackMarker")
            : callout("global.stackOnPlayer", { values: { player: event.target } });
        return { state: { ...state, smelting: false }, alerts: state.smelting ? [] : [stack] };
      },
    },
    onCast("golden-tenet", { abilityId: "711B", source: naldthal }, responses.sharedTankBuster()),
    {
      id: "deepest-pit",
      eventKind: "headMarker",
      match: { markerId: "0154" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, arrow: true }),
    },
    {
      id: "far-above-deep-below",
      eventKind: "StartsUsing",
      match: { abilityId: ["73AA", "73AB"], source: naldthal },
      postRun: ({ state, event, nowMs }) => {
        const orange = event.abilityId === "73AB";
        const alerts = [];
        if (!orange) {
          alerts.push(
            state.arrow
              ? callout("dropMarkerOutside")
              : callout("ignoreFakeStack", { severity: "info" }),
          );
        } else if (state.arrow) {
          alerts.push(callout("ignoreFakeArrow", { severity: "info" }));
        }
        return { state: { ...state, arrow: false, stackColor: { orange, atMs: nowMs } }, alerts };
      },
    },
    {
      id: "hearth-above-flight-below",
      eventKind: "StartsUsing",
      match: { abilityId: ["73CA", "73CC", "73CB", "741B"], source: naldthal },
      postRun: ({ state, event, nowMs }) => {
        const orange = event.abilityId === "73CB" || event.abilityId === "741B";
        let call = callout("underIgnoreStack", { severity: "info", durationMs: 6000 });
        if (orange) {
          call = callout(state.arrow ? "outIgnoreArrow" : "global.getOut", {
            severity: "info",
            durationMs: 6000,
          });
        } else if (state.arrow) {
          call = callout("underDropMarker", { durationMs: 6000 });
        }
        return {
          state: { ...state, arrow: false, stackColor: { orange, atMs: nowMs } },
          alerts: [call],
        };
      },
    },
    {
      id: "far-flung-fire",
      eventKind: "ActionEffect",
      match: { abilityId: "73AC", source: "Nald" },
      condition: ({ state, event }) => state.lineExecution !== actionExecutionKey(event),
      updateState: ({ state, event }) => ({ ...state, lineExecution: actionExecutionKey(event) }),
      delayMs: lineWaitMs,
      postRun: ({ state, event, nowMs }) => {
        const color = state.stackColor;
        if (color === null || nowMs - color.atMs > lineWaitMs * 2) {
          return { diagnostic: "insufficientEvidence" };
        }
        const key = event.target === "" ? "lineStack" : "lineStackOn";
        return {
          state: { ...state, stackColor: null },
          alerts: color.orange ? [callout(key, { values: { player: event.target } })] : [],
        };
      },
    },
    onCast(
      "blue-quadrant",
      { abilityId: ["73BF", "741D"], source: naldthal },
      callout("blueQuadrant", { durationMs: 6000 }),
    ),
    onCast(
      "orange-quadrant",
      { abilityId: ["73C0", "741C"], source: naldthal },
      callout("orangeQuadrant", { durationMs: 6000 }),
    ),
    onCast("hell-of-fire-front", { abilityId: "72B7", source: naldthal }, responses.getBehind()),
    onCast("hell-of-fire-back", { abilityId: "72B9", source: naldthal }, callout("goFront")),
    {
      id: "magmatic-spell",
      eventKind: "StartsUsing",
      match: { abilityId: "712D", source: "Soul Vessel" },
      suppressMs: 5000,
      alert: callout("stackGroups", { severity: "info" }),
    },
  ],
} satisfies EncounterDefinition<State>);
