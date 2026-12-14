import { type DrawingCanvas, type DrawingContext, canvasContext } from "./canvas-context";
import { paintHeader, paintNotice, paintNow } from "./draw-timeline-header";
import { overlayFont, overlayNumberFont } from "./overlay-font";
import type { OverlayFrame, TimelineRow } from "./overlay-frame";
import type { IconLoader } from "./overlay-icons";
import { presentation } from "./overlay-presentation";
import { paintContent } from "./paint-content";
import type { Row } from "./timeline-choice-layout";
import { countdown, progressRange, remainingTime } from "./timeline-countdown";
import { timelineViewport } from "./timeline-layout";
import {
  eventFontSize,
  eventLabelStart,
  stackedLineHeight,
  timeColumnWidth,
} from "./timeline-measure";
import { planMotion } from "./timeline-motion";
import { timelineOptions } from "./timeline-options";
import { isMarker } from "./timeline-order";
import { type Paint, ellipsize, isTransition, paintCountdown } from "./timeline-paint";
import type { ShownRow } from "./timeline-row-motion";
import { wrapText } from "./wrap-text";

type Entry = TimelineRow;
type PaintedRow = ShownRow & { icon: HTMLImageElement | undefined; failed: boolean };

const markerIcons = {
  option: "structure.choice",
  merge: "structure.merge",
  loop: "structure.loop",
  truncated: undefined,
  error: undefined,
  waiting: undefined,
  gap: undefined,
} as const;

const rowIcon = (entry: Entry) => {
  if (entry.kind === undefined || entry.kind === "event") {
    return entry.icon;
  }
  return entry.icon ?? markerIcons[entry.kind];
};

const loadRow = async (
  row: ShownRow,
  frame: OverlayFrame,
  loadIcon: IconLoader,
): Promise<PaintedRow> => {
  const id = rowIcon(row.entry);
  const palette = presentation.palettes[frame.style],
    color = isTransition(id) ? palette.transition : palette.foreground,
    icon = id === undefined ? undefined : await loadIcon(id, color);
  return Object.assign({}, row, { icon, failed: id !== undefined && icon === undefined });
};

const paintMarkerLabel = (
  context: DrawingContext,
  row: PaintedRow,
  width: number,
  muted: string,
  accent: string,
) => {
  const y = row.top + row.height / 2;
  const opacity = context.globalAlpha;
  const previous = row.previousMarker;
  context.font = `12px ${overlayFont}`;
  context.fillStyle = muted;
  if (previous !== undefined) {
    context.globalAlpha = opacity * previous.opacity;
    context.fillText(previous.label, 34, y, width - 46);
    context.globalAlpha = opacity * (1 - previous.opacity);
  }
  context.fillStyle = accent;
  context.fillText(row.entry.label, 34, y, width - 46);
  context.globalAlpha = opacity;
};

const paintMarker = ({ context, frame, muted, width }: Paint, row: PaintedRow) => {
  if (row.entry.kind === "gap") {
    context.font = `11px ${overlayFont}`;
    context.fillStyle = muted;
    context.textAlign = "center";
    context.fillText(row.entry.label, width / 2, row.top + row.height / 2);
    context.textAlign = "left";
    return;
  }
  context.fillStyle = presentation.palettes[frame.style].border;
  context.fillRect(10, row.top + 1, width - 20, 0.5);
  if (row.icon !== undefined) {
    context.drawImage(row.icon, 12, row.top + row.height / 2 - 7, 14, 14);
  }
  const palette = presentation.palettes[frame.style];
  paintMarkerLabel(
    context,
    row,
    width,
    muted,
    isTransition(rowIcon(row.entry)) ? palette.transition : muted,
  );
};

const paintEventCountdown = (
  paint: Pick<Paint, "context" | "frame" | "width">,
  row: Row,
  font: string,
  y: number,
) => {
  const { context, frame, width } = paint;
  if (row.sharesCountdown === true) {
    return;
  }
  if (row.entry.originBasis === "scheduled" && row.entry.relative !== true) {
    context.fillStyle = presentation.palettes[frame.style].forecast;
  }
  paintCountdown(context, countdown(frame, row.entry), font, width - 12, y);
};

