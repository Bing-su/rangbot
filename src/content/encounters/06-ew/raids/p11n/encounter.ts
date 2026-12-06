import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";
import {
  type TankMarkerBatch,
  collectTankMarkers,
} from "$src/content/encounters/06-ew/raids/tank-cleave-markers";

const source = "Themis";
const dikeTiming = { collectMs: 500, suppressMs: 10000 };
type State = { dike: TankMarkerBatch | null };
const castCallouts = [
  { abilityId: "81E2", id: "eunomia", message: "global.bleedAoe", severity: "info" },
  { abilityId: "81B4", id: "divisive-in", message: "lineThenIn", severity: "info" },
  { abilityId: "81B3", id: "divisive-out", message: "lineThenOut", severity: "info" },
  { abilityId: "8725", id: "dineis", message: "baitPuddles", severity: "alert" },
  { abilityId: "81FB", id: "dismissal-in", message: "knockbackThenIn", severity: "info" },
  { abilityId: "81FA", id: "dismissal-out", message: "knockbackStayOut", severity: "info" },
] as const;

export const encounter = defineEncounter({
  id: "ew-raid-p11n",
  zoneId: "47F",
  initialState: (): State => ({ dike: null }),
  triggers: [
    ...castCallouts.map(({ id, abilityId, message, severity }) =>
      onCast(id, { abilityId, source }, callout(message, { severity })),
    ),
    {
      id: "discord",
      eventKind: "GainsEffect",
      match: { effectId: ["DE3", "DE4"] },
      condition: isYou,
      postRun: ({ event }) => ({
        alerts: [callout(event.effectId === "DE4" ? "lightPuddle" : "darkPuddle")],
      }),
    },
    {
      id: "dike-collect",
      eventKind: "headMarker",
      match: { markerId: "00DA" },
      updateState: (context) => ({
        dike: collectTankMarkers(context.state.dike, context.nowMs, isYou(context), dikeTiming),
      }),
    },
    {
      id: "dike",
      eventKind: "headMarker",
      match: { markerId: "00DA" },
      delayMs: dikeTiming.collectMs,
      suppressMs: dikeTiming.suppressMs,
      postRun: ({ state }) => ({
        alerts: [
          callout(state.dike?.onSelf === true ? "global.tankBusterOnYou" : "tankBusters", {
            severity: "info",
          }),
        ],
      }),
    },
    {
      id: "upheld-dynamo",
      eventKind: "headMarker",
      match: { markerId: "01CF" },
      postRun: ({ event, world }) => ({
        alerts: [
          isYou({ event, world })
            ? callout("cleaveStayIn", { severity: "info" })
            : callout("cleaveThenIn", { severity: "info", values: { target: event.target } }),
        ],
      }),
    },
    {
      id: "upheld-chariot",
      eventKind: "headMarker",
      match: { markerId: "013E" },
      postRun: ({ event }) => ({
        alerts: [callout("stackThenOut", { severity: "info", values: { target: event.target } })],
      }),
    },
    {
      id: "styx",
      eventKind: "headMarker",
      match: { markerId: "0131" },
      response: responses.stack(),
    },
    {
      id: "blinding-light",
      eventKind: "headMarker",
      match: { markerId: "01D2" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "divisive-double",
      eventKind: "StartsUsing",
      match: { abilityId: "81D7", source: "Illusory Themis" },
      alert: callout("lineThenInOnDark", { severity: "info" }),
    },
  ],
} satisfies EncounterDefinition<State>);
