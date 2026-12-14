import type { DrawingContext } from "./canvas-context";
import type { OverlayFrame, TimelineRow } from "./overlay-frame";

type Entry = TimelineRow;

type Paint = {
  context: DrawingContext;
  frame: OverlayFrame;
  foreground: string;
  muted: string;
  width: number;
  stackedLabel?: ((entry: Entry) => string[] | undefined) | undefined;
};

const isTransition = (icon: Entry["icon"]): boolean =>
  icon === "structure.selected" || icon === "structure.loop" || icon === "structure.merge";

const ellipsize = (context: DrawingContext, value: string, width: number): string => {
  const letters = Array.from(value);
  while (
    letters.length > 0 &&
    context.measureText(`${letters.join("").trimEnd()}…`).width > width
  ) {
    letters.pop();
  }
  return `${letters.join("").trimEnd()}…`;
};

const paintCountdown = (
  context: DrawingContext,
  text: string,
  font: string,
  right: number,
  y: number,
): void => {
  context.textAlign = "right";
  context.font = font;
  context.fillText(text, right, y);
  context.textAlign = "left";
};

export { isTransition, ellipsize, paintCountdown };
export type { Paint };