const paintWrappedEvent = (
  { context, frame, width }: Paint,
  row: PaintedRow,
  left: number,
  weight: string,
) => {
  const size = Math.min(eventFontSize(frame), Math.floor((row.height - 2) / 2));
  const timer = row.sharesCountdown === true ? "" : countdown(frame, row.entry);
  const timerFont = `${weight} ${size}px ${overlayNumberFont}`;
  context.font = timerFont;
  const timerWidth = timer === "" ? 0 : context.measureText(timer).width + 8;
  const secondWidth = width - 24 - timerWidth;
  const firstWidth = width - left - 12;
  context.font = `${weight} ${size}px ${overlayFont}`;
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
  paintEventCountdown({ context, frame, width }, row, timerFont, secondY);
};

const rowWeight = (entry: Entry, ordinal: number) =>
  entry.active === true || entry.importance === "high" || (entry.relative !== true && ordinal < 2)
    ? "600"
    : "400";

const paintText = (
  { context, frame, foreground, muted, width, stackedLabel }: Paint,
  row: PaintedRow,
  hasIcons: boolean,
) => {
  const { entry } = row,
    lines = stackedLabel?.(entry),
    lineHeight = stackedLineHeight(frame),
    y = row.top + (lines === undefined ? row.height / 2 - 1 : 3 + lineHeight / 2),
    left = eventLabelStart(entry, hasIcons),
    weight = row.focused === true ? "700" : rowWeight(entry, row.ordinal),
    fontSize = eventFontSize(frame);
  context.font = `${weight} ${fontSize}px ${overlayFont}`;
  context.fillStyle =
    entry.relative === true ||
    entry.route === "unresolved" ||
    (entry.importance === "low" && row.focused !== true && row.ordinal >= 2)
      ? muted
      : foreground;
  const labelWidth =
    width - left - (row.sharesCountdown === true ? 12 : timeColumnWidth(context, frame, entry));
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
  paintEventCountdown(
    { context, frame, width },
    row,
    `${weight} ${fontSize}px ${overlayNumberFont}`,
    y + (lines?.length ?? 0) * lineHeight,
  );
};

const paintRowGuides = ({ context, frame }: Paint, row: PaintedRow) => {
  const { entry } = row;
  if (row.sharesCountdown === true) {
    context.fillStyle = presentation.palettes[frame.style].border;
    context.fillRect(6, row.top, 2, row.height - 2);
  }
  if (entry.loopMember === true) {
    context.fillStyle = presentation.palettes[frame.style].border;
    context.fillRect(3, row.top, 1, row.height);
  }
};

const paintProgressBar = (
  { context, frame, width }: Paint,
  row: PaintedRow,
  remaining: number | undefined,
  focused: boolean,
) => {
  const { entry } = row;
  const palette = presentation.palettes[frame.style];
  const accent = focused ? palette.focus : palette.progress;
  const horizon = progressRange(entry, frame.timelineOptions);
  if (
    row.sharesCountdown !== true &&
    horizon !== undefined &&
    remaining !== undefined &&
    remaining <= horizon
  ) {
    const filled = (width - 12) * Math.min(1, remaining / Math.max(1, horizon));
    if (entry.active === true) {
      context.strokeStyle = accent;
      context.strokeRect(6.5, row.top + 0.5, width - 13, row.height - 3);
    }
    if (!focused) {
      context.fillStyle = palette.track;
      context.fillRect(6, row.top, width - 12, row.height - 2);
      context.globalAlpha *= 0.35 + 0.65 * Math.min(1, (horizon - remaining) / 4000);
    }
    context.fillStyle = focused ? palette.focusFill : palette.progressFill;
    context.fillRect(6, row.top, filled, row.height - 2);
    context.fillStyle = accent;
    context.fillRect(6, row.top + row.height - 3, filled, 2);
  }
};

