import { beforeEffectExpires } from "$src/content/api";
import type { EncounterDefinition } from "$src/content/authoring";
import { responses } from "$src/content/global/responses";
import { sameActor } from "$src/engine/actor-id";

// Reapplied effects retain the first accepted duration's suppression deadline.
export const encounter = {
  id: "dt-hunt-arch-aethereater",
  zoneId: ["4A3", "4A4", "4A5", "4A6", "4A7", "4A8"],
  rootActor: (event) => (event.kind === "StartsUsing" ? event.sourceId : undefined),
  triggers: [
    {
      id: "raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["9A57", "9A58", "9B9F", "9BA0"] },
      // Keep this warning silent and retain the host's duration and unstyled text.
      response: responses.aoe({ severity: undefined, durationMs: undefined, speechKey: undefined }),
    },
    {
      id: "heat",
      eventKind: "GainsEffect",
      match: { effectId: "102D" },
      condition: ({ event, world }) => sameActor(event.targetId, world.player.id),
      delayMs: beforeEffectExpires(3000),
      suppressMs: ({ event }) => event.durationMs,
      alert: { messageKey: "stop" },
    },
    {
      id: "cold",
      eventKind: "GainsEffect",
      match: { effectId: "102E" },
      condition: ({ event, world }) => sameActor(event.targetId, world.player.id),
      delayMs: beforeEffectExpires(3000),
      suppressMs: ({ event }) => event.durationMs,
      alert: { messageKey: "frozen", severity: "info" },
    },
  ],
} satisfies EncounterDefinition;
