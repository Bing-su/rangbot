import {
  type EncounterDefinition,
  type RelativeDirection,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

import { shishio } from "./shishio";
import { type State, initialState } from "./state";
import { yozakura } from "./yozakura";

const moko = "Moko the Restless";
const gorai = "Gorai the Uncaged";
const enenra = "Enenra";

const kasumiDirection = new Map<string, RelativeDirection>([
  ["248", "back"],
  ["249", "left"],
  ["24A", "front"],
  ["24B", "right"],
]);

const summonActions = ["84D5", "84D6", "84D7"] as const;
function summonWarning(summon: string | null, followsMelody: boolean) {
  switch (summon) {
    case "84D5":
      return followsMelody ? "getMiddle" : "avoidExpandingLines";
    case "84D6":
      return followsMelody ? "standOnRock" : "avoidExpandingRocks";
    case "84D7":
      return followsMelody ? "standOnRockAndLine" : "avoidExpandingRocksAndLines";
    case null:
    default:
      return undefined;
  }
}

export const encounter = defineEncounter({
  id: "ew-dungeon-mount-rokkon",
  zoneId: "471",
  initialState,
  triggers: [
    ...yozakura,
    onCast("kenki-release", { abilityId: "85AD", source: moko }, responses.aoe()),
    onCast("scarlet-auspice", { abilityId: "8598", source: moko }, callout("global.getOut")),
    onCast("azure-auspice", { abilityId: "859C", source: moko }, callout("global.getIn")),
    {
      id: "kasumi-round",
      eventKind: "StartsUsing",
      match: {
        abilityId: ["8587", "8588", "8589", "858A", "858B", "858C", "858D", "858E"],
        source: moko,
      },
      updateState: ({ state, event }) => ({
        ...state,
        kasumi: ["8587", "8588", "8589", "858A"].includes(event.abilityId) ? null : { first: null },
      }),
    },
    {
      id: "kasumi-giri",
      eventKind: "GainsEffect",
      match: { effectId: "B9A", count: ["248", "249", "24A", "24B"] },
      postRun: ({ state, event }) => {
        const direction = kasumiDirection.get(event.count);
        if (direction === undefined) {
          return {};
        }
        if (state.kasumi === null) {
          return { alerts: [callout("kasumiDirection", { values: { direction } })] };
        }
        if (state.kasumi.first === null) {
          return {
            state: { ...state, kasumi: { first: direction } },
            alerts: [callout("kasumiFirst", { severity: "info", values: { direction } })],
          };
        }
        return {
          state: { ...state, kasumi: null },
          alerts: [
            callout("kasumiCombo", {
              durationMs: 6000,
              values: { direction: state.kasumi.first, followup: direction },
            }),
          ],
        };
      },
    },
    onCast("unenlightenment", { abilityId: "8500", source: gorai }, responses.aoe()),
    onCast("fighting-spirits", { abilityId: "84F8", source: gorai }, responses.aoe()),
    onCast("biwa-breaker", { abilityId: "84FD", source: gorai }, responses.aoe()),
    onCast("torching-torment", { abilityId: "84FE", source: gorai }, responses.tankBuster()),
    {
      id: "gorai-summon",
      eventKind: "StartsUsing",
      match: { abilityId: summonActions, source: gorai },
      updateState: ({ state, event }) => ({ ...state, summon: event.abilityId }),
    },
    {
      id: "gorai-expanding-aoes",
      eventKind: "StartsUsing",
      match: { abilityId: ["84D8", "84D9"], source: gorai },
      postRun: ({ state, event }) => {
        const warning = summonWarning(state.summon, event.abilityId === "84D9");
        return {
          state: { ...state, summon: null },
          alerts: warning === undefined ? [] : [callout(warning)],
        };
      },
    },
    onCast("malformed-prayer", { abilityId: "84E1", source: gorai }, callout("standInAllTowers")),
    ...shishio,
    {
      id: "flagrant-combustion",
      eventKind: "StartsUsing",
      match: { abilityId: "8042", source: enenra },
      suppressMs: 5000,
      response: responses.aoe(),
    },
    onCast("smoke-rings", { abilityId: "8053", source: enenra }, callout("global.getOut")),
    onCast("clearing-smoke", { abilityId: "8052", source: enenra }, responses.knockback()),
    {
      id: "pipe-cleaner-tether",
      eventKind: "Tether",
      match: { id: "0011" },
      updateState: ({ state, event, world }) =>
        world.player.matches(event.sourceId) ? { ...state, piped: true } : state,
    },
    {
      id: "pipe-cleaner",
      eventKind: "StartsUsing",
      match: { abilityId: "8054", source: enenra },
      postRun: ({ state }) => ({
        state: { ...state, piped: false },
        alerts: state.piped ? [callout("earthshakerOnYou")] : [],
      }),
    },
    onCast("snuff", { abilityId: "8056", source: enenra }, responses.tankCleave()),
    {
      id: "uplift",
      eventKind: "ActionEffect",
      match: { abilityId: "8056", source: enenra },
      condition: isYou,
      response: responses.moveAway(),
    },
  ],
} satisfies EncounterDefinition<State>);
