import { type EncounterTriggers, callout, onCast, responses } from "$src/content/api";

import type { State } from "./state";
import { requestThrallPositions, safeThrallDirection } from "./thrall-position";

const source = "Shishio";
const swipe = { abilityId: ["83F0", "83F1"], source: "Devilish Thrall" } as const;
const thrallCenter = { x: -40, y: -300 };
export const shishio = [
  onCast("enkyo", { abilityId: "83F5", source }, responses.aoe()),
  onCast("splitting-cry", { abilityId: "83F6", source }, responses.tankBuster()),
  onCast("noble-pursuit", { abilityId: "83E6", source }, callout("betweenRingsOutsideLine")),
  onCast(
    "thunder-vortex",
    { abilityId: "83F4", source },
    callout("global.getUnder", { severity: "info" }),
  ),
  {
    id: "devilish-thrall-collect",
    eventKind: "StartsUsing",
    match: swipe,
    updateState: ({ state, event, world }) => {
      const actor = world.actor(event.sourceId).reference;
      if (actor === null || state.thralls.some(({ id }) => id === actor.id)) {
        return state;
      }
      return { ...state, thralls: [...state.thralls, actor] };
    },
  },
  {
    id: "devilish-thrall-safe-spot",
    eventKind: "StartsUsing",
    match: swipe,
    delayMs: 500,
    suppressMs: 1000,
    request: ({ state, world }) => requestThrallPositions(world, state.thralls),
    postRun: (context) => {
      const safe = safeThrallDirection(
        thrallCenter,
        context.world,
        context.state.thralls,
        context.query,
      );
      const state = { ...context.state, thralls: [] };
      if (safe === undefined) {
        return { state, diagnostic: "insufficientEvidence" };
      }
      return { state, alerts: [callout(`global.direction.${safe}`)] };
    },
  },
] satisfies EncounterTriggers<State>;
