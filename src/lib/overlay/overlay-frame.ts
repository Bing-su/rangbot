import type { iconSchema } from "$src/engine/icon";
import type { Instruction } from "$src/engine/instruction";
import type { z } from "zod";

import type { presentation } from "./overlay-presentation";
import type { surfaceOpacity } from "./surface-opacity";
import type { surfaceSize } from "./surface-size";
import type { TimelineOptions } from "./timeline-options";

type TimelineRow = {
  id?: string | undefined;
  transitionId?: string | undefined;
  displayGroup?: string | undefined;
  loopMember?: boolean | undefined;
  importance?: "low" | "high" | undefined;
  countdownLabel?: string | undefined;
  kind?:
    | "event"
    | "option"
    | "merge"
    | "loop"
    | "truncated"
    | "error"
    | "waiting"
    | "gap"
    | undefined;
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
  id?: string | undefined;
  confirmationKey?: string | undefined;
  label: string;
  actions: readonly TimelineRow[];
  omitted: number;
};

type TimelineChoice = { kind: "choice"; id: string; options: readonly TimelineOption[] };

interface OverlayFrame {
  timelineKey?: string | undefined;
  timelineOptions?: TimelineOptions | undefined;
  timelineStatus?:
    | {
        phase?: string | undefined;
        nowLabel: string;
        gapLabel: string;
        originMs: number | undefined;
        clockKey: string;
        synchronizationLabel: string;
        completed: Readonly<Record<string, { age: number; label: string }>>;
        signals: readonly TimelineSignal[];
      }
    | undefined;
  renderAtMs?: number | undefined;
  playback?: { sampledAtMs: number; positionMs: number; playing: boolean } | undefined;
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
  timelineDensity: z.infer<typeof presentation.timelineDensity>;
}

type TimelineSignal = {
  id: string;
  iteration?: number;
  label: string;
  icon:
    | "structure.choice"
    | "structure.selected"
    | "structure.merge"
    | "structure.loop"
    | "ui.clock";
  confirmedOption?: string;
  compactLabel?: string;
  persistent?: boolean;
};

function playbackAdvance(playback: OverlayFrame["playback"], now: number): number {
  return playback?.playing === true ? Math.max(0, now - playback.sampledAtMs) : 0;
}

function playbackOffset(frame: OverlayFrame, now: number): number {
  return (frame.timeOffsetMs ?? 0) + playbackAdvance(frame.playback, now);
}

function timelineEmpty(frame: OverlayFrame): boolean {
  return (
    frame.timelineVisible === false || (frame.timeline.length === 0 && frame.title === undefined)
  );
}

export { playbackAdvance, playbackOffset, timelineEmpty };
export type { OverlayFrame, TimelineChoice, TimelineOption, TimelineRow, TimelineSignal };
