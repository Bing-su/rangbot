import type session from "../engine/session";

type ArenaInstruction = Extract<
  NonNullable<ReturnType<typeof session.create>["alerts"][number]["instruction"]>,
  { kind: "arenaGrid3x3" }
>;

/* oxlint-disable no-magic-numbers -- Coordinates describe a 112px diagram and its 3×3 grid. */
const size = 112,
  gridStart = 20,
  cellSize = 24,
  northPosition = {
    bottom: [56, 104],
    left: [8, 56],
    right: [104, 56],
    top: [56, 8],
  } as const,
  drawCells = (context: CanvasRenderingContext2D, instruction: ArenaInstruction) => {
    for (let row = 0; row < 3; row += 1) {
      for (let column = 0; column < 3; column += 1) {
        context.fillStyle = "#25373e";
        if (row === instruction.row && column === instruction.column) {
          context.fillStyle = "#86d4bb";
        }
        context.fillRect(
          gridStart + column * cellSize,
          gridStart + row * cellSize,
          cellSize - 2,
          cellSize - 2,
        );
      }
    }
  },
  drawNorth = (
    context: CanvasRenderingContext2D,
    instruction: ArenaInstruction,
    northLabel: string,
  ) => {
    const position = northPosition[instruction.north];
    context.fillStyle = "#f8fafc";
    context.font = "600 12px sans-serif";
    context.textAlign = "center";
    context.textBaseline = "middle";
    context.fillText(northLabel, position[0], position[1]);
  },
  // Allow the overlay to request enough pixels for its selected window scale.
  // oxlint-disable-next-line max-params
  drawArena = (
    canvas: HTMLCanvasElement,
    instruction: ArenaInstruction,
    northLabel: string,
    scale = window.devicePixelRatio || 1,
  ) => {
    const context = canvas.getContext("2d");
    if (context === null) {
      throw new Error("Canvas is unavailable");
    }
    canvas.width = size * scale;
    canvas.height = size * scale;
    context.scale(scale, scale);
    drawCells(context, instruction);
    drawNorth(context, instruction, northLabel);
  };

export default drawArena;
