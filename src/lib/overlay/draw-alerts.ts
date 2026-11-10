import { alertCountdown } from "./alert-countdown";
import { canvasContext } from "./canvas-context";
import { drawInstruction } from "./draw-instruction";
import type { OverlayFrame } from "./overlay-frame";
import { loadIcon } from "./overlay-icons";
import { presentation } from "./overlay-presentation";
import { paintContent } from "./paint-content";

type Alert = OverlayFrame["alerts"][number];
type MeasuredLine = { text: string; width: number };
type TextLayout = { lines: MeasuredLine[]; width: number; height: number };
type Prepared = {
  lines: MeasuredLine[];
  color: string;
  icon: HTMLImageElement | undefined;
  countdown: string | undefined;
  clock: HTMLImageElement | undefined;
  graphic: HTMLCanvasElement | undefined;
  width: number;
  height: number;
  failed: boolean;
  background: string;
};
type Row = Prepared & { top: number };
const countdownNumberWidth = 44,
  countdownWidth = 12 + 16 + 6 + countdownNumberWidth,
  textCache = new WeakMap<CanvasRenderingContext2D, Map<string, TextLayout>>(),
  graphicCache = new WeakMap<
    NonNullable<Alert["instruction"]>,
    Map<string, Promise<HTMLCanvasElement>>
  >(),
  wrap = (context: CanvasRenderingContext2D, text: string, availableWidth: number) => {
    const lines: string[] = [];
    let current = "";
    for (const character of text) {
      if (character === "\n" || context.measureText(current + character).width > availableWidth) {
        lines.push(current);
        current = character === "\n" ? "" : character;
      } else {
        current += character;
      }
    }
    if (current !== "") {
      lines.push(current);
    }
    return lines;
  },
  measureAlert = (
    context: CanvasRenderingContext2D,
    text: string,
    iconWidth: number,
    width: number,
  ): TextLayout => {
    const cache = textCache.get(context) ?? new Map<string, TextLayout>(),
      key = JSON.stringify([context.font, text, iconWidth, width]),
      previous = cache.get(key);
    if (previous !== undefined) {
      return previous;
    }
    const lines = wrap(context, text, width - 28 - iconWidth).map((line) => ({
        text: line,
        width: context.measureText(line).width,
      })),
      layout = {
        lines,
        width: Math.max(32, ...lines.map((line) => line.width + iconWidth + 18)),
        height: Math.max(30, lines.length * 26 + 8),
      };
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
    const key = `${frame.scale}:${frame.northLabel}`,
      cache = graphicCache.get(instruction) ?? new Map<string, Promise<HTMLCanvasElement>>();
    graphicCache.set(instruction, cache);
    let pending = cache.get(key);
    if (pending === undefined) {
      const canvas = document.createElement("canvas");
      pending = drawInstruction(
        canvas,
        instruction,
        frame.northLabel,
        Math.max(globalThis.devicePixelRatio || 1, frame.scale / 100),
      ).then(() => canvas);
      cache.set(key, pending);
    }
    return pending.catch(() => undefined);
  },
  prepareAlert = async (
    alert: Alert,
    frame: OverlayFrame,
    measure: CanvasRenderingContext2D,
    width: number,
  ): Promise<Prepared> => {
    const color = presentation.palettes[frame.style].severity[alert.severity ?? "info"],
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
      );
    return {
      lines: layout.lines,
      color,
      background: presentation.palettes[frame.style].alertBackground,
      icon,
      countdown,
      clock,
      graphic,
      width: layout.width + (countdown === undefined ? 0 : countdownWidth),
      height: layout.height + (graphic === undefined ? 0 : 120),
      failed:
        (alert.icon !== undefined && icon === undefined) ||
        (countdown !== undefined && clock === undefined) ||
        (alert.instruction !== undefined && graphic === undefined),
    };
  },
  fitAlerts = (prepared: Prepared[], maximumHeight: number) => {
    const rows: Row[] = [];
    let top = 4;
    for (const [index, alert] of prepared.entries()) {
      const reserved = index < prepared.length - 1 ? 30 : 0;
      if (top + alert.height + 6 + reserved > maximumHeight) {
        break;
      }
      rows.push(Object.assign({}, alert, { top }));
      top += alert.height + 6;
    }
    const hidden = prepared.length - rows.length;
    return { rows, top, hidden };
  },
  paintLine = (
    context: CanvasRenderingContext2D,
    row: Row,
    line: MeasuredLine,
    index: number,
    width: number,
  ) => {
    const iconWidth = row.icon !== undefined && index === 0 ? 28 : 0,
      timerWidth = row.countdown === undefined ? 0 : countdownWidth,
      x = (width - timerWidth - line.width - iconWidth) / 2,
      y = row.top + 17 + index * 26;
    if (row.icon !== undefined && index === 0) {
      context.drawImage(row.icon, x, y - 10, 20, 20);
    }
    context.strokeStyle = "#101318";
    context.strokeText(line.text, x + iconWidth, y);
    context.fillStyle = row.color;
    context.fillText(line.text, x + iconWidth, y);
  },
  paintBackground = (context: CanvasRenderingContext2D, row: Row, width: number) => {
    const left = (width - row.width) / 2,
      textHeight = row.lines.length * 26 + 8;
    context.fillStyle = row.background;
    context.beginPath();
    context.roundRect(left, row.top, row.width, textHeight, 3);
    context.fill();
    if (row.graphic !== undefined) {
      context.fillRect((width - 112) / 2, row.top + textHeight + 4, 112, 112);
    }
  },
  paintAlert = (context: CanvasRenderingContext2D, row: Row, width: number) => {
    for (const [index, line] of row.lines.entries()) {
      paintLine(context, row, line, index, width);
    }
    if (row.countdown !== undefined) {
      const x = (width + row.width) / 2 - 9 - (countdownWidth - 12),
        y = row.top + 17;
      if (row.clock !== undefined) {
        context.save();
        context.globalAlpha *= 0.8;
        context.drawImage(row.clock, x, y - 8, 16, 16);
        context.restore();
      }
      context.font = "600 18px monospace";
      context.textAlign = "right";
      context.strokeStyle = "#101318";
      context.fillStyle = row.color;
      context.strokeText(row.countdown, x + 22 + countdownNumberWidth, y, countdownNumberWidth);
      context.fillText(row.countdown, x + 22 + countdownNumberWidth, y, countdownNumberWidth);
      context.textAlign = "left";
      context.font = "600 20px sans-serif";
    }
    if (row.graphic !== undefined) {
      const textHeight = row.lines.length * 26 + 8;
      context.drawImage(row.graphic, (width - 112) / 2, row.top + textHeight + 4, 112, 112);
    }
  },
  drawAlerts = async (canvas: HTMLCanvasElement, frame: OverlayFrame): Promise<boolean> => {
    const scale = frame.scale / 100,
      width = frame.surfaceSizes.alerts.width / scale,
      measure = canvas.getContext("2d", { willReadFrequently: true });
    if (measure === null) {
      throw new Error("Canvas is unavailable");
    }
    measure.font = "600 20px sans-serif";
    const visible = frame.alerts.filter(
        (alert) => alert.remainingMs === undefined || alert.remainingMs > (frame.timeOffsetMs ?? 0),
      ),
      prepared = await Promise.all(
        visible.map(async (alert) => prepareAlert(alert, frame, measure, width)),
      ),
      maximumHeight = Math.min(
        frame.maximumHeight ?? 1600 / scale,
        frame.surfaceSizes.alerts.height / scale,
      ),
      layout = fitAlerts(prepared, maximumHeight);
    const height = visible.length === 0 ? 1 : maximumHeight,
      context = canvasContext(canvas, width, height, scale);
    const opacity = frame.surfaceOpacity.alerts;
    context.globalAlpha = opacity.background / 100;
    for (const row of layout.rows) {
      paintBackground(context, row, width);
    }
    context.globalAlpha = 1;
    paintContent(canvas, context, scale, opacity.content, (foreground) => {
      foreground.font = "600 20px sans-serif";
      foreground.textAlign = "left";
      foreground.textBaseline = "middle";
      foreground.lineJoin = "round";
      foreground.lineWidth = 2;
      for (const row of layout.rows) {
        paintAlert(foreground, row, width);
      }
      if (layout.hidden > 0) {
        foreground.textAlign = "center";
        foreground.fillStyle = "#f1f5f9";
        foreground.font = "14px sans-serif";
        foreground.fillText(frame.overflowLabel(layout.hidden), width / 2, layout.top + 14);
      }
    });
    return prepared.some((alert) => alert.failed);
  };

export { drawAlerts };
