import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

type State = { seenFirstRush: boolean };

const commander = "Vanguard Commander R8";
const sentry = "Vanguard Sentry R8";
const protector = "Protector";
const zander = "Zander the Snakeskinner";

export const encounter = defineEncounter({
  id: "dt-dungeon-vanguard",
  zoneId: "4AE",
  initialState: (): State => ({ seenFirstRush: false }),
  triggers: [
    {
      id: "commander-electrowave",
      eventKind: "StartsUsing",
      match: { abilityId: "8EDB", source: commander },
      response: responses.aoe(),
    },
    {
      id: "enhanced-mobility-corners",
      eventKind: "StartsUsing",
      match: { abilityId: ["8ECF", "98E5"], source: commander },
      alert: callout("outsideCorners", { severity: "info", durationMs: 11000 }),
    },
    {
      id: "enhanced-mobility-inside",
      eventKind: "StartsUsing",
      match: { abilityId: ["8ED0", "98E4"], source: commander },
      alert: callout("goInside", { severity: "info", durationMs: 11000 }),
    },
    {
      id: "rush",
      eventKind: "StartsUsing",
      match: { abilityId: "8ED9", source: sentry },
      suppressMs: 1000,
      postRun: ({ state }) => ({
        state: { seenFirstRush: true },
        alerts: [
          callout(state.seenFirstRush ? "spreadAndDodgeGrid" : "dodgeNorthSouth", {
            durationMs: 6000,
          }),
        ],
      }),
    },
    {
      id: "protector-electrowave",
      eventKind: "StartsUsing",
      match: { abilityId: "9129", source: protector },
      response: responses.aoe(),
    },
    {
      id: "rapid-thunder",
      eventKind: "StartsUsing",
      match: { abilityId: "912A", source: protector },
      response: responses.tankBuster(),
    },
    {
      id: "acceleration-bomb",
      eventKind: "GainsEffect",
      match: { effectId: "EDA" },
      condition: isYou,
      delayMs: ({ event }) => Math.max(0, event.durationMs - 5000),
      response: responses.stopMoving({ countdownMs: 5000, durationMs: 5000 }),
    },
    {
      id: "tracking-bolt",
      eventKind: "StartsUsing",
      match: { abilityId: "91E4", source: protector },
      response: responses.spread(),
    },
    {
      id: "heavy-blast-cannon",
      eventKind: "StartsUsing",
      match: { abilityId: "91E1", source: protector },
      response: responses.stack(),
    },
    {
      id: "zander-raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["8EF2", "8EF4"], source: zander },
      response: responses.aoe(),
    },
    {
      id: "zander-buster",
      eventKind: "StartsUsing",
      match: { abilityId: ["8EF3", "8EF5"], source: zander },
      response: responses.tankBuster(),
    },
    {
      id: "soulbane-shock",
      eventKind: "StartsUsing",
      match: { abilityId: "9422", source: zander },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "foreguard",
      eventKind: "StartsUsing",
      match: { abilityId: "8EED", source: zander },
      response: responses.getBehind(),
    },
    {
      id: "rearguard",
      eventKind: "StartsUsing",
      match: { abilityId: "8EEE", source: zander },
      alert: callout("goFront"),
    },
  ],
} satisfies EncounterDefinition<State>);
