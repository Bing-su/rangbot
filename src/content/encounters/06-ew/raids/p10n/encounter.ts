import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const source = "Pandæmonium";
type State = { silkspitOnSelf: boolean };

export const encounter = defineEncounter({
  id: "ew-raid-p10n",
  zoneId: "47D",
  initialState: (): State => ({ silkspitOnSelf: false }),
  triggers: [
    {
      id: "silkspit-collect",
      eventKind: "headMarker",
      match: { markerId: "01CE" },
      condition: isYou,
      updateState: () => ({ silkspitOnSelf: true }),
    },
    {
      id: "silkspit",
      eventKind: "headMarker",
      match: { markerId: "01CE" },
      delayMs: 500,
      suppressMs: 500,
      postRun: ({ state }) => ({
        state: { silkspitOnSelf: false },
        alerts: [
          state.silkspitOnSelf
            ? callout("silkspitSpread")
            : callout("avoidMarkedPlayers", { severity: "info" }),
        ],
      }),
    },
    {
      id: "pandaemoniac-pillars",
      eventKind: "StartsUsing",
      match: { abilityId: "825D", source },
      alert: callout("global.getTowers", { severity: "info", durationMs: 5000 }),
    },
    {
      id: "imprisonment",
      eventKind: "StartsUsing",
      match: { abilityId: "8262", source },
      suppressMs: 1000,
      alert: callout("avoidJails", { severity: "info" }),
    },
    {
      id: "cannonspawn",
      eventKind: "StartsUsing",
      match: { abilityId: "8264", source },
      suppressMs: 1000,
      alert: callout("underJails", { severity: "info" }),
    },
    {
      id: "ultima",
      eventKind: "StartsUsing",
      match: { abilityId: "827B", source },
      alert: callout("global.bleedAoe", { severity: "info" }),
    },
    {
      id: "pandaemoniac-meltdown",
      eventKind: "ActionEffect",
      match: { abilityId: "87A2", source, targetIndex: 0 },
      response: responses.stack(),
    },
    onCast("soul-grasp", { abilityId: "8278", source }, responses.sharedTankBuster()),
    {
      id: "pandaemoniac-ray",
      eventKind: "StartsUsing",
      match: { abilityId: ["8265", "8267"], source },
      postRun: ({ event }) => ({
        alerts: [
          callout(event.abilityId === "8265" ? "getRightAndEast" : "getLeftAndWest", {
            severity: "info",
          }),
        ],
      }),
    },
    {
      id: "touchdown",
      eventKind: "StartsUsing",
      match: { abilityId: "8268", source },
      alert: callout("sidePlatforms"),
    },
    onCast("harrowing-hell", { abilityId: "826A", source }, responses.bigAoe()),
    onCast("harrowing-knockback", { abilityId: "826F", source }, responses.knockback()),
    {
      id: "wicked-step",
      eventKind: "StartsUsing",
      match: { abilityId: "8272", source },
      postRun: ({ world }) => {
        const role = world.player.role();
        if (role === "tank") {
          return { alerts: [callout("soakTower")] };
        }
        const message = role === undefined ? "watchTowers" : "avoidTowers";
        return { alerts: [callout(message, { severity: "info" })] };
      },
    },
  ],
} satisfies EncounterDefinition<State>);
