import type { DrawingContext } from "./canvas-context";

function wrapText(
  context: DrawingContext,
  text: string,
  availableWidth: number,
  firstLineInset = 0,
): string[] {
  const lines: string[] = [];
  let current = "";
  for (const character of text) {
    if (character === "\n") {
      lines.push(current.trimEnd());
      current = "";
      continue;
    }
    const width = availableWidth - (lines.length === 0 ? firstLineInset : 0);
    if (current !== "" && context.measureText(current + character).width > width) {
      const space = current.lastIndexOf(" ");
      if (space > 0 && character !== " ") {
        lines.push(current.slice(0, space));
        current = current.slice(space + 1);
      } else {
        lines.push(current.trimEnd());
        current = "";
      }
    }
    if (current !== "" || character !== " ") {
      current += character;
    }
  }
  if (current !== "") {
    lines.push(current);
  }
  return lines;
}

export { wrapText };
