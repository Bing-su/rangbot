import type { DrawingContext } from "./canvas-context";
import { overlayFont, overlayNumberFont } from "./overlay-font";
import type { OverlayFrame, TimelineRow } from "./overlay-frame";
import { type Choice, type ChoiceMetrics, prepareTimelineChoice } from "./timeline-choice-layout";
import { countdown } from "./timeline-countdown";
import { timelineOptions } from "./timeline-options";
import { isMarker } from "./timeline-order";
import { wrapText } from "./wrap-text";

type Entry = TimelineRow;

type ChoiceGeometry = {
  language: OverlayFrame["language"];
  decimals: NonNullable<OverlayFrame["timelineOptions"]>["decimals"];
  timeline: OverlayFrame["timeline"];
  hasIcons: boolean;
  metrics: ChoiceMetrics;
  groups: Map<string, Choice>;
  firstActionsHeight: number;
  stackedLabel: (entry: Entry) => string[] | undefined;
};

const choiceCache = new WeakMap<DrawingContext, ChoiceGeometry>();

const eventLabelStart = (entry: Entry, hasIcons: boolean): number =>
  12 + (hasIcons ? 23 : 0) + (entry.group === undefined ? 0 : 8);

const eventFontSize = (frame: OverlayFrame): number =>
  frame.timelineDensity === "compact" ? 13 : 14;

const hasCountdown = (entry: Entry): boolean =>
  entry.remainingMs !== undefined || entry.remaining !== "";

const timeColumnWidth = (context: DrawingContext, frame: OverlayFrame, entry: Entry): number => {
  if (!hasCountdown(entry)) {
    return 12;
  }
  // Relative lane offsets never tick. Reserve extra digits only for longer offsets.
  if (
    entry.countdownLabel === undefined &&
    entry.relative === true &&
    entry.remainingMs !== undefined &&
    entry.remainingMs < 99950
  ) {
    return 64;
  }
  if (
    entry.countdownLabel === undefined &&
    entry.remainingMs !== undefined &&
    entry.remainingMs < 999950
  ) {
    return 84;
  }
  const previous = context.font;
  context.font = `700 ${eventFontSize(frame)}px ${overlayNumberFont}`;
  const width = context.measureText(countdown(frame, entry)).width;
  context.font = previous;
  return Math.max(84, Math.ceil(width) + 20);
};

const stackedLineHeight = (frame: OverlayFrame): number => eventFontSize(frame) + 2;

type MeasuredLabel = { minimumWidth: number; lines?: string[] };

const measureChoiceText = (
  context: DrawingContext,
  frame: OverlayFrame,
  width: number,
  hasIcons: boolean,
  stride: number,
) => {
  const cache = new Map<string, MeasuredLabel>();
  const labelFont = `400 ${eventFontSize(frame)}px ${overlayFont}`;
  const measure = (entry: Entry): MeasuredLabel => {
    const marker = isMarker(entry);
    const left = eventLabelStart(entry, hasIcons);
    const padding = marker ? 46 : left + timeColumnWidth(context, frame, entry);
    const key = JSON.stringify([entry.label, marker, left, padding]);
    const cached = cache.get(key);
    if (cached !== undefined) {
      return cached;
    }
    context.font = marker ? `12px ${overlayFont}` : labelFont;
    const measured = { minimumWidth: Math.ceil(context.measureText(entry.label).width) + padding };
    // Keep the cross-snapshot cache bounded during long sessions.
    if (cache.size === 20_000) {
      cache.clear();
    }
    cache.set(key, measured);
    return measured;
  };
  const stackedLabel = (entry: Entry) => {
    const measured = measure(entry);
    if (measured.minimumWidth <= width) {
      return undefined;
    }
    if (measured.lines === undefined) {
      context.font = labelFont;
      measured.lines = wrapText(
        context,
        entry.label,
        width - eventLabelStart(entry, hasIcons) - 12,
      );
    }
    return measured.lines;
  };
  const minimumWidth = (entry: Entry) => measure(entry).minimumWidth;
  const metrics: ChoiceMetrics = {
    width,
    stride,
    minimumWidth,
    stackedHeight: (entry) => {
      const lines = stackedLabel(entry);
      return lines === undefined
        ? stride
        : 6 + stackedLineHeight(frame) * (lines.length + Number(hasCountdown(entry)));
    },
  };
  return { metrics, stackedLabel };
};

const measureChoices = (
  context: DrawingContext,
  frame: OverlayFrame,
  width: number,
  hasIcons: boolean,
): ChoiceGeometry => {
  const stride = frame.timelineDensity === "compact" ? 24 : 28;
  const previous = choiceCache.get(context);
  const decimals = (frame.timelineOptions ?? timelineOptions.defaults).decimals;
  const sameMeasurements =
    previous?.metrics.width === width &&
    previous.language === frame.language &&
    previous.decimals === decimals &&
    previous.metrics.stride === stride &&
    previous.hasIcons === hasIcons;
  if (sameMeasurements && previous.timeline === frame.timeline) {
    return previous;
  }
  const { metrics, stackedLabel } = sameMeasurements
    ? previous
    : measureChoiceText(context, frame, width, hasIcons, stride);
  const groups = new Map(
    frame.timeline
      .filter((item) => item.kind === "choice")
      .map(({ id, options }) => [id, prepareTimelineChoice(options, metrics)]),
  );
  const firstActionsHeight = [...groups.values()].reduce(
    (sum, group) => sum + group.firstActionsHeight,
    0,
  );
  const measured = {
    language: frame.language,
    decimals,
    timeline: frame.timeline,
    hasIcons,
    metrics,
    groups,
    firstActionsHeight,
    stackedLabel,
  };
  choiceCache.set(context, measured);
  return measured;
};

export { measureChoices, eventLabelStart, eventFontSize, timeColumnWidth, stackedLineHeight };
export type { ChoiceGeometry };
