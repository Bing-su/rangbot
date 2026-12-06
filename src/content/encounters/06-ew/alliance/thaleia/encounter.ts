import {
  type EncounterDefinition,
  type EncounterTriggers,
  callout,
  defineEncounter,
  isYou,
  matchTable,
  onCast,
  responses,
} from "$src/content/api";
import { tankOrBlueMage } from "$src/content/player-roles";

const thaliak = "Thaliak";
const llymlaen = "Llymlaen";
const oschon = "Oschon";
const eulogia = "Eulogia";

type Form = "Left" | "Right" | "Inside";
type State = {
  busterTargets: readonly string[];
  soaringMinuet: boolean;
  firstForm: Form | null;
  secondForm: Form | null;
};

const forms = matchTable<{ ordinal: 1 | 2 | 3; direction: Form }>("abilityId", [
  ["8A0A", { ordinal: 1, direction: "Left" }],
  ["8A0D", { ordinal: 1, direction: "Right" }],
  ["8A10", { ordinal: 1, direction: "Inside" }],
  ["8A0B", { ordinal: 2, direction: "Left" }],
  ["8A0E", { ordinal: 2, direction: "Right" }],
  ["8A11", { ordinal: 2, direction: "Inside" }],
  ["8A0C", { ordinal: 3, direction: "Left" }],
  ["8A0F", { ordinal: 3, direction: "Right" }],
  ["8A12", { ordinal: 3, direction: "Inside" }],
]);

const thrusts = matchTable("markerId", [
  ["0182", "thousandfoldBack"],
  ["0183", "thousandfoldFront"],
  ["0184", "thousandfoldLeft"],
  ["0185", "thousandfoldRight"],
]);

const knockbackCues = [
  "thaliak/opening/rheognosis-10436",
  "thaliak/opening/rheognosis-11917",
  "thaliak/opening/rheognosis-13651",
  "thaliak/rotation/rheognosis-13651",
] as const;

const bankCasts = [
  { id: "left-bank", abilityId: "88D2", direction: "global.goRight", delayMs: 0 },
  { id: "right-bank", abilityId: "88D3", direction: "global.goLeft", delayMs: 0 },
  { id: "left-bank-hieroglyphika", abilityId: "8C2C", direction: "global.goRight", delayMs: 12000 },
  { id: "right-bank-hieroglyphika", abilityId: "8C2D", direction: "global.goLeft", delayMs: 12000 },
];
const thaliakBanks: EncounterTriggers<State> = bankCasts.map(
  ({ id, abilityId, direction, delayMs }) => ({
    id,
    eventKind: "StartsUsing",
    match: { abilityId, source: thaliak },
    delayMs,
    alert: callout(direction),
  }),
);

