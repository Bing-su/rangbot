import { type EncounterTriggers, callout, isYou, onCast } from "$src/content/api";

import type { ActionId } from "./actions";
import type { State } from "./state";

export function trashRules(idFor: ActionId, savage: boolean): EncounterTriggers<State> {
  const enrage = onCast(
    "islekeeper-ancient-quaga-enrage",
    { abilityId: "8C2F", source: "Aloalo Islekeeper" },
    callout("islekeeperAncientQuagaEnrage", { severity: "alarm" }),
  );
  return [
    {
      id: "kiwakin-lead-hook",
      eventKind: "StartsUsing",
      match: { abilityId: idFor("8C6E"), source: "Aloalo Kiwakin" },
      postRun: (context) => ({
        alerts: [
          isYou(context)
            ? callout("tripleBusterOnYou")
            : callout("tripleBusterOnPlayer", {
                severity: "info",
                values: { player: context.event.target || "???" },
              }),
        ],
      }),
    },
    onCast(
      "monk-hydroshot",
      { abilityId: idFor("8C65"), source: "Aloalo Monk" },
      callout("global.knockbackOnYou", { severity: "info" }),
      { condition: isYou },
    ),
    {
      id: "wood-golem-interrupt",
      eventKind: "StartsUsing",
      match: { abilityId: idFor("8C4C"), source: "Aloalo Wood Golem" },
      condition: ({ world }) => world.player.hasCapability("silence"),
      postRun: ({ event }) => ({
        alerts: [
          callout("global.interruptTarget", {
            severity: "alarm",
            values: { target: event.source },
          }),
        ],
      }),
    },
    {
      id: "wood-golem-tornado",
      eventKind: "StartsUsing",
      match: { abilityId: idFor("8C4D"), source: "Aloalo Wood Golem" },
      postRun: (context) => ({
        alerts: [
          isYou(context)
            ? callout("tornadoOnYou")
            : callout("global.awayFromPlayer", {
                severity: "info",
                values: { player: context.event.target || "???" },
              }),
        ],
      }),
    },
    {
      id: "tornado-bind",
      eventKind: "GainsEffect",
      match: { effectId: "EC0" },
      condition: ({ world }) => world.player.hasCapability("cleanse"),
      postRun: ({ event }) => ({
        alerts: [
          callout("global.esunaPlayer", {
            severity: "info",
            values: { player: event.target || "???" },
          }),
        ],
      }),
    },
    ...(savage ? [] : [enrage]),
  ];
}
