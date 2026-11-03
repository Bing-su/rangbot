import { timelineLayout } from "$src/lib/timeline/timeline-layout";

import { drawInstruction } from "./draw-instruction";
import type { OverlayFrame } from "./overlay-frame";
import { presentation } from "./overlay-presentation";

// These values describe the fixed 380×440 overlay canvas.
// Wrapping needs to measure each character against the current canvas font.
const lines = (context: CanvasRenderingContext2D, text: string, width: number) => {
    const result: string[] = [];
    let current = "";
    for (const character of text) {
      const next = current + character;
      if (context.measureText(next).width > width && current !== "") {
        result.push(current);
        current = character;
      } else {
        current = next;
      }
    }
    if (current !== "") {
      result.push(current);
    }
    return result;
  },
  maxAlerts = 4,
  textHeight = 45,
  minimumHeight = (alert: OverlayFrame["alerts"][number]): number =>
    alert.instruction === undefined ? textHeight : 100,
  fitAlerts = (overlay: OverlayFrame): OverlayFrame["alerts"][number][] => {
    const visible = overlay.alerts.slice(0, maxAlerts);
    // Include the overflow row in both the height and count budgets.
    let hidden = overlay.alerts.length - visible.length;
    while (visible.length > 0) {
      let requiredHeight = visible.reduce((total, alert) => total + minimumHeight(alert), 0),
        requiredRows = visible.length;
      if (hidden > 0) {
        requiredHeight += textHeight;
        requiredRows += 1;
      }
      if (requiredHeight <= 418 && requiredRows <= maxAlerts) {
        break;
      }
      visible.pop();
      hidden += 1;
    }
    if (hidden > 0) {
      visible.push({ instruction: undefined, text: overlay.overflowLabel(hidden) });
    }
    return visible;
  },
  paintTimelineRow = (
    context: CanvasRenderingContext2D,
    entry: OverlayFrame["timeline"][number],
    index: number,
    layout: { rowHeight: number; palette: (typeof presentation.palettes)[OverlayFrame["style"]] },
  ): void => {
    const { rowHeight, palette } = layout;
    const top = 6 + index * rowHeight,
      fill = timelineLayout.fraction(entry);
    context.fillStyle = palette.row;
    context.fillRect(6, top, 244, rowHeight - 2);
    if (fill !== undefined) {
      context.fillStyle = palette.progress;
      context.fillRect(6, top, 244 * fill, rowHeight - 2);
    }
    context.fillStyle = palette.foreground;
    context.textAlign = "left";
    context.fillText(entry.label, 12, top + (rowHeight - 2) / 2, 172);
    context.textAlign = "right";
    context.fillText(entry.remaining, 244, top + (rowHeight - 2) / 2, 54);
  },
  paintTimeline = (
    context: CanvasRenderingContext2D,
    timeline: OverlayFrame["timeline"],
    layout: {
      rowHeight: number;
      fontSize: number;
      palette: (typeof presentation.palettes)[OverlayFrame["style"]];
    },
  ): void => {
    if (timeline.length === 0) {
      return;
    }
    const { rowHeight, fontSize, palette } = layout;
    context.fillStyle = palette.background;
    context.fillRect(0, 0, 256, timeline.length * rowHeight + 12);
    context.font = `600 ${fontSize}px sans-serif`;
    context.textBaseline = "middle";
    for (const [index, entry] of timeline.entries()) {
      paintTimelineRow(context, entry, index, layout);
    }
  },
  paintAlertText = (
    context: CanvasRenderingContext2D,
    text: string,
    layout: { alertHeight: number; left: number; top: number; foreground: string },
  ): void => {
    const { alertHeight, left, top, foreground } = layout;
    context.font = "600 18px sans-serif";
    context.textAlign = "left";
    context.textBaseline = "top";
    context.fillStyle = foreground;
    // Measure text after setting its font.
    const wrapped = lines(context, text, 364 - left),
      maxLines = Math.max(1, Math.floor((alertHeight - 18) / 22)),
      textLines = wrapped.slice(0, maxLines);
    if (wrapped.length > textLines.length) {
      const last = textLines.length - 1;
      textLines[last] = `${textLines[last]?.slice(0, -1) ?? ""}…`;
    }
    for (const [index, line] of textLines.entries()) {
      context.fillText(line, left, top + 18 + index * 22);
    }
  },
  paintGraphic = async (
    context: CanvasRenderingContext2D,
    graphic: NonNullable<OverlayFrame["alerts"][number]["instruction"]>,
    layout: { alertHeight: number; top: number; northLabel: string; scale: number },
  ): Promise<number> => {
    const { alertHeight, top, northLabel, scale } = layout;
    const arena = document.createElement("canvas"),
      size = Math.min(112, Math.max(1, alertHeight - 30));
    // Preserve paint order when images decode asynchronously.
    await drawInstruction(
      arena,
      graphic,
      northLabel,
      Math.max(globalThis.devicePixelRatio || 1, scale / 100),
    );
    context.fillStyle = "#0f172a";
    context.fillRect(10, top + 15, size, size);
    context.drawImage(arena, 10, top + 15, size, size);
    return size + 24;
  },
  paintAlert = async (
    context: CanvasRenderingContext2D,
    alert: OverlayFrame["alerts"][number],
    layout: { alertHeight: number; top: number; overlay: OverlayFrame },
  ): Promise<void> => {
    const { alertHeight, top, overlay } = layout,
      palette = presentation.palettes[overlay.style];
    context.fillStyle = palette.background;
    context.fillRect(0, top, 380, alertHeight);
    if (alert.severity !== undefined) {
      context.fillStyle = palette.severity[alert.severity];
      context.fillRect(0, top, 4, alertHeight);
    }
    const left =
      alert.instruction === undefined
        ? 16
        : await paintGraphic(context, alert.instruction, {
            alertHeight,
            northLabel: overlay.northLabel,
            scale: overlay.scale,
            top,
          });
    paintAlertText(context, alert.text, { alertHeight, foreground: palette.foreground, left, top });
  },
  // Canvas operations must remain in paint order.
  drawOverlay = async (canvas: HTMLCanvasElement, overlay: OverlayFrame): Promise<void> => {
    const context = canvas.getContext("2d"),
      palette = presentation.palettes[overlay.style];
    if (context === null) {
      throw new Error("Canvas is unavailable");
    }
    canvas.width = (380 * overlay.scale) / 100;
    canvas.height = (440 * overlay.scale) / 100;
    context.scale(overlay.scale / 100, overlay.scale / 100);
    context.clearRect(0, 0, 380, 440);
    const compact = overlay.timelineDensity === "compact",
      rowHeight = compact ? 24 : 28,
      fontSize = compact ? 12 : 14,
      visible = fitAlerts(overlay),
      reserved = visible.reduce((total, alert) => total + minimumHeight(alert), 0),
      budget = Math.min(timelineLayout.maximumHeight, 440 - 22 - reserved),
      timeline = overlay.timeline.slice(0, Math.floor(budget / rowHeight)),
      alertTop = timeline.length * rowHeight + 22,
      extraHeight = Math.max(0, 440 - alertTop - reserved) / Math.max(1, visible.length);
    paintTimeline(context, timeline, { fontSize, palette, rowHeight });
    let top = alertTop;
    for (const alert of visible) {
      const alertHeight = Math.min(142, minimumHeight(alert) + extraHeight);
      // Images must complete in paint order.
      // oxlint-disable-next-line no-await-in-loop
      await paintAlert(context, alert, { alertHeight, overlay, top });
      top += alertHeight;
    }
  };

export { drawOverlay };
