import type { iconSchema } from "$src/engine/icon";
import type { instructionSchema as instruction } from "$src/engine/instruction";
import type { z } from "zod";

import type { presentation } from "./overlay-presentation";
import type { surfaceOpacity } from "./surface-opacity";
import type { surfaceSize } from "./surface-size";

interface OverlayFrame {
  surfaceOpacity: {
    timeline: z.infer<typeof surfaceOpacity.schema>;
    alerts: z.infer<typeof surfaceOpacity.schema>;
  };
  positioning?: boolean | undefined;
  surfaceSizes: {
    timeline: z.infer<typeof surfaceSize.schema>;
    alerts: z.infer<typeof surfaceSize.schema>;
  };
  timelineVisible?: boolean | undefined;
  title?: string | undefined;
  elapsedMs?: number | undefined;
  language?: string | undefined;
  timeOffsetMs?: number | undefined;
  maximumHeight?: number | undefined;
  alerts: readonly {
    remainingMs?: number | undefined;
    countdownRemainingMs?: number | undefined;
    icon?: z.infer<typeof iconSchema> | undefined;
    instruction: z.infer<typeof instruction> | undefined;
    severity?: "info" | "alert" | "alarm" | undefined;
    text: string;
  }[];
  northLabel: string;
  overflowLabel: (count: number) => string;
  scale: number;
  style: z.infer<typeof presentation.style>;
  timeline: readonly {
    kind?: "event" | "choice" | "merge" | "loop" | "truncated" | "error" | "waiting" | undefined;
    relative?: boolean | undefined;
    group?: string | undefined;
    choiceId?: string | undefined;
    originBasis?: "observed" | "scheduled" | "unknown" | undefined;
    route?: "common" | "selected" | "unresolved" | undefined;
    icon?: z.infer<typeof iconSchema> | undefined;
    active?: boolean | undefined;
    durationMs?: number | undefined;
    label: string;
    remaining: string;
    remainingMs?: number | undefined;
  }[];
  timelineDensity: "comfortable" | "compact";
}

export type { OverlayFrame };
