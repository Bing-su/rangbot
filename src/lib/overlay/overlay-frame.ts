import type { iconSchema } from "$src/engine/icon";
import type { Instruction } from "$src/engine/instruction";
import type { z } from "zod";

import type { presentation } from "./overlay-presentation";
import type { surfaceOpacity } from "./surface-opacity";
import type { surfaceSize } from "./surface-size";

type TimelineRow = {
  kind?: "event" | "option" | "merge" | "loop" | "truncated" | "error" | "waiting" | undefined;
  relative?: boolean | undefined;
  group?: string | undefined;
  originBasis?: "observed" | "scheduled" | "unknown" | undefined;
  route?: "common" | "selected" | "unresolved" | undefined;
  icon?: z.infer<typeof iconSchema> | undefined;
  active?: boolean | undefined;
  durationMs?: number | undefined;
  label: string;
  remaining: string;
  remainingMs?: number | undefined;
};

type TimelineOption = {
  label: string;
  actions: readonly TimelineRow[];
  omitted: number;
};

type TimelineChoice = { kind: "choice"; id: string; options: readonly TimelineOption[] };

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
    actionKey?: string | undefined;
    issuedAtMs?: number | undefined;
    remainingMs?: number | undefined;
    countdownRemainingMs?: number | undefined;
    icon?: z.infer<typeof iconSchema> | undefined;
    instruction: Instruction | undefined;
    severity?: "info" | "alert" | "alarm" | undefined;
    text: string;
  }[];
  scale: number;
  style: z.infer<typeof presentation.style>;
  timeline: readonly (TimelineRow | TimelineChoice)[];
  timelineDensity: "comfortable" | "compact";
}

export type { OverlayFrame, TimelineChoice, TimelineOption, TimelineRow };
