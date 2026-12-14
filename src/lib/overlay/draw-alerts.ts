import { severityOrder } from "$src/engine/alert-presentation";

import { alertCountdown } from "./alert-countdown";
import { type DrawingCanvas, type DrawingContext, canvasContext } from "./canvas-context";
import { drawInstruction } from "./draw-instruction";
import { overlayFont, overlayNumberFont } from "./overlay-font";
import type { OverlayFrame } from "./overlay-frame";
import type { IconLoader } from "./overlay-icons";
import { presentation } from "./overlay-presentation";
import { paintContent } from "./paint-content";
import { visibleAlerts } from "./visible-alerts";
import { wrapText } from "./wrap-text";

type Alert = OverlayFrame["alerts"][number];
type MeasuredLine = { text: string; width: number };
type TextLayout = { lines: MeasuredLine[]; width: number; height: number };
type Prepared = {
  text: string;
  severity: NonNullable<Alert["severity"]>;
  lines: MeasuredLine[];
  lineHeight: number;
  font: string;
  color: string;
  icon: HTMLImageElement | undefined;
  countdown: string | undefined;
  countdownBelow?: boolean;
  clock: HTMLImageElement | undefined;
  graphic: HTMLCanvasElement | undefined;
  width: number;
  textHeight: number;
  failed: boolean;
  background: string;
};
type Row = Prepared & { top: number; graphicSize: number };
const standardFont = `600 20px ${overlayFont}`,
  compactFont = `600 16px ${overlayFont}`,
  standardLineHeight = 26,
  compactLineHeight = 20,
  textPadding = 8,
  rowGap = 6,
  countdownNumberWidth = 44,
  countdownWidth = 12 + 16 + 6 + countdownNumberWidth,
  textCache = new WeakMap<DrawingContext, Map<string, TextLayout>>(),
  graphicCache = new WeakMap<
    NonNullable<Alert["instruction"]>,
    Map<number, Promise<HTMLCanvasElement>>
  >(),
  textLayout = (lines: MeasuredLine[], iconWidth: number, lineHeight: number): TextLayout => ({
    lines,
    width: Math.max(
      32,
      ...lines.map((line, index) => line.width + (index === 0 ? iconWidth : 0) + 18),
    ),
    height: Math.max(30, lines.length * lineHeight + textPadding),
  }),
  measureAlert = (
    context: DrawingContext,
    text: string,
    iconWidth: number,
    width: number,
    lineHeight: number,
  ): TextLayout => {
    const cache = textCache.get(context) ?? new Map<string, TextLayout>(),
      key = JSON.stringify([context.font, text, iconWidth, width]),
      previous = cache.get(key);
    if (previous !== undefined) {
      return previous;
    }
    const lines = wrapText(context, text, width - 28, iconWidth).map((line) => ({
        text: line,
        width: context.measureText(line).width,
      })),
      layout = textLayout(lines, iconWidth, lineHeight);
    // Logical-pixel text geometry survives scale/theme changes; bound dynamic text such as HP values.
    if (cache.size >= 64) {
      const oldest = cache.keys().next().value;
      if (oldest !== undefined) {
        cache.delete(oldest);
      }
    }
    cache.set(key, layout);
    textCache.set(context, cache);
    return layout;
  },
  loadGraphic = async (
    instruction: NonNullable<Alert["instruction"]>,
    frame: OverlayFrame,
  ): Promise<HTMLCanvasElement | undefined> => {
    const pixelRatio = Math.max(globalThis.devicePixelRatio || 1, frame.scale / 100),
      cache = graphicCache.get(instruction) ?? new Map<number, Promise<HTMLCanvasElement>>();
    graphicCache.set(instruction, cache);
    let pending = cache.get(pixelRatio);
    if (pending === undefined) {
      const canvas = document.createElement("canvas");
      pending = drawInstruction(canvas, instruction, pixelRatio).then(() => canvas);
      cache.set(pixelRatio, pending);
    }
    return pending.catch(() => undefined);
  },
  prepareAlert = async (
    alert: Alert,
    frame: OverlayFrame,
    measure: DrawingContext,
    width: number,
    loadIcon: IconLoader,
  ): Promise<Prepared> => {
    const severity = alert.severity ?? "info",
      color = presentation.palettes[frame.style].severity[severity],
      icon = alert.icon === undefined ? undefined : await loadIcon(alert.icon, color),
      countdown = alertCountdown(alert, frame.timeOffsetMs ?? 0, frame.language),
      clock = countdown === undefined ? undefined : await loadIcon("ui.clock", color),
      graphic =
        alert.instruction === undefined ? undefined : await loadGraphic(alert.instruction, frame),
      iconWidth = icon === undefined ? 0 : 28,
      layout = measureAlert(
        measure,
        alert.text,
        iconWidth,
        width - (countdown === undefined ? 0 : countdownWidth),
        standardLineHeight,
      );
    return {
      text: alert.text,
      severity,
      lines: layout.lines,
      lineHeight: standardLineHeight,
      font: standardFont,
      color,
      background: presentation.palettes[frame.style].alertBackground,
      icon,
      countdown,
      clock,
      graphic,
      width: layout.width + (countdown === undefined ? 0 : countdownWidth),
      textHeight: layout.height,
      failed:
        (alert.icon !== undefined && icon === undefined) ||
        (countdown !== undefined && clock === undefined) ||
        (alert.instruction !== undefined && graphic === undefined),
    };
  },
  positionAlerts = (rows: Row[], budget: number) => {
    let remaining = budget;
    let top = 4;
    // Fit every possible instruction as text before spending height on diagrams.
    for (const row of rows) {
      const graphicSize = Math.floor(Math.min(112, remaining - 8));
      if (row.graphic !== undefined && graphicSize >= 56) {
        row.graphicSize = graphicSize;
        remaining -= graphicSize + 8;
      }
      row.top = top;
      top += row.textHeight + rowGap + (row.graphicSize === 0 ? 0 : row.graphicSize + 8);
    }
    return top;
  },
  truncateText = (
    { lines }: TextLayout,
    measure: DrawingContext,
    width: number,
    height: number,
  ) => {
    const maxLines = Math.max(1, Math.floor((height - textPadding) / compactLineHeight));
    const visible = lines.slice(0, maxLines - 1);
    const last = Array.from(lines[maxLines - 1]?.text ?? "");
    while (
      last.length > 0 &&
      measure.measureText(`${last.join("").trimEnd()}…`).width > width - 28
    ) {
      last.pop();
    }
    const text = `${last.join("").trimEnd()}…`;
    visible.push({ text, width: measure.measureText(text).width });
    return textLayout(visible, 0, compactLineHeight);
  },
  compactAlert = (
    alert: Prepared,
    measure: DrawingContext,
    width: number,
    height: number,
    allowTruncation: boolean,
  ): Prepared | undefined => {
    measure.font = compactFont;
    const iconWidth = alert.icon === undefined ? 0 : 28;
    const fit = (layout: TextLayout, timer: "inline" | "below" | "hidden") => {
      const countdownBelow = timer === "below";
      return {
        ...alert,
        font: compactFont,
        lineHeight: compactLineHeight,
        lines: layout.lines,
        width: countdownBelow
          ? Math.max(layout.width, countdownWidth + 6)
          : layout.width + (timer === "inline" ? countdownWidth : 0),
        textHeight: layout.height + (countdownBelow ? compactLineHeight : 0),
        countdown: timer === "hidden" ? undefined : alert.countdown,
        countdownBelow,
      };
    };
    const withIcon = measureAlert(measure, alert.text, iconWidth, width, compactLineHeight);
    const textOnly = measureAlert(measure, alert.text, 0, width, compactLineHeight);
    if (alert.countdown !== undefined) {
      for (const icon of alert.icon === undefined ? [undefined] : [alert.icon, undefined]) {
        const inline = measureAlert(
          measure,
          alert.text,
          icon === undefined ? 0 : iconWidth,
          width - countdownWidth,
          compactLineHeight,
        );
        if (inline.height <= height) {
          return { ...fit(inline, "inline"), icon };
        }
        const full = icon === undefined ? textOnly : withIcon;
        if (full.height + compactLineHeight <= height) {
          return { ...fit(full, "below"), icon };
        }
      }
    }
    if (withIcon.height <= height) {
      return fit(withIcon, "hidden");
    }
    if (textOnly.height <= height) {
      return { ...fit(textOnly, "hidden"), icon: undefined };
    }
    if (!allowTruncation) {
      return undefined;
    }
    return {
      ...fit(truncateText(textOnly, measure, width, height), "hidden"),
      icon: undefined,
    };
  },
  minimumAlertHeight = (
    alert: Prepared,
    measure: DrawingContext,
    width: number,
    available: number,
  ) => {
    const text = measureAlert(measure, alert.text, 0, width, compactLineHeight).height;
    if (alert.countdown !== undefined) {
      const inline = measureAlert(
        measure,
        alert.text,
        0,
        width - countdownWidth,
        compactLineHeight,
      );
      const timed = Math.min(alert.textHeight, text + compactLineHeight, inline.height);
      if (timed <= available) {
        return timed;
      }
    }
    return Math.min(alert.textHeight, text);
  },
  reserveAlerts = (
    alerts: Prepared[],
    maximumHeight: number,
    measure: DrawingContext,
    width: number,
  ) => {
    const selected: { alert: Prepared; height: number }[] = [];
    let remaining = maximumHeight - 4;
    let omittedSeverity: Prepared["severity"] | undefined;
    measure.font = compactFont;
    for (const [index, alert] of alerts.entries()) {
      if (
        remaining < 30 + rowGap ||
        (omittedSeverity !== undefined &&
          severityOrder[alert.severity] > severityOrder[omittedSeverity])
      ) {
        break;
      }
      const canCompact = index === 0 || alert.severity !== "info";
      const minimum = canCompact
        ? minimumAlertHeight(alert, measure, width, remaining - rowGap)
        : alert.textHeight;
      if (minimum + rowGap > remaining && index !== 0) {
        omittedSeverity = alert.severity;
        continue;
      }
      const height = Math.min(minimum, remaining - rowGap);
      selected.push({ alert, height });
      remaining -= height + rowGap;
    }
    return { selected, remaining };
  },
  fitAlerts = (
    prepared: Prepared[],
    maximumHeight: number,
    measure: DrawingContext,
    width: number,
  ) => {
    const reserved = reserveAlerts(prepared, maximumHeight, measure, width);
    let remaining = reserved.remaining;
    const rows: Row[] = [];
    for (const [index, { alert, height }] of reserved.selected.entries()) {
      const available = height + remaining;
      const fitted =
        alert.textHeight <= available
          ? alert
          : compactAlert(alert, measure, width, available, index === 0);
      if (fitted !== undefined) {
        rows.push({ ...fitted, top: 0, graphicSize: 0 });
        remaining = available - fitted.textHeight;
      }
    }
    const hidden = prepared.length - rows.length;
    const showOverflow = hidden > 0 && remaining >= 20;
    if (showOverflow) {
      remaining -= 20;
    }
    const top = positionAlerts(rows, remaining);
    return { rows, top, hidden, showOverflow };
  },
  paintLine = (
    context: DrawingContext,
    row: Row,
    line: MeasuredLine,
    index: number,
    width: number,
  ) => {
    const iconWidth = row.icon !== undefined && index === 0 ? 28 : 0,
      timerWidth = row.countdown === undefined || row.countdownBelow === true ? 0 : countdownWidth,
      x = (width - timerWidth - line.width - iconWidth) / 2,
      y = row.top + (row.lineHeight / 2 + 4) + index * row.lineHeight;
    if (row.icon !== undefined && index === 0) {
      context.drawImage(row.icon, x, y - 10, 20, 20);
    }
    context.strokeStyle = "#101318";
    context.strokeText(line.text, x + iconWidth, y);
    context.fillStyle = row.color;
    context.fillText(line.text, x + iconWidth, y);
  },
  paintBackground = (context: DrawingContext, row: Row, width: number) => {
    const left = (width - row.width) / 2,
      textHeight = row.textHeight;
    context.fillStyle = row.background;
    context.beginPath();
    context.roundRect(left, row.top, row.width, textHeight, 3);
    context.fill();
    if (row.graphicSize > 0) {
      const size = row.graphicSize;
      context.fillRect((width - size) / 2, row.top + textHeight + 4, size, size);
    }
  },
  paintAlert = (context: DrawingContext, row: Row, width: number) => {
    context.font = row.font;
    for (const [index, line] of row.lines.entries()) {
      paintLine(context, row, line, index, width);
    }
    if (row.countdown !== undefined) {
      const x = (width + row.width) / 2 - 9 - (countdownWidth - 12),
        y =
          row.top +
          row.lineHeight / 2 +
          4 +
          (row.countdownBelow === true ? row.lines.length * row.lineHeight : 0);
      if (row.clock !== undefined) {
        context.save();
        context.globalAlpha *= 0.8;
        context.drawImage(row.clock, x, y - 8, 16, 16);
        context.restore();
      }
      context.font = `600 18px ${overlayNumberFont}`;
      context.textAlign = "right";
      context.strokeStyle = "#101318";
      context.fillStyle = row.color;
      context.strokeText(row.countdown, x + 22 + countdownNumberWidth, y, countdownNumberWidth);
      context.fillText(row.countdown, x + 22 + countdownNumberWidth, y, countdownNumberWidth);
      context.textAlign = "left";
    }
    if (row.graphic !== undefined && row.graphicSize > 0) {
      const size = row.graphicSize;
      context.drawImage(row.graphic, (width - size) / 2, row.top + row.textHeight + 4, size, size);
    }
  },
  drawAlerts = async (
    canvas: DrawingCanvas,
    frame: OverlayFrame,
    loadIcon: IconLoader,
  ): Promise<boolean> => {
    const scale = frame.scale / 100,
      width = frame.surfaceSizes.alerts.width / scale,
      measure = canvas.getContext("2d", { willReadFrequently: true });
    if (measure === null) {
      throw new Error("Canvas is unavailable");
    }
    measure.font = standardFont;
    const visible = visibleAlerts(frame),
      prepared = await Promise.all(
        visible.map(async (alert) => prepareAlert(alert, frame, measure, width, loadIcon)),
      ),
      maximumHeight = Math.min(
        frame.maximumHeight ?? 1600 / scale,
        frame.surfaceSizes.alerts.height / scale,
      ),
      layout = fitAlerts(prepared, maximumHeight, measure, width);
    const height = visible.length === 0 ? 1 : maximumHeight,
      context = canvasContext(canvas, width, height, scale);
    const opacity = frame.surfaceOpacity.alerts;
    context.globalAlpha = opacity.background / 100;
    for (const row of layout.rows) {
      paintBackground(context, row, width);
    }
    context.globalAlpha = 1;
    paintContent(canvas, context, scale, opacity.content, (foreground) => {
      foreground.textAlign = "left";
      foreground.textBaseline = "middle";
      foreground.lineJoin = "round";
      foreground.lineWidth = 2;
      for (const row of layout.rows) {
        paintAlert(foreground, row, width);
      }
      if (layout.showOverflow) {
        foreground.textAlign = "center";
        foreground.fillStyle = "#f1f5f9";
        foreground.font = `14px ${overlayFont}`;
        const count = new Intl.NumberFormat(frame.language).format(layout.hidden);
        foreground.fillText(`… (+${count})`, width / 2, layout.top + 14);
      }
    });
    return prepared.some((alert) => alert.failed);
  };

export { drawAlerts };
