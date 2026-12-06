import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  hasCoordinate,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

import { type State, doomedStars, fatalismTether, interstellar } from "./positions";

const source = "The Endsinger";

export const encounter = defineEncounter({
  id: "ew-trial-endsinger",
  zoneId: "3E5",
  initialState: (): State => ({ phase: "unknown", stars: {} }),
  triggers: [
    doomedStars,
    {
      id: "elegeia",
      eventKind: "StartsUsing",
      match: { abilityId: ["662C", "6682"], source },
      updateState: ({ state }) =>
        state.phase === "unknown" ? { ...state, phase: "opening" } : state,
      response: responses.aoe(),
    },
    fatalismTether,
    onCast("galaxias", { abilityId: "6C69", source }, responses.knockback()),
    onCast("elenchos-middle", { abilityId: "6644", source }, callout("global.sides")),
    onCast("elenchos-sides", { abilityId: "6642", source }, callout("goMiddle")),
    onCast("deaths-embrace", { abilityId: "6649", source }, responses.spread()),
    {
      id: "deaths-embrace-feathers",
      eventKind: "ActionEffect",
      match: { abilityId: "6649", source },
      suppressMs: 1000,
      response: responses.moveAway(),
    },
    onCast(
      "deaths-aporrhoia",
      { abilityId: "663D", source },
      callout("avoidLasers", { severity: "info" }),
    ),
    onCast("hubris", { abilityId: "6652", source }, responses.tankCleave()),
    {
      id: "epigonoi",
      eventKind: "StartsUsing",
      match: { abilityId: "6646", source },
      condition: ({ event: { x, y } }) =>
        hasCoordinate(x) && hasCoordinate(y) && (x !== 100 || y !== 100),
      suppressMs: 3000,
      postRun: ({ event }) => ({
        alerts: [
          callout(event.x === 100 || event.y === 100 ? "intercardinalEdge" : "cardinalEdge", {
            severity: "info",
          }),
        ],
      }),
    },
    interstellar,
    {
      id: "leave-opening",
      eventKind: "StartsUsing",
      match: { abilityId: "6B58", source },
      updateState: ({ state }) => ({ ...state, phase: "later" }),
    },
    {
      id: "confirm-later-stage",
      eventKind: "ActionEffect",
      match: { abilityId: ["6B58", "6B5B"], source },
      updateState: ({ state }) => ({ ...state, phase: "later" }),
    },
    {
      id: "nemesis",
      eventKind: "StartsUsing",
      match: { abilityId: "664E", source },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "ultimate-fate",
      eventKind: "StartsUsing",
      match: { abilityId: "6B59", source },
      condition: ({ world }) => world.player.isRole("tank") || world.player.isJob("BLU"),
      alert: callout("tankLimitBreak", { severity: "alarm" }),
    },
  ],
} satisfies EncounterDefinition<State>);
