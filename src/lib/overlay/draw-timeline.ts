import type { iconSchema } from "$src/engine/icon";
import type { z } from "zod";

import { canvasContext } from "./canvas-context";
import type { OverlayFrame } from "./overlay-frame";
import { loadIcon } from "./overlay-icons";
import { presentation } from "./overlay-presentation";
import { paintContent } from "./paint-content";
import { timelineChoiceLayout } from "./timeline-choice-layout";
import type { Row } from "./timeline-choice-layout";

type Entry = OverlayFrame["timeline"][number];
type PaintedRow = Row & { icon: HTMLImageElement | undefined; failed: boolean };
type Paint = {
  context: CanvasRenderingContext2D;
  frame: OverlayFrame;
  foreground: string;
  muted: string;
  width: number;
};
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
    choice: "structure.choice",
    merge: "structure.merge",
    loop: "structure.loop",
    truncated: undefined,
    error: undefined,
    waiting: undefined,
  } as const,
  isMarker = (entry: Entry) => entry.kind !== undefined && entry.kind !== "event",
  rowHeight = (entry: Entry, ordinal: number, stride: number) => {
    if (isMarker(entry)) {
      return 22;
    }
    return stride + (entry.relative !== true && ordinal < 2 ? 4 : 0);
  },
  layoutRows = (frame: OverlayFrame, maximumHeight: number, width: number) => {
    const rows: Row[] = [],
      stride = frame.timelineDensity === "compact" ? 24 : 28;
    let top = frame.title === undefined ? 6 : 44,
      ordinal = 0;
    // Keep active occurrences first; preserve common / alternatives / join order after them.
    const active = frame.timeline
        .filter((entry) => entry.active === true)
        // Sort a filtered copy so the engine projection stays immutable.
        // oxlint-disable-next-line unicorn/no-array-sort
        .sort(
          (left, right) =>
            (left.remainingMs ?? 0) -
            (left.durationMs ?? 0) -
            ((right.remainingMs ?? 0) - (right.durationMs ?? 0)),
        ),
      pending = frame.timeline
        .filter((entry) => entry.active !== true && entry.relative !== true)
        .concat(frame.timeline.filter((entry) => entry.active !== true && entry.relative === true)),
      drawnChoices = new Set<string>();
    for (const entry of [...active, ...pending]) {
      if (entry.choiceId !== undefined) {
        if (drawnChoices.has(entry.choiceId)) {
          continue;
        }
        drawnChoices.add(entry.choiceId);
        const choice = timelineChoiceLayout(
          pending.filter((row) => row.choiceId === entry.choiceId),
          top,
          width,
          maximumHeight,
          stride,
        );
        rows.push(...choice.rows);
        top = choice.bottom;
        continue;
      }
      const height = rowHeight(entry, ordinal, stride),
        gap = entry.group !== undefined && entry.group !== rows.at(-1)?.entry.group ? 6 : 0;
      if (top + gap + height > maximumHeight - 8) {
        break;
      }
      rows.push({ entry, top: top + gap, height, ordinal });
      top += gap + height;
      if (!isMarker(entry) && entry.relative !== true) {
        ordinal += 1;
      }
    }
    return {
      rows,
      height:
        frame.timelineVisible === false ||
        (frame.timeline.length === 0 && frame.title === undefined)
          ? 1
          : maximumHeight,
    };
  },
  loadRow = async (row: Row, frame: OverlayFrame): Promise<PaintedRow> => {
    let id: z.infer<typeof iconSchema> | undefined = row.entry.icon;
    if (row.entry.kind !== undefined && row.entry.kind !== "event") {
      id = markerIcons[row.entry.kind];
    }
    const color = presentation.palettes[frame.style].foreground,
      icon = id === undefined ? undefined : await loadIcon(id, color);
    return Object.assign({}, row, { icon, failed: id !== undefined && icon === undefined });
  },
  paintHeader = ({ context, frame, foreground, width }: Paint) => {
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
    context.fillText(`${minutes}:${remainder}`, width - 12, 19);
    context.textAlign = "left";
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
    if (entry.remainingMs === undefined) {
      return entry.remaining;
    }
    const numbers = numberFormat(frame.language ?? "en"),
      remaining =
        entry.relative === true
          ? entry.remainingMs
          : Math.max(0, entry.remainingMs - (frame.timeOffsetMs ?? 0));
    let prefix = entry.originBasis === "scheduled" ? "~" : "";
    if (entry.relative === true) {
      prefix = "+";
    }
    return `${prefix}${numbers.format(remaining / 1000)}`;
  },
  paintText = (
    { context, frame, foreground, muted, width }: Paint,
    row: PaintedRow,
    hasIcons: boolean,
  ) => {
    const { entry } = row,
      y = row.top + row.height / 2 - 1,
      left = 12 + (hasIcons ? 23 : 0) + (entry.group === undefined ? 0 : 8),
      weight =
        entry.active === true || (entry.relative !== true && row.ordinal < 2) ? "600" : "400",
      fontSize = frame.timelineDensity === "compact" ? 13 : 14;
    context.font = `${weight} ${fontSize}px sans-serif`;
    context.fillStyle =
      entry.relative === true || entry.route === "unresolved" ? muted : foreground;
    if (row.icon !== undefined) {
      context.drawImage(row.icon, 12, y - 7, 16, 16);
    }
    context.fillText(entry.label, left, y, width - left - 84);
    context.textAlign = "right";
    context.fillText(countdown(frame, entry), width - 12, y);
    context.textAlign = "left";
  },
  paintEvent = (paint: Paint, row: PaintedRow, hasIcons: boolean) => {
    const { context, frame, width } = paint,
      { entry } = row;
    if (row.ordinal === 0 && entry.relative !== true && entry.route !== "unresolved") {
      context.fillStyle = presentation.palettes[frame.style].row;
      context.fillRect(6, row.top, width - 12, row.height - 2);
    }
    if (
      entry.relative !== true &&
      entry.route !== "unresolved" &&
      entry.remainingMs !== undefined
    ) {
      const horizon = entry.active === true ? (entry.durationMs ?? 1) : 30_000,
        remaining = Math.max(0, entry.remainingMs - (frame.timeOffsetMs ?? 0));
      const palette = presentation.palettes[frame.style];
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
  drawTimeline = async (canvas: HTMLCanvasElement, frame: OverlayFrame): Promise<boolean> => {
    const scale = frame.scale / 100,
      width = frame.surfaceSizes.timeline.width / scale,
      maximumHeight = Math.min(
        frame.maximumHeight ?? 1600 / scale,
        frame.surfaceSizes.timeline.height / scale,
      ),
      layout = layoutRows(frame, maximumHeight, width),
      rows = await Promise.all(layout.rows.map(async (row) => loadRow(row, frame)));
    const context = canvasContext(canvas, width, layout.height, scale);
    if (layout.height === 1) {
      return false;
    }
    const palette = presentation.palettes[frame.style],
      opacity = frame.surfaceOpacity.timeline,
      hasIcons = rows.some((row) => !isMarker(row.entry) && row.icon !== undefined);
    context.globalAlpha = opacity.background / 100;
    context.fillStyle = palette.background;
    context.fillRect(0, 0, width, layout.height);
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
      paintHeader(paint);
      for (const row of rows) {
        contentContext.save();
        contentContext.translate(row.left ?? 0, 0);
        const rowPaint = { ...paint, width: row.width ?? width };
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
