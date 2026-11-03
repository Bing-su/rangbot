import type { instructionSchema as instruction } from "$src/engine/instruction";
import type { z } from "zod";

import type { presentation } from "./overlay-presentation";

interface OverlayFrame {
  alerts: readonly {
    instruction: z.infer<typeof instruction> | undefined;
    severity?: "info" | "alert" | "alarm" | undefined;
    text: string;
  }[];
  northLabel: string;
  overflowLabel: (count: number) => string;
  scale: number;
  style: z.infer<typeof presentation.style>;
  timeline: readonly {
    label: string;
    progress?: number | undefined;
    remaining: string;
    remainingMs?: number | undefined;
  }[];
  timelineDensity: "comfortable" | "compact";
}

export type { OverlayFrame };