export const encounter = defineEncounter({
  id: "ew-alliance-thaleia",
  zoneId: "49A",
  initialState: (): State => ({
    busterTargets: [],
    soaringMinuet: false,
    firstForm: null,
    secondForm: null,
  }),
  triggers: [
    {
      id: "rheognosis-knockback",
      on: { kind: "timelineCue", eventId: knockbackCues, beforeMs: 5000, suppressMs: 5000 },
      alert: callout("global.knockback"),
    },
    onCast(
      "katarraktes",
      { abilityId: "88D1", source: thaliak },
      callout("global.bleedAoe", { severity: "info" }),
    ),
    onCast("thlipsis", { abilityId: "88D8", source: thaliak }, responses.stack()),
    ...thaliakBanks,
    onCast("hydroptosis", { abilityId: "88D5", source: thaliak }, responses.spread(), {
      condition: isYou,
    }),
    {
      id: "tank-cleave-markers",
      eventKind: "headMarker",
      // The Arrow's small marker is reused for Sunbeam.
      match: { markerId: ["01D7", "0158", "01F4"] },
      updateState: ({ state, event }) => ({
        ...state,
        busterTargets: [...new Set([...state.busterTargets, event.targetId])],
      }),
      delayMs: ({ state }) => (state.busterTargets.length === 3 ? 0 : 500),
      postRun: ({ state, world }) => {
        if (state.busterTargets.length === 0) {
          return {};
        }
        const targeted = state.busterTargets.some((targetId) => world.player.matches(targetId));
        const alert = targeted
          ? callout("global.tankCleaveOnYou", {
              severity: tankOrBlueMage(world.player) ? "alert" : "alarm",
            })
          : callout("tankCleaves", { severity: "info" });
        return { state: { ...state, busterTargets: [] }, alerts: [alert] };
      },
    },
    onCast(
      "rheognosis",
      { abilityId: "88C4", source: thaliak },
      callout("rheognosis", { severity: "info" }),
    ),
    onCast(
      "rheognosis-petrine",
      { abilityId: "88C5", source: thaliak },
      callout("rheognosisPetrine", { severity: "info" }),
    ),
    onCast(
      "thaliak-hieroglyphika",
      { abilityId: "88CF", source: thaliak },
      callout("hieroglyphika", { severity: "info" }),
    ),
    onCast("tempest", { abilityId: "880B", source: llymlaen }, responses.aoe()),
    onCast(
      "seafoam-spiral",
      { abilityId: "880D", source: llymlaen },
      callout("global.getUnder", { severity: "info" }),
    ),
    onCast("wind-rose", { abilityId: "880C", source: llymlaen }, callout("global.getOut")),
    onCast(
      "trident-knockback",
      { abilityId: "8811", source: llymlaen },
      callout("global.knockback", { severity: "info" }),
    ),
    onCast(
      "surging-wave",
      { abilityId: "8812", source: llymlaen },
      callout("surgingWave", { severity: "info" }),
    ),
    onCast("left-strait", { abilityId: "8851", source: llymlaen }, responses.goRight()),
    onCast("right-strait", { abilityId: "8852", source: llymlaen }, responses.goLeft()),
    onCast("deep-dive", { abilityId: ["8819", "8834"], source: llymlaen }, responses.stack()),
    onCast("stormwinds", { abilityId: "881F", source: llymlaen }, responses.spread(), {
      condition: isYou,
    }),
    onCast(
      "llymlaen-tridents",
      { abilityId: "881A", source: llymlaen },
      callout("tridents", { severity: "info", durationMs: 12000 }),
    ),
    onCast(
      "godsbane",
      { abilityId: "8824", source: llymlaen },
      callout("global.bleedAoe", { severity: "info" }),
    ),
    onCast("sudden-downpour", { abilityId: ["8999", "899A"], source: oschon }, responses.aoe()),
    onCast("trek-shot", { abilityId: "898E", source: oschon }, callout("trekShot")),
    {
      id: "reproduce",
      eventKind: "StartsUsing",
      match: { abilityId: "8989", source: oschon },
      postRun: ({ state }) => ({
        alerts: [callout(state.soaringMinuet ? "reproduceTwo" : "reproduceOne")],
      }),
    },
    {
      id: "flinted-foehn",
      eventKind: "headMarker",
      match: { markerId: "013C" },
      postRun: ({ event, world }) => ({
        alerts: [
          world.player.matches(event.targetId)
            ? callout("flintedFoehnSelf")
            : callout("flintedFoehnOther", { values: { player: event.target } }),
        ],
      }),
    },
    {
      id: "oschon-soaring-minuet",
      eventKind: "StartsUsing",
      match: { abilityId: ["8D0E", "8994"], source: oschon },
      updateState: ({ state }) => ({ ...state, soaringMinuet: true }),
      response: responses.getBehind(),
    },
    {
      id: "oschon-climbing-shot",
      eventKind: "StartsUsing",
      match: { abilityId: ["8990", "8991", "8992", "8993"], source: oschon },
      suppressMs: 10000,
      alert: callout("oschonClimbingShot"),
    },
    onCast(
      "lofty-peaks",
      { abilityId: "89A7", source: oschon },
      callout("loftyPeaks", { severity: "info" }),
    ),
    onCast("piton-pull-ne-sw", { abilityId: "89A9", source: oschon }, callout("pitonPullNeSw")),
    onCast("piton-pull-nw-se", { abilityId: "89AA", source: oschon }, callout("pitonPullNwSe")),
    onCast("altitude", { abilityId: "89AF", source: oschon }, callout("altitude")),
    onCast(
      "wandering-shot-north",
      { abilityId: "8CF6", source: oschon },
      callout("wanderingShotNorth"),
    ),
    onCast(
      "wandering-shot-south",
      { abilityId: "8CF7", source: oschon },
      callout("wanderingShotSouth"),
    ),
    onCast(
      "wandering-volley-north",
      { abilityId: "89AC", source: oschon },
      callout("wanderingVolleyNorth"),
    ),
    onCast(
      "wandering-volley-south",
      { abilityId: "89AD", source: oschon },
      callout("wanderingVolleySouth"),
    ),
    onCast("dawn-of-time", { abilityId: "8A03", source: eulogia }, responses.aoe()),
    {
      id: "reset-eulogia-forms",
      eventKind: "ActionExecution",
      match: { abilityId: ["8A08", "8A16"], source: eulogia },
      updateState: ({ state }) => ({ ...state, firstForm: null, secondForm: null }),
    },
    {
      id: "eulogia-forms",
      eventKind: "StartsUsing",
      match: { abilityId: forms.keys, source: eulogia },
      postRun: ({ event, state }) => {
        const form = forms.get(event.abilityId);
        if (form === undefined) {
          return {};
        }
        const single = callout(`formDirection.${form.direction}`, {
          severity: "info",
          durationMs: 4000,
        });
        if (form.ordinal === 1) {
          return {
            state: { ...state, firstForm: form.direction, secondForm: null },
            alerts: [single],
          };
        }
        if (form.ordinal === 2) {
          return { state: { ...state, secondForm: form.direction }, alerts: [single] };
        }
        // The cast ID identifies its slot even if an earlier form was missed.
        const { firstForm, secondForm } = state;
        const alert =
          firstForm !== null && secondForm !== null
            ? callout("formSequence", {
                severity: "info",
                durationMs: 19000,
                values: { form1: firstForm, form2: secondForm, form3: form.direction },
              })
            : single;
        return { state: { ...state, firstForm: null, secondForm: null }, alerts: [alert] };
      },
    },
    onCast("the-whorl", { abilityId: "8A2F", source: eulogia }, responses.bigAoe()),
    onCast(
      "loves-light",
      { abilityId: "8A30", source: eulogia },
      callout("lovesLight", { severity: "info", durationMs: 10000 }),
    ),
    onCast(
      "hydrostasis",
      { abilityId: "8A37", source: eulogia },
      callout("hydrostasis", { severity: "info", durationMs: 13000 }),
    ),
    onCast(
      "eulogia-hieroglyphika",
      { abilityId: "8A43", source: eulogia },
      callout("hieroglyphika", { severity: "info", durationMs: 20000 }),
    ),
    onCast("destroyer-red", { abilityId: "8A47", source: eulogia }, callout("destroyerRed")),
    onCast("destroyer-blue", { abilityId: "8A48", source: eulogia }, callout("destroyerBlue")),
    onCast(
      "eulogia-tridents",
      { abilityId: "8A4E", source: eulogia },
      callout("tridents", { severity: "info", durationMs: 8000 }),
    ),
    onCast("destructive-bolt", { abilityId: "8CFD", source: eulogia }, responses.stack()),
    onCast("byregots-strike", { abilityId: "8A52", source: eulogia }, callout("byregotsStrike")),
    {
      id: "thousandfold-thrust",
      eventKind: "headMarker",
      match: { markerId: thrusts.keys, target: eulogia },
      postRun: ({ event }) => {
        const message = thrusts.get(event.markerId);
        return message === undefined ? {} : { alerts: [callout(message)] };
      },
    },
    onCast(
      "above-below-blue-safe",
      { abilityId: "8A5B", source: eulogia },
      callout("blueIsSafe", { severity: "info" }),
    ),
    onCast(
      "above-below-red-safe",
      { abilityId: "8A5C", source: eulogia },
      callout("redIsSafe", { severity: "info" }),
    ),
    onCast("eulogia-climbing-shot", { abilityId: "8D0B", source: eulogia }, responses.knockback()),
    onCast("eulogia-soaring-minuet", { abilityId: "8A69", source: eulogia }, responses.getBehind()),
    onCast(
      "eudaimon-eorzea",
      { abilityId: "8A2C", source: eulogia },
      responses.aoe({ durationMs: 18000 }),
    ),
  ],
} satisfies EncounterDefinition<State>);
