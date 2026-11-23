import { instructionNorthSchema } from "$src/engine/instruction";
import type { Instruction } from "$src/engine/instruction";
import { z } from "zod";

const gridIndex = z.int().min(0).max(2),
  cellSchema = z.strictObject({ row: gridIndex, column: gridIndex, north: instructionNorthSchema }),
  // The preset preserves the spacing and inset outline of the original 112-unit grid.
  diagramSize = 112,
  gridStart = 20,
  cellStride = 24,
  northArrow = {
    top: [
      [56, 14],
      [60, 19],
      [52, 19],
    ],
    right: [
      [98, 56],
      [93, 60],
      [93, 52],
    ],
    bottom: [
      [56, 98],
      [52, 93],
      [60, 93],
    ],
    left: [
      [14, 56],
      [19, 52],
      [19, 60],
    ],
  } as const,
  square = (
    x: number,
    y: number,
    size: number,
    color: string,
  ): Instruction["elements"][number] => ({
    kind: "rect",
    x: x / diagramSize,
    y: y / diagramSize,
    width: size / diagramSize,
    height: size / diagramSize,
    color,
  });

function arena(
  north: z.infer<typeof instructionNorthSchema>,
  elements: Instruction["elements"],
): Instruction {
  return { reference: { kind: "arena", north }, elements };
}

function screen(elements: Instruction["elements"]): Instruction {
  return { reference: { kind: "screen" }, elements };
}

function grid3x3(cell: z.input<typeof cellSchema>): Instruction {
  const target = cellSchema.parse(cell);
  const elements: Instruction["elements"] = [];

  for (let row = 0; row < 3; row += 1) {
    for (let column = 0; column < 3; column += 1) {
      const x = gridStart + column * cellStride;
      const y = gridStart + row * cellStride;
      const highlighted = row === target.row && column === target.column;
      elements.push(square(x, y, 22, highlighted ? "#86d4bb" : "#25373e"));
      if (highlighted) {
        elements.push(square(x + 1, y + 1, 20, "#f8fafc"), square(x + 3, y + 3, 16, "#86d4bb"));
      }
    }
  }
  elements.push({
    kind: "polygon",
    color: "#f8fafc",
    points: northArrow[target.north].map(([x, y]) => ({ x: x / diagramSize, y: y / diagramSize })),
  });
  return arena(target.north, elements);
}

const diagram = { arena, screen, grid3x3 };

export { diagram };
