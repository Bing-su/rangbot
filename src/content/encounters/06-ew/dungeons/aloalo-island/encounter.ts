import {
  type EncounterDefinition,
  actionExecutionKey,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

import { lala } from "./lala";
import { type State, initialState } from "./state";

const quaqua = "Quaqua";
const ketuduke = "Ketuduke";
const statice = "Statice";
const loquloqui = "Loquloqui";
const armaments = ["awayFromOrbs", "underOrbs", "underDonutAwayFromAxe"] as const;

export const encounter = defineEncounter({
  id: "ew-dungeon-aloalo-island",
  zoneId: "498",
  initialState,
  triggers: [
    onCast("soundwave", { abilityId: "8869", source: "Aloalo Ahool" }, responses.aoe()),
    onCast("made-magic", { abilityId: "8B94", source: quaqua }, responses.aoe()),
    {
      id: "arcane-armaments",
      eventKind: "StartsUsing",
      match: { abilityId: "8B88", source: quaqua },
      postRun: ({ state }) => ({
        state: { ...state, armaments: state.armaments + 1 },
        alerts: [
          callout(armaments[state.armaments] ?? "underDonutAwayFromAxe", { severity: "info" }),
        ],
      }),
    },
    onCast(
      "armaments-knockback",
      { abilityId: "8B8C", source: quaqua },
      callout("threeKnockbacks", { severity: "info" }),
    ),
    onCast(
      "armaments-rout",
      { abilityId: "8B90", source: quaqua },
      callout("fourCharges", { severity: "info" }),
    ),
    onCast(
      "water-spear",
      { abilityId: "8B9F", source: quaqua },
      callout("awayFromSpears", { severity: "info" }),
    ),
    onCast(
      "poison-spear",
      { abilityId: "8BA3", source: quaqua },
      callout("spreadingSpearPuddles", { severity: "info" }),
    ),
    onCast("violet-storm", { abilityId: "8B95", source: quaqua }, responses.getBehind()),
    {
      id: "arcane-intervention",
      eventKind: "StartsUsing",
      match: { abilityId: "8BAE", source: quaqua },
      suppressMs: 1000,
      alert: callout("lookAwayFromRings", { severity: "info" }),
    },
    {
      id: "tidal-roar",
      eventKind: "StartsUsing",
      match: { abilityId: "8AA5", source: ketuduke },
      updateState: ({ state }) => ({ ...state, ketudukeActive: true }),
      response: responses.aoe(),
    },
    onCast(
      "encroaching-twintides",
      { abilityId: "8A9F", source: ketuduke },
      callout("inThenOut", { severity: "info", speechKey: "global.inThenOutSpeech" }),
    ),
    onCast(
      "receding-twintides",
      { abilityId: "8A9D", source: ketuduke },
      callout("outThenIn", { severity: "info", speechKey: "global.outThenInSpeech" }),
    ),
    onCast(
      "fluke-typhoon",
      { abilityId: "8A84", source: ketuduke },
      callout("bubblesTwoTiles", { severity: "info" }),
    ),
    {
      id: "water-three",
      eventKind: "Tether",
      match: { id: "0001", source: "Summoned Apa" },
      condition: isYou,
      alert: callout("stretchTether", { severity: "info" }),
    },
    onCast("tidal-wave", { abilityId: "8D12", source: ketuduke }, callout("knockbackThenBubble")),
    {
      id: "zaratan",
      eventKind: "AddedCombatant",
      match: { npcNameId: "12539", npcBaseId: "16538" },
      condition: ({ state }) => state.ketudukeActive,
      suppressMs: 5000,
      delayMs: 16000,
      alert: callout("behindNonBubbledZaratan"),
    },
    {
      id: "ogrebon",
      eventKind: "AddedCombatant",
      match: { npcNameId: "12540" },
      condition: ({ state }) => state.ketudukeActive,
      suppressMs: 5000,
      delayMs: 18000,
      alert: callout("getInBubble"),
    },
    onCast("hydroblast", { abilityId: "8AA3", source: ketuduke }, responses.tankBuster()),
    ...lala,
    onCast("beguiling-glitter", { abilityId: "892F", source: statice }, responses.knockback()),
    {
      id: "trick-reload",
      eventKind: "StartsUsing",
      match: { abilityId: "892A", source: statice },
      updateState: ({ state }) => ({ ...state, reload: { actions: [], failed: [] } }),
    },
    {
      id: "load-bullet",
      eventKind: "ActionEffect",
      match: { abilityId: ["8925", "8926"], source: statice },
      updateState: ({ state, event }) => {
        const reload = state.reload;
        const action = actionExecutionKey(event);
        if (reload === null || reload.actions.includes(action)) {
          return state;
        }
        const actions = [...reload.actions, action];
        const failed =
          event.abilityId === "8926" ? [...reload.failed, actions.length] : reload.failed;
        return { ...state, reload: { actions, failed } };
      },
    },
    {
      id: "trigger-happy",
      eventKind: "StartsUsing",
      match: { abilityId: "892B", source: statice },
      postRun: ({ state }) => {
        const reload = state.reload;
        const warning =
          reload?.actions.length === 6 && reload.failed.length === 2
            ? callout("safeChambers", {
                severity: "info",
                values: { safe: reload.failed.join(", ") },
              })
            : callout("watchChambers", { severity: "info" });
        return { state: { ...state, reload: null }, alerts: [warning] };
      },
    },
    onCast("aero-four", { abilityId: "8929", source: statice }, responses.aoe()),
    onCast("trickshot", { abilityId: "8928", source: statice }, responses.tankBuster()),
    onCast(
      "fair-flight",
      { abilityId: "8946", source: statice },
      callout("standOnCushion", { severity: "info" }),
    ),
    onCast("long-lost-light", { abilityId: "87BC", source: loquloqui }, responses.aoe()),
    onCast(
      "o-life-flourish",
      { abilityId: "87C4", source: loquloqui },
      callout("glowingAddsExpand", { severity: "info", durationMs: 10000 }),
    ),
    onCast("protective-will", { abilityId: "87BE", source: loquloqui }, responses.tankBuster()),
    onCast(
      "o-petals-unfurl",
      { abilityId: "87C5", source: loquloqui },
      callout("awayFromTetherEnds", { severity: "info", durationMs: 10000 }),
    ),
    onCast("land-wave", { abilityId: "87BD", source: loquloqui }, responses.getBehind()),
    onCast(
      "o-isle-bloom",
      { abilityId: "87C7", source: loquloqui },
      callout("afterLastBloom", { severity: "info", durationMs: 10000 }),
    ),
    onCast(
      "sanctuary",
      { abilityId: "87CA", source: loquloqui },
      callout("global.getOut", { durationMs: 4500 }),
    ),
    onCast(
      "stirring-of-spirits",
      { abilityId: "87CB", source: loquloqui },
      callout("fiveKnockbacks", { durationMs: 10000 }),
    ),
  ],
} satisfies EncounterDefinition<State>);
