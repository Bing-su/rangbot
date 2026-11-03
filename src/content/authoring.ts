import type { sessionSchemas } from "$src/engine/session/session-schema";
import type { z } from "zod";

type SessionCue = z.input<typeof sessionSchemas.encounterSchema>["timelineTriggers"];
type CueAlert = Omit<
  NonNullable<SessionCue>[number],
  "beforeMs" | "elapsedValueKey" | "entryId" | "waitMs"
>;

export interface EncounterDefinition {
  readonly id: string;
  readonly zoneId: string;
  readonly triggers?: readonly {
    readonly id: string;
    readonly on: {
      readonly kind: "timelineCue";
      readonly eventId: string;
      readonly beforeMs?: number;
    };
    readonly alert: CueAlert;
  }[];
}
