import type { iconSchema } from "$src/engine/icon";
import type { z } from "zod";

import { type DrawingCanvas, type DrawingContext, canvasContext } from "./canvas-context";
import type { OverlayFrame, TimelineRow } from "./overlay-frame";
import type { IconLoader } from "./overlay-icons";
import { presentation } from "./overlay-presentation";
import { paintContent } from "./paint-content";
import {
  choiceHeaderHeight,
  prepareTimelineChoice,
  timelineChoiceLayout,
} from "./timeline-choice-layout";
import type { Row } from "./timeline-choice-layout";
import { wrapText } from "./wrap-text";

type Entry = TimelineRow;
type Item = OverlayFrame["timeline"][number];
type Choice = ReturnType<typeof prepareTimelineChoice>;
type ChoiceMetrics = Parameters<typeof prepareTimelineChoice>[1];
type ChoiceGeometry = {
  timeline: OverlayFrame["timeline"];
  hasIcons: boolean;
  metrics: ChoiceMetrics;
  groups: Map<string, Choice>;
  firstActionsHeight: number;
  stackedLabel: (entry: Entry) => string[] | undefined;
};
type Layout = {
  rows: Row[];
  top: number;
  ordinal: number;
  hidden: number;
  priorityHeight: number;
  choiceHeight: number;
  contentLimit: number;
};
type PaintedRow = Row & { icon: HTMLImageElement | undefined; failed: boolean };
type Paint = {
  context: DrawingContext;
  frame: OverlayFrame;
  foreground: string;
  muted: string;
  width: number;
  stackedLabel?: ((entry: Entry) => string[] | undefined) | undefined;
};
const imminentMs = 10_000;
const choiceCache = new WeakMap<DrawingContext, ChoiceGeometry>();
const formats = new Map<string, Intl.NumberFormat>(),
  numberFormat = (language: string) => {
    let format = formats.get(language);
    if (format === undefined) {
      format = new Intl.NumberFormat(language, {
        minimumFractionDigits: 1,
        maximumFractionDigits: 1,
      });
      formats.set(language, format);
    }
    return format;
  },
  markerIcons = {
    option: "structure.choice",
    merge: "structure.merge",
    loop: "structure.loop",
    truncated: undefined,
    error: undefined,
    waiting: undefined,
  } as const,
  isMarker = (entry: Entry) => entry.kind !== undefined && entry.kind !== "event",
  isConfirmed = (entry: Entry) =>
    !isMarker(entry) && entry.relative !== true && entry.route !== "unresolved",
  remainingTime = ({ remainingMs, relative }: Entry, offset: number) => {
    if (remainingMs === undefined || relative === true) {
      return remainingMs;
    }
    return Math.max(0, remainingMs - offset);
  },
  isImminent = (entry: Entry, offset: number) =>
    (remainingTime(entry, offset) ?? Infinity) <= imminentMs,
  rowHeight = (entry: Entry, ordinal: number, stride: number) => {
    if (isMarker(entry)) {
      return 22;
    }
    return stride + (entry.relative !== true && ordinal < 2 ? 4 : 0);
  },
  advanceImminent = (entries: Item[], offset: number) => {
    const firstChoice = entries.findIndex((entry) => entry.kind === "choice");
    if (firstChoice === -1) {
      return entries;
    }
    const next = entries.findIndex((entry) => entry.kind !== "choice" && isConfirmed(entry));
    const nextEntry = entries[next];
    if (
      next <= firstChoice ||
      nextEntry === undefined ||
      nextEntry.kind === "choice" ||
      !isImminent(nextEntry, offset)
    ) {
      return entries;
    }
    const intervening = entries.slice(firstChoice, next);
    if (
      intervening.some(
        (entry) => entry.kind !== "choice" && isMarker(entry) && entry.relative !== true,
      )
    ) {
      return entries;
    }
    return [
      ...entries.slice(0, firstChoice),
      ...entries.slice(next, next + 1),
      ...intervening,
      ...entries.slice(next + 1),
    ];
  },
  orderedEntries = (timeline: readonly Item[], offset: number) => {
    const active = timeline.filter(
      (entry): entry is Entry => entry.kind !== "choice" && entry.active === true,
    );
    // Sort a filtered copy so the engine projection stays immutable.
    active.sort(
      (left, right) =>
        (left.remainingMs ?? 0) -
        (left.durationMs ?? 0) -
        ((right.remainingMs ?? 0) - (right.durationMs ?? 0)),
    );
    const pending = timeline.filter((entry) => entry.kind === "choice" || entry.active !== true);
    const standaloneOffset = (entry: Item) =>
      entry.kind !== "choice" && entry.relative === true && entry.group === undefined;
    return [
      ...active,
      ...advanceImminent(
        pending.filter((entry) => !standaloneOffset(entry)),
        offset,
      ),
      ...pending.filter(standaloneOffset),
    ];
  },
  priorityEntries = (entries: readonly Item[], offset: number) => {
    const active = entries.filter(
      (entry): entry is Entry => entry.kind !== "choice" && entry.active === true,
    );
    const imminent = entries.filter(
      (entry): entry is Entry =>
        entry.kind !== "choice" &&
        entry.active !== true &&
        isConfirmed(entry) &&
        isImminent(entry, offset),
    );
    imminent.sort(
      (left, right) => (left.remainingMs ?? Infinity) - (right.remainingMs ?? Infinity),
    );
    const nextChoice = entries.findIndex((entry) => entry.kind === "choice");
    const firstSelected = entries
      .slice(0, nextChoice === -1 ? entries.length : nextChoice)
      .find(
        (entry): entry is Entry =>
          entry.kind !== "choice" && entry.route === "selected" && entry.active !== true,
      );
    if (firstSelected !== undefined && !imminent.includes(firstSelected)) {
      imminent.push(firstSelected);
    }
    return [...active, ...imminent];
  },
  priorityRowHeight = (entry: Entry, ordinal: number, stride: number) =>
    rowHeight(entry, ordinal, stride) + (entry.group === undefined ? 0 : 6),
  reservePriorityRows = (entries: readonly Entry[], stride: number, available: number) => {
    const reservations = new Map<Entry, number>();
    let height = 0;
    let shown = 0;
    for (const entry of entries) {
      const required = priorityRowHeight(entry, shown, stride);
      if (height + required > available) {
        reservations.set(entry, 0);
        continue;
      }
      reservations.set(entry, required);
      height += required;
      shown += 1;
    }
    return { reservations, height };
  },
  beginLayout = (
    hasTitle: boolean,
    top: number,
    limit: number,
    priorityHeight: number,
    choiceHeight: number,
  ): Layout => {
    const freeAfterPriority = limit - top - priorityHeight;
    // A titled timeline can show its omission count in the header if the last row is needed.
    const overflowHeight =
      !hasTitle && choiceHeight > freeAfterPriority && freeAfterPriority >= choiceHeaderHeight
        ? choiceHeaderHeight
        : 0;
    return {
      rows: [],
      top,
      ordinal: 0,
      hidden: 0,
      priorityHeight,
      choiceHeight,
      contentLimit: limit - overflowHeight,
    };
  },
  appendChoice = (layout: Layout, group: Choice, metrics: ChoiceMetrics) => {
    layout.choiceHeight -= group.firstActionsHeight;
    const space = Math.max(0, layout.contentLimit - layout.top - layout.priorityHeight);
    // Spend spare height on deeper rows only once later groups have their first actions.
    const available = Math.max(
      space - layout.choiceHeight,
      Math.min(space, group.firstActionsHeight),
    );
    const choice = timelineChoiceLayout(group, layout.top, available, metrics);
    layout.rows.push(...choice.rows);
    layout.top = choice.bottom;
    layout.hidden += choice.hidden;
  },
  appendEntry = (layout: Layout, entry: Entry, stride: number, priority: number | undefined) => {
    if (priority === 0) {
      return;
    }
    const { rows, ordinal, contentLimit } = layout;
    const height =
      priority === undefined
        ? rowHeight(entry, ordinal, stride)
        : priority - (entry.group === undefined ? 0 : 6);
    const gap = entry.group !== undefined && entry.group !== rows.at(-1)?.entry.group ? 6 : 0;
    const top = layout.top + gap;
    layout.priorityHeight -= priority ?? 0;
    const rowLimit =
      contentLimit - layout.priorityHeight - (priority === undefined ? layout.choiceHeight : 0);
    if (top + height > rowLimit) {
      return;
    }
    rows.push({ entry, top, height, ordinal });
    layout.top = top + height;
    if (!isMarker(entry) && entry.relative !== true) {
      layout.ordinal += 1;
    }
  },
  finishLayout = ({ rows, hidden, top, ordinal }: Layout, limit: number) => {
    if (hidden === 0) {
      return { rows };
    }
    const missingPaths = `… (+${hidden})`;
    if (top + choiceHeaderHeight <= limit) {
      rows.push({
        entry: { kind: "truncated", label: missingPaths, remaining: "" },
        top,
        height: choiceHeaderHeight,
        ordinal,
      });
      return { rows };
    }
    return { rows, missingPaths };
  },
  visibleRows = (
    frame: OverlayFrame,
    maximumHeight: number,
    { metrics, groups, firstActionsHeight }: ChoiceGeometry,
  ) => {
    const { stride } = metrics,
      offset = frame.timeOffsetMs ?? 0,
      entries = orderedEntries(frame.timeline, offset),
      priority = priorityEntries(entries, offset),
      limit = maximumHeight - 8,
      first = priority[0],
      hasTitle = frame.title !== undefined,
      firstHeight = first === undefined ? 0 : priorityRowHeight(first, 0, stride),
      top = hasTitle ? Math.max(38, Math.min(44, limit - firstHeight)) : 6,
      { reservations, height } = reservePriorityRows(priority, stride, limit - top),
      layout = beginLayout(hasTitle, top, limit, height, firstActionsHeight);
    for (const entry of entries) {
      if (entry.kind !== "choice") {
        appendEntry(layout, entry, stride, reservations.get(entry));
      } else {
        const group = groups.get(entry.id);
        if (group !== undefined) {
          appendChoice(layout, group, metrics);
        }
      }
    }
    return finishLayout(layout, limit);
  },
  loadRow = async (row: Row, frame: OverlayFrame, loadIcon: IconLoader): Promise<PaintedRow> => {
    let id: z.infer<typeof iconSchema> | undefined = row.entry.icon;
    if (row.entry.kind !== undefined && row.entry.kind !== "event") {
      id = markerIcons[row.entry.kind];
    }
    const color = presentation.palettes[frame.style].foreground,
      icon = id === undefined ? undefined : await loadIcon(id, color);
    return Object.assign({}, row, { icon, failed: id !== undefined && icon === undefined });
  },
  paintHeader = (
    { context, frame, foreground, width }: Paint,
    timer: HTMLImageElement | undefined,
    clock: HTMLImageElement | undefined,
    missingPaths: string | undefined,
  ) => {
    if (frame.title === undefined) {
      return;
    }
    context.font = "600 14px sans-serif";
    context.fillStyle = foreground;
    context.fillText(frame.title, 12, 19, width - 100);
    const seconds = Math.floor(((frame.elapsedMs ?? 0) + (frame.timeOffsetMs ?? 0)) / 1000),
      minutes = Math.floor(seconds / 60)
        .toString()
        .padStart(2, "0"),
      remainder = (seconds % 60).toString().padStart(2, "0");
    context.textAlign = "right";
    const elapsed = `${minutes}:${remainder}`;
    context.fillText(elapsed, width - 12, 13);
    if (timer !== undefined) {
      context.drawImage(timer, width - 31 - context.measureText(elapsed).width, 6, 14, 14);
    }
    if (clock !== undefined) {
      context.drawImage(clock, width - 26, 25, 14, 14);
    }
    context.textAlign = "left";
    if (missingPaths !== undefined) {
      context.font = "12px sans-serif";
      context.fillStyle = presentation.palettes[frame.style].muted;
      context.fillText(missingPaths, 12, 34, width - 100);
    }
  },
  paintMarker = ({ context, frame, muted, width }: Paint, row: PaintedRow) => {
    context.fillStyle = presentation.palettes[frame.style].border;
    context.fillRect(10, row.top + 1, width - 20, 0.5);
    if (row.icon !== undefined) {
      context.drawImage(row.icon, 12, row.top + row.height / 2 - 7, 14, 14);
    }
    context.font = "12px sans-serif";
    context.fillStyle = muted;
    context.fillText(row.entry.label, 34, row.top + row.height / 2, width - 46);
  },
  countdown = (frame: OverlayFrame, entry: Entry) => {
    const remaining = remainingTime(entry, frame.timeOffsetMs ?? 0);
    if (remaining === undefined) {
      return entry.remaining;
    }
    const numbers = numberFormat(frame.language ?? "en");
    let prefix = entry.originBasis === "scheduled" ? "~" : "";
    if (entry.relative === true) {
      prefix = "+";
    }
    return `${prefix}${numbers.format(remaining / 1000)}`;
  },
  eventLabelStart = (entry: Entry, hasIcons: boolean) =>
    12 + (hasIcons ? 23 : 0) + (entry.group === undefined ? 0 : 8),
  eventFontSize = (frame: OverlayFrame) => (frame.timelineDensity === "compact" ? 13 : 14),
  timeColumnWidth = 84,
  hasCountdown = (entry: Entry) => entry.remainingMs !== undefined || entry.remaining !== "",
  choiceTextKey = (entry: Entry) =>
    JSON.stringify([entry.label, isMarker(entry), entry.group !== undefined, hasCountdown(entry)]),
  stackedLineHeight = (frame: OverlayFrame) => eventFontSize(frame) + 2,
  choiceMinimumWidth =
    (context: DrawingContext, frame: OverlayFrame, hasIcons: boolean) => (entry: Entry) => {
      if (isMarker(entry)) {
        context.font = "12px sans-serif";
        return Math.ceil(context.measureText(entry.label).width) + 46;
      }
      context.font = `400 ${eventFontSize(frame)}px sans-serif`;
      return (
        Math.ceil(context.measureText(entry.label).width) +
        eventLabelStart(entry, hasIcons) +
        (hasCountdown(entry) ? timeColumnWidth : 12)
      );
    },
  measureChoiceText = (
    context: DrawingContext,
    frame: OverlayFrame,
    width: number,
    hasIcons: boolean,
    stride: number,
  ) => {
    const measureWidth = choiceMinimumWidth(context, frame, hasIcons);
    const widths = new Map<string, number>();
    const labels = new Map<string, string[]>();
    const minimumWidth = (entry: Entry) => {
      const key = choiceTextKey(entry);
      const cached = widths.get(key);
      if (cached !== undefined) {
        return cached;
      }
      const measured = measureWidth(entry);
      // Preserve measurements across input snapshots without retaining every label from a long session.
      if (widths.size === 20_000) {
        widths.clear();
        labels.clear();
      }
      widths.set(key, measured);
      return measured;
    };
    const stackedLabel = (entry: Entry) => {
      if (minimumWidth(entry) <= width) {
        return undefined;
      }
      const key = choiceTextKey(entry);
      let lines = labels.get(key);
      if (lines === undefined) {
        context.font = `400 ${eventFontSize(frame)}px sans-serif`;
        lines = wrapText(context, entry.label, width - eventLabelStart(entry, hasIcons) - 12);
        labels.set(key, lines);
      }
      return lines;
    };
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
  },
  measureChoices = (
    context: DrawingContext,
    frame: OverlayFrame,
    width: number,
    hasIcons: boolean,
  ): ChoiceGeometry => {
    const stride = frame.timelineDensity === "compact" ? 24 : 28;
    const previous = choiceCache.get(context);
    const sameMeasurements =
      previous?.metrics.width === width &&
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
      timeline: frame.timeline,
      hasIcons,
      metrics,
      groups,
      firstActionsHeight,
      stackedLabel,
    };
    choiceCache.set(context, measured);
    return measured;
  },
  ellipsize = (context: DrawingContext, value: string, width: number) => {
    const letters = Array.from(value);
    while (
      letters.length > 0 &&
      context.measureText(`${letters.join("").trimEnd()}…`).width > width
    ) {
      letters.pop();
    }
    return `${letters.join("").trimEnd()}…`;
  },
  paintCountdown = (
    context: DrawingContext,
    text: string,
    font: string,
    right: number,
    y: number,
  ) => {
    context.textAlign = "right";
    context.font = font;
    context.fillText(text, right, y);
    context.textAlign = "left";
  },
  paintWrappedEvent = (
    { context, frame, width }: Paint,
    row: PaintedRow,
    left: number,
    weight: string,
  ) => {
    const size = Math.min(eventFontSize(frame), Math.floor((row.height - 2) / 2));
    const timer = countdown(frame, row.entry);
    const timerFont = `${weight} ${size}px monospace`;
    context.font = timerFont;
    const timerWidth = timer === "" ? 0 : context.measureText(timer).width + 8;
    const secondWidth = width - 24 - timerWidth;
    const firstWidth = width - left - 12;
    context.font = `${weight} ${size}px sans-serif`;
    const [first = "", second = "", third] = wrapText(
      context,
      row.entry.label,
      secondWidth,
      secondWidth - firstWidth,
    );
    const center = row.top + row.height / 2;
    const firstY = center - size / 2;
    const secondY = center + size / 2;
    if (row.icon !== undefined) {
      context.drawImage(row.icon, 12, firstY - 7, 16, 16);
    }
    context.fillText(first, left, firstY);
    if (second !== "") {
      const last =
        third === undefined && context.measureText(second).width <= secondWidth
          ? second
          : ellipsize(context, second, secondWidth);
      context.fillText(last, 12, secondY);
    }
    paintCountdown(context, timer, timerFont, width - 12, secondY);
  },
  paintText = (
    { context, frame, foreground, muted, width, stackedLabel }: Paint,
    row: PaintedRow,
    hasIcons: boolean,
  ) => {
    const { entry } = row,
      lines = stackedLabel?.(entry),
      lineHeight = stackedLineHeight(frame),
      y = row.top + (lines === undefined ? row.height / 2 - 1 : 3 + lineHeight / 2),
      left = eventLabelStart(entry, hasIcons),
      weight =
        entry.active === true || (entry.relative !== true && row.ordinal < 2) ? "600" : "400",
      fontSize = eventFontSize(frame);
    context.font = `${weight} ${fontSize}px sans-serif`;
    context.fillStyle =
      entry.relative === true || entry.route === "unresolved" ? muted : foreground;
    const labelWidth = width - left - (hasCountdown(entry) ? timeColumnWidth : 12);
    if (row.width === undefined && context.measureText(entry.label).width > labelWidth) {
      paintWrappedEvent({ context, frame, foreground, muted, width }, row, left, weight);
      return;
    }
    if (row.icon !== undefined) {
      context.drawImage(row.icon, 12, y - 7, 16, 16);
    }
    if (lines === undefined) {
      context.fillText(entry.label, left, y, labelWidth);
    } else {
      for (const [index, line] of lines.entries()) {
        context.fillText(line, left, y + index * lineHeight);
      }
    }
    paintCountdown(
      context,
      countdown(frame, entry),
      `${weight} ${fontSize}px monospace`,
      width - 12,
      y + (lines?.length ?? 0) * lineHeight,
    );
  },
  paintEvent = (paint: Paint, row: PaintedRow, hasIcons: boolean) => {
    const { context, frame, width } = paint,
      { entry } = row,
      remaining = remainingTime(entry, frame.timeOffsetMs ?? 0);
    if (row.ordinal === 0 && entry.relative !== true && entry.route !== "unresolved") {
      context.fillStyle = presentation.palettes[frame.style].row;
      context.fillRect(6, row.top, width - 12, row.height - 2);
    }
    if (entry.relative !== true && entry.route !== "unresolved" && remaining !== undefined) {
      const horizon = entry.active === true ? (entry.durationMs ?? 1) : imminentMs;
      if (remaining > horizon && entry.active !== true) {
        paintText(paint, row, hasIcons);
        return;
      }
      const palette = presentation.palettes[frame.style];
      if (entry.active === true || row.ordinal === 0) {
        context.strokeStyle = entry.active === true ? palette.active : palette.progress;
        context.strokeRect(6.5, row.top + 0.5, width - 13, row.height - 3);
      }
      context.fillStyle = palette.track;
      context.fillRect(6, row.top, width - 12, row.height - 2);
      context.fillStyle = entry.active === true ? palette.activeFill : palette.progressFill;
      context.fillRect(
        6,
        row.top,
        (width - 12) * Math.min(1, remaining / Math.max(1, horizon)),
        row.height - 2,
      );
      context.fillStyle = entry.active === true ? palette.active : palette.progress;
      context.fillRect(
        6,
        row.top + row.height - 3,
        (width - 12) * Math.min(1, remaining / Math.max(1, horizon)),
        2,
      );
    }
    paintText(paint, row, hasIcons);
  },
  drawTimeline = async (
    canvas: DrawingCanvas,
    frame: OverlayFrame,
    loadIcon: IconLoader,
  ): Promise<boolean> => {
    const scale = frame.scale / 100,
      width = frame.surfaceSizes.timeline.width / scale,
      maximumHeight = Math.min(
        frame.maximumHeight ?? 1600 / scale,
        frame.surfaceSizes.timeline.height / scale,
      ),
      height =
        frame.timelineVisible === false ||
        (frame.timeline.length === 0 && frame.title === undefined)
          ? 1
          : maximumHeight,
      measure = canvas.getContext("2d", { willReadFrequently: true }),
      hasIcons = frame.timeline.some((entry) =>
        entry.kind === "choice"
          ? entry.options.some(({ actions }) => actions.some(({ icon }) => icon !== undefined))
          : !isMarker(entry) && entry.icon !== undefined,
      ),
      geometry =
        height === 1 || measure === null
          ? undefined
          : measureChoices(measure, frame, width, hasIcons),
      visible = geometry === undefined ? { rows: [] } : visibleRows(frame, maximumHeight, geometry),
      palette = presentation.palettes[frame.style],
      [rows, timer, clock] = await Promise.all([
        Promise.all(visible.rows.map(async (row) => loadRow(row, frame, loadIcon))),
        frame.title === undefined ? undefined : loadIcon("ui.timer", palette.foreground),
        frame.title === undefined ? undefined : loadIcon("ui.clock", palette.muted),
      ]);
    const context = canvasContext(canvas, width, height, scale);
    if (height === 1) {
      return false;
    }
    const opacity = frame.surfaceOpacity.timeline;
    context.globalAlpha = opacity.background / 100;
    context.fillStyle = palette.background;
    context.fillRect(0, 0, width, height);
    context.globalAlpha = 1;
    paintContent(canvas, context, scale, opacity.content, (contentContext) => {
      const paint = {
        context: contentContext,
        frame,
        foreground: palette.foreground,
        muted: palette.muted,
        width,
      };
      contentContext.textBaseline = "middle";
      paintHeader(paint, timer, clock, visible.missingPaths);
      for (const row of rows) {
        contentContext.save();
        contentContext.translate(row.left ?? 0, 0);
        const rowPaint = {
          ...paint,
          width: row.width ?? width,
          stackedLabel: row.width === width ? geometry?.stackedLabel : undefined,
        };
        if (isMarker(row.entry)) {
          paintMarker(rowPaint, row);
        } else {
          paintEvent(rowPaint, row, hasIcons);
        }
        contentContext.restore();
      }
    });
    return rows.some((row) => row.failed);
  };

export { drawTimeline };
