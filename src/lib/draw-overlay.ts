import type session from "../engine/session";
import drawInstruction from "./draw-instruction";

type Instruction = NonNullable<ReturnType<typeof session.create>["alerts"][number]["instruction"]>;
interface Overlay {
  alert: { instruction: Instruction | undefined; text: string } | undefined;
  northLabel: string;
  timeline: { label: string; remaining: string }[];
}

/* oxlint-disable no-magic-numbers -- These values describe the fixed 380×440 overlay canvas. */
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
  drawOverlay = async (canvas: HTMLCanvasElement, overlay: Overlay) => {
    const context = canvas.getContext("2d");
    if (context === null) {
      throw new Error("Canvas is unavailable");
    }
    canvas.width = 380;
    canvas.height = 440;
    context.clearRect(0, 0, canvas.width, canvas.height);
    if (overlay.timeline.length > 0) {
      context.fillStyle = "#f8fafc";
      context.fillRect(0, 0, 380, overlay.timeline.length * 38 + 12);
      context.font = "600 16px sans-serif";
      context.textBaseline = "middle";
      overlay.timeline.forEach((entry, index) => {
        const top = 6 + index * 38;
        context.fillStyle = "#e2e8f0";
        context.fillRect(6, top, 368, 34);
        context.fillStyle = "#0f172a";
        context.textAlign = "left";
        context.fillText(entry.label, 16, top + 17, 275);
        context.textAlign = "right";
        context.fillText(entry.remaining, 362, top + 17, 62);
      });
    }
    if (overlay.alert !== undefined) {
      const top = overlay.timeline.length * 38 + 22,
        graphic = overlay.alert.instruction;
      context.fillStyle = "#f8fafc";
      context.fillRect(0, top, 380, 142);
      let left = 16;
      if (graphic !== undefined) {
        const arena = document.createElement("canvas");
        await drawInstruction(arena, graphic, overlay.northLabel);
        context.fillStyle = "#0f172a";
        context.fillRect(10, top + 15, 112, 112);
        context.drawImage(arena, 10, top + 15, 112, 112);
        left = 136;
      }
      context.font = "600 18px sans-serif";
      context.textAlign = "left";
      context.textBaseline = "top";
      context.fillStyle = "#0f172a";
      // Measure text after setting its font.
      // oxlint-disable-next-line one-var
      const wrapped = lines(context, overlay.alert.text, 364 - left),
        textLines = wrapped.slice(0, 5);
      if (wrapped.length > textLines.length) {
        textLines[4] = `${textLines[4]?.slice(0, -1) ?? ""}…`;
      }
      textLines.forEach((line, index) => context.fillText(line, left, top + 18 + index * 22));
    }
  };

export default drawOverlay;
