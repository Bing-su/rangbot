import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

type State = { playerIsGhost: boolean; solidLinesNext: boolean };
const leonogg = "His Royal Headness Leonogg I";
const jack = "Jack-in-the-Pot";
const traumerei = "Träumerei";
const phantagenitrix = "Stray Phantagenitrix";
const info = { severity: "info" } as const;

function hasLineX(x: number | "" | undefined): x is number {
  // Ignore blank coordinates and zero placeholders for lines centered at x=148.
  return typeof x === "number" && x !== 0;
}

export const encounter = defineEncounter({
  id: "dt-dungeon-strayborough-deadwalk",
  zoneId: "4B4",
  initialState: (): State => ({ playerIsGhost: false, solidLinesNext: false }),
  triggers: [
    {
      id: "leonogg-malicious-mist",
      eventKind: "StartsUsing",
      match: { abilityId: "8EB1", source: leonogg },
      response: responses.aoe(),
    },
    {
      id: "falling-nightmare",
      eventKind: "ActionEffect",
      match: { abilityId: "8EAE", source: leonogg },
      alert: callout("avoidNightmares", info),
    },
    {
      id: "spirited-charge",
      eventKind: "StartsUsing",
      match: { abilityId: "8EF6", source: leonogg },
      alert: callout("avoidDolls", info),
    },
    {
      id: "evil-scheme",
      eventKind: "StartsUsing",
      match: { abilityId: "9B02", source: leonogg },
      alert: callout("avoidExaflares", info),
    },
    {
      id: "looming-nightmare",
      eventKind: "headMarker",
      match: { markerId: "00C5" },
      condition: isYou,
      alert: callout("chasingPuddles"),
    },
    {
      id: "last-drop",
      eventKind: "headMarker",
      match: { markerId: "00DA" },
      response: responses.tankBuster(),
    },
    {
      id: "sordid-steam",
      eventKind: "StartsUsing",
      match: { abilityId: "8F75", source: jack },
      response: responses.aoe(),
    },
    {
      id: "ghostly-guise-gained",
      eventKind: "GainsEffect",
      match: { effectId: "F6D" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, playerIsGhost: true }),
    },
    {
      id: "ghostly-guise-lost",
      eventKind: "LosesEffect",
      match: { effectId: "F6D" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, playerIsGhost: false }),
    },
    {
      id: "bitter-regret-middle",
      eventKind: "StartsUsing",
      match: { abilityId: "9113", source: traumerei },
      alert: callout("global.sides"),
    },
    {
      id: "bitter-regret-sides",
      eventKind: "StartsUsing",
      match: { abilityId: "9114", source: traumerei },
      alert: callout("getMiddle"),
    },
    {
      id: "ill-intent",
      eventKind: "StartsUsing",
      match: { abilityId: "9AB7", source: "Stray Geist" },
      condition: isYou,
      postRun: ({ state }) => ({
        alerts: [callout(state.playerIsGhost ? "stretchTether" : "ghostThenStretch")],
      }),
    },
    {
      id: "fleshbuster",
      eventKind: "StartsUsing",
      match: { abilityId: "911C", source: traumerei },
      postRun: ({ state }) => ({
        alerts: [state.playerIsGhost ? callout("stayGhost", info) : callout("becomeGhost")],
      }),
    },
    {
      id: "ghostduster",
      eventKind: "StartsUsing",
      match: { abilityId: "9119", source: traumerei },
      postRun: ({ state }) => ({
        alerts: [state.playerIsGhost ? callout("clearGhost") : callout("avoidGhostTiles", info)],
      }),
    },
    {
      id: "traumerei-malicious-mist",
      eventKind: "StartsUsing",
      match: { abilityId: "9130", source: traumerei },
      alert: callout("bleedAoe", info),
    },
    {
      id: "alternating-lines-next",
      eventKind: "ActionEffect",
      match: { abilityId: ["9119", "911C"], source: traumerei },
      updateState: ({ state }) => ({ ...state, solidLinesNext: false }),
    },
    {
      id: "solid-lines-next",
      eventKind: "ActionEffect",
      match: { abilityId: "910D", source: traumerei },
      updateState: ({ state }) => ({ ...state, solidLinesNext: true }),
    },
    {
      id: "alternating-lines",
      eventKind: "StartsUsing",
      match: { abilityId: "91DC", source: phantagenitrix },
      condition: ({ state }) => !state.solidLinesNext,
      suppressMs: 10000,
      alert: callout("dodgeLines", info),
    },
    {
      id: "solid-lines",
      eventKind: "StartsUsing",
      match: { abilityId: "91DC", source: phantagenitrix },
      condition: ({ state }) => state.solidLinesNext,
      suppressMs: ({ event }) => (hasLineX(event.x) ? 1000 : 0),
      postRun: ({ event }) => {
        if (!hasLineX(event.x)) {
          return { diagnostic: "insufficientEvidence" };
        }
        const safe = Math.round(event.x) > 149 ? "global.goLeft" : "global.goRight";
        return { alerts: [callout(safe, info)] };
      },
    },
    {
      id: "ghostcrusher",
      eventKind: "ActionEffect",
      match: { abilityId: "9118", source: traumerei },
      response: responses.stack(),
    },
  ],
} satisfies EncounterDefinition<State>);