const paintProgressLayer = (
  paint: Paint,
  row: PaintedRow,
  remaining: number | undefined,
  focused: boolean,
  amount: number,
) => {
  if (amount <= 0) {
    return;
  }
  const { context, frame, width } = paint;
  const palette = presentation.palettes[frame.style];
  const opacity = context.globalAlpha;
  context.globalAlpha *= amount;
  if (focused) {
    context.fillStyle = palette.focusTrack;
    context.fillRect(6, row.top, width - 12, row.height - 2);
    context.fillStyle = palette.focus;
    context.fillRect(6, row.top, 3, row.height - 2);
  }
  paintProgressBar(paint, row, remaining, focused);
  context.globalAlpha = opacity;
};

const paintEvent = (paint: Paint, row: PaintedRow, hasIcons: boolean) => {
  const remaining = remainingTime(row.entry, paint.frame.timeOffsetMs ?? 0);
  const focus = row.focusAmount ?? Number(row.focused === true);
  paintRowGuides(paint, row);
  paintProgressLayer(paint, row, remaining, false, 1 - focus);
  paintProgressLayer(paint, row, remaining, true, focus);
  paintText(paint, row, hasIcons);
};

const paintSelection = ({ context, frame, width }: Paint, row: PaintedRow) => {
  const emphasis = row.emphasis ?? 0;
  if (emphasis <= 0 || frame.timelineOptions?.structure === false) {
    return;
  }
  const palette = presentation.palettes[frame.style];
  const opacity = context.globalAlpha;
  context.globalAlpha *= emphasis;
  if (row.focused !== true) {
    context.fillStyle = palette.transitionFill;
    context.fillRect(6, row.top, width - 12, row.height - 2);
  }
  context.fillStyle = palette.transition;
  context.fillRect(width - 9, row.top, 3, row.height - 2);
  context.globalAlpha = opacity;
};

const drawTimeline = async (
  canvas: DrawingCanvas,
  frame: OverlayFrame,
  loadIcon: IconLoader,
  viewport = timelineViewport(canvas, frame),
  current: () => boolean = () => true,
): Promise<boolean> => {
  const { scale, width, height, hasIcons, geometry, visible } = viewport,
    motion = planMotion(
      canvas,
      height === 1 ? { ...frame, timelineKey: undefined } : frame,
      visible.rows,
      width,
      visible.pastSlots,
      visible.minimumTop,
    ),
    notices = (frame.timelineOptions ?? timelineOptions.defaults).structure ? motion.notices : [],
    palette = presentation.palettes[frame.style],
    [rows, timer, clock, noticeIcons] = await Promise.all([
      Promise.all(
        motion.rows.map(async (row) => ({
          ...(await loadRow(row, frame, loadIcon)),
          opacity: row.opacity ?? 1,
        })),
      ),
      frame.title === undefined ? undefined : loadIcon("ui.timer", palette.foreground),
      frame.title === undefined ? undefined : loadIcon("ui.clock", palette.muted),
      Promise.all(
        notices.map(async ({ signal }) =>
          loadIcon(signal.icon, isTransition(signal.icon) ? palette.transition : palette.progress),
        ),
      ),
    ]);
  if (!current()) {
    return false;
  }
  const context = canvasContext(canvas, width, height, scale);
  if (height === 1) {
    motion.commit();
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
    paintNotice(paint, notices, noticeIcons, visible.missingPaths);
    if (visible.showNow) {
      paintNow(paint, visible.headerBottom, visible.pastSlots, motion.past);
    }
    for (const row of rows) {
      contentContext.save();
      contentContext.globalAlpha = row.opacity;
      contentContext.translate(row.left ?? 0, 0);
      const rowPaint = {
        ...paint,
        width: row.width ?? width,
        stackedLabel: row.width === width ? geometry?.stackedLabel : undefined,
      };
      paintSelection(rowPaint, row);
      if (isMarker(row.entry)) {
        paintMarker(rowPaint, row);
      } else {
        paintEvent(rowPaint, row, hasIcons);
      }
      contentContext.restore();
    }
  });
  motion.commit();
  return rows.some((row) => row.failed);
};

export { drawTimeline };
