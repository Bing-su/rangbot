import drawInstruction from "./draw-instruction";
import type OverlayFrame from "./overlay-frame";
import presentation from "./overlay-presentation";
import timelineLayout from "./timeline-layout";

// These values describe the fixed 380×440 overlay canvas.
// Wrapping needs to measure each character against the current canvas font.
// oxlint-disable-next-line max-statements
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
  // Canvas operations must remain in paint order.
  // oxlint-disable-next-line max-statements
  drawOverlay = async (canvas: HTMLCanvasElement, overlay: OverlayFrame) => {
    const context = canvas.getContext("2d"),
      palette = presentation.palettes[overlay.style];
    if (context === null) {
      throw new Error("Canvas is unavailable");
    }
    canvas.width = (380 * overlay.scale) / 100;
    canvas.height = (440 * overlay.scale) / 100;
    context.scale(overlay.scale / 100, overlay.scale / 100);
    context.clearRect(0, 0, 380, 440);
    let rowHeight = 28,
      fontSize = 14;
    if (overlay.timelineDensity === "compact") {
      rowHeight = 24;
      fontSize = 12;
    }
    // Reserve current alerts before future events, e.g. four text alerts need 180px.
    // oxlint-disable-next-line one-var
    const maxAlerts = 4,
      textHeight = 45,
      graphicHeight = 100,
      visible = overlay.alerts.slice(0, maxAlerts),
      minimumHeight = (alert: OverlayFrame["alerts"][number]) => {
        if (alert.instruction !== undefined) {
          return graphicHeight;
        }
        return textHeight;
      };
    // Include the overflow row in both the height and count budgets.
    // oxlint-disable-next-line one-var
    let hidden = overlay.alerts.length - visible.length;
    while (visible.length > 0) {
      let requiredHeight = visible.reduce((total, alert) => total + minimumHeight(alert), 0),
        requiredRows = visible.length;
      if (hidden > 0) {
        requiredHeight += textHeight;
        requiredRows++;
      }
      if (requiredHeight <= 418 && requiredRows <= maxAlerts) {
        break;
      }
      visible.pop();
      hidden++;
    }
    if (hidden > 0) {
      visible.push({ instruction: undefined, text: overlay.overflowLabel(hidden) });
    }
    // oxlint-disable-next-line one-var
    const reserved = visible.reduce((total, alert) => total + minimumHeight(alert), 0),
      budget = Math.min(timelineLayout.maximumHeight, 440 - 22 - reserved),
      timeline = overlay.timeline.slice(0, Math.floor(budget / rowHeight));
    if (timeline.length > 0) {
      context.fillStyle = palette.background;
      context.fillRect(0, 0, 256, timeline.length * rowHeight + 12);
      context.font = `600 ${fontSize}px sans-serif`;
      context.textBaseline = "middle";
      // Paint the background, progress and text in order for each timeline row.
      // oxlint-disable-next-line max-statements
      timeline.forEach((entry, index) => {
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
      });
    }
    // oxlint-disable-next-line one-var
    const alertTop = timeline.length * rowHeight + 22,
      available = 440 - alertTop,
      extraHeight = Math.max(0, available - reserved) / Math.max(1, visible.length);
    // Advance the drawing cursor after calculating the row budget.
    // oxlint-disable-next-line one-var
    let top = alertTop;
    for (const alert of visible) {
      const alertHeight = Math.min(142, minimumHeight(alert) + extraHeight),
        graphic = alert.instruction;
      context.fillStyle = palette.background;
      context.fillRect(0, top, 380, alertHeight);
      if (alert.severity !== undefined) {
        context.fillStyle = palette.severity[alert.severity];
        context.fillRect(0, top, 4, alertHeight);
      }
      let left = 16;
      if (graphic !== undefined) {
        const arena = document.createElement("canvas"),
          size = Math.min(112, Math.max(1, alertHeight - 30));
        // Preserve paint order when images decode asynchronously.
        // oxlint-disable-next-line no-await-in-loop
        await drawInstruction(
          arena,
          graphic,
          overlay.northLabel,
          Math.max(globalThis.devicePixelRatio || 1, overlay.scale / 100),
        );
        context.fillStyle = "#0f172a";
        context.fillRect(10, top + 15, size, size);
        context.drawImage(arena, 10, top + 15, size, size);
        left = size + 24;
      }
      context.font = "600 18px sans-serif";
      context.textAlign = "left";
      context.textBaseline = "top";
      context.fillStyle = palette.foreground;
      // Measure text after setting its font.
      // oxlint-disable-next-line one-var
      const wrapped = lines(context, alert.text, 364 - left),
        maxLines = Math.max(1, Math.floor((alertHeight - 18) / 22)),
        textLines = wrapped.slice(0, maxLines);
      if (wrapped.length > textLines.length) {
        const last = textLines.length - 1;
        textLines[last] = `${textLines[last]?.slice(0, -1) ?? ""}…`;
      }
      textLines.forEach((line, index) => context.fillText(line, left, top + 18 + index * 22));
      top += alertHeight;
    }
  };

export default drawOverlay;
