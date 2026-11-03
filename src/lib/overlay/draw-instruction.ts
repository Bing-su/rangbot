import type { instructionSchema as instruction } from "$src/engine/instruction";
import type { z } from "zod";

import { drawArena } from "./draw-arena";

type Instruction = z.infer<typeof instruction>;
type Element = Extract<Instruction, { kind: "canvasScene" }>["elements"][number];

// Scene coordinates use a normalized 112px square.
const size = 112,
  roleColors = { danger: "#ef4444", neutral: "#f8fafc", safe: "#86d4bb" } as const,
  imageCache = new Map<string, Promise<HTMLImageElement>>(),
  northPosition = { bottom: [56, 104], left: [8, 56], right: [104, 56], top: [56, 8] } as const,
  decodeImage = async (source: string) => {
    const image = new Image();
    image.src = source;
    await image.decode();
    if (image.naturalWidth > 2048 || image.naturalHeight > 2048) {
      throw new Error("Instruction image is too large");
    }
    return image;
  },
  // Share in-flight decoding and allow a failed image to be retried.
  loadImage = async (source: string) => {
    let pending = imageCache.get(source);
    if (pending === undefined) {
      if (imageCache.size >= 32) {
        const oldest = imageCache.keys().next().value;
        if (oldest !== undefined) {
          imageCache.delete(oldest);
        }
      }
      pending = decodeImage(source);
      imageCache.set(source, pending);
    }
    try {
      return await pending;
    } catch (error) {
      if (imageCache.get(source) === pending) {
        imageCache.delete(source);
      }
      throw error;
    }
  },
  paintRect = (
    context: CanvasRenderingContext2D,
    element: Extract<Element, { kind: "rect" }>,
  ): void => {
    context.fillStyle = element.color;
    context.fillRect(
      element.x * size,
      element.y * size,
      element.width * size,
      element.height * size,
    );
  },
  paintCircle = (
    context: CanvasRenderingContext2D,
    element: Extract<Element, { kind: "circle" }>,
  ): void => {
    context.fillStyle = element.color;
    context.beginPath();
    context.arc(element.x * size, element.y * size, element.radius * size, 0, Math.PI * 2);
    context.fill();
  },
  paintLine = (
    context: CanvasRenderingContext2D,
    element: Extract<Element, { kind: "line" }>,
  ): void => {
    context.strokeStyle = element.color;
    context.lineWidth = element.width * size;
    context.beginPath();
    context.moveTo(element.from.x * size, element.from.y * size);
    context.lineTo(element.to.x * size, element.to.y * size);
    context.stroke();
  },
  paintPolygon = (
    context: CanvasRenderingContext2D,
    element: Extract<Element, { kind: "polygon" }>,
  ): void => {
    context.fillStyle = element.color;
    context.beginPath();
    for (const [index, point] of element.points.entries()) {
      if (index === 0) {
        context.moveTo(point.x * size, point.y * size);
      } else {
        context.lineTo(point.x * size, point.y * size);
      }
    }
    context.closePath();
    context.fill();
  },
  paintSector = (
    context: CanvasRenderingContext2D,
    element: Extract<Element, { kind: "sector" }>,
  ): void => {
    const start = (element.startDegrees * Math.PI) / 180 - Math.PI / 2;
    let end = (element.endDegrees * Math.PI) / 180 - Math.PI / 2;
    if (end <= start) {
      end += Math.PI * 2;
    }
    context.fillStyle = roleColors[element.role];
    context.beginPath();
    context.moveTo(element.center.x * size, element.center.y * size);
    context.arc(
      element.center.x * size,
      element.center.y * size,
      element.radius * size,
      start,
      end,
    );
    context.closePath();
    context.fill();
  },
  paintImage = (
    context: CanvasRenderingContext2D,
    element: Extract<Element, { kind: "image" }>,
    image: HTMLImageElement | undefined,
  ): void => {
    if (image === undefined) {
      throw new Error("Instruction image unavailable");
    }
    context.drawImage(
      image,
      element.x * size,
      element.y * size,
      element.width * size,
      element.height * size,
    );
  },
  paintMarker = (
    context: CanvasRenderingContext2D,
    element: Extract<Element, { kind: "marker" }>,
  ): void => {
    context.fillStyle = roleColors[element.role];
    context.beginPath();
    context.arc(
      element.position.x * size,
      element.position.y * size,
      element.radius * size,
      0,
      Math.PI * 2,
    );
    context.fill();
    if (element.label !== undefined) {
      context.fillStyle = "#0f172a";
      context.font = `700 ${Math.min(18, element.radius * size)}px sans-serif`;
      context.textAlign = "center";
      context.textBaseline = "middle";
      context.fillText(
        element.label,
        element.position.x * size,
        element.position.y * size,
        element.radius * size * 1.6,
      );
    }
  },
  paintArrow = (
    context: CanvasRenderingContext2D,
    last: { x: number; y: number },
    previous: { x: number; y: number },
  ): void => {
    // The arrow follows the final segment of the path.
    const angle = Math.atan2(last.y - previous.y, last.x - previous.x),
      arrowLength = size * 0.09;
    context.beginPath();
    context.moveTo(last.x * size, last.y * size);
    context.lineTo(
      last.x * size - arrowLength * Math.cos(angle - Math.PI / 6),
      last.y * size - arrowLength * Math.sin(angle - Math.PI / 6),
    );
    context.moveTo(last.x * size, last.y * size);
    context.lineTo(
      last.x * size - arrowLength * Math.cos(angle + Math.PI / 6),
      last.y * size - arrowLength * Math.sin(angle + Math.PI / 6),
    );
    context.stroke();
  },
  paintPath = (
    context: CanvasRenderingContext2D,
    element: Extract<Element, { kind: "path" }>,
  ): void => {
    const [first] = element.points,
      last = element.points.at(-1),
      previous = element.points.at(-2);
    if (first === undefined || last === undefined || previous === undefined) {
      throw new Error("Invalid path");
    }
    context.strokeStyle = roleColors[element.role];
    context.lineWidth = element.width * size;
    context.lineJoin = "round";
    context.lineCap = "round";
    context.beginPath();
    context.moveTo(first.x * size, first.y * size);
    for (const point of element.points.slice(1)) {
      context.lineTo(point.x * size, point.y * size);
    }
    context.stroke();
    paintArrow(context, last, previous);
  },
  // Commands are drawn in author-provided order so overlaps are predictable.
  drawElement = (
    context: CanvasRenderingContext2D,
    element: Element,
    image: HTMLImageElement | undefined,
  ) => {
    switch (element.kind) {
      case "rect":
        return paintRect(context, element);
      case "circle":
        return paintCircle(context, element);
      case "line":
        return paintLine(context, element);
      case "polygon":
        return paintPolygon(context, element);
      case "sector":
        return paintSector(context, element);
      case "image":
        return paintImage(context, element, image);
      case "marker":
        return paintMarker(context, element);
      case "path":
        return paintPath(context, element);
      default:
        throw new Error("Unsupported scene element");
    }
  },
  // A scene is committed only after all of its local images decode.
  drawInstruction = async (
    canvas: HTMLCanvasElement,
    instruction: Instruction,
    northLabel: string,
    pixelRatio = globalThis.devicePixelRatio || 1,
  ): Promise<void> => {
    if (instruction.kind === "arenaGrid3x3") {
      drawArena(canvas, instruction, northLabel, pixelRatio);
      return;
    }
    const images = await Promise.all(
        instruction.elements.map(async (element) => {
          if (element.kind === "image") {
            return loadImage(element.src);
          }
          return undefined;
        }),
      ),
      scale = pixelRatio,
      context = canvas.getContext("2d");
    if (context === null) {
      throw new Error("Canvas is unavailable");
    }
    canvas.width = size * scale;
    canvas.height = size * scale;
    context.scale(scale, scale);
    for (const [index, element] of instruction.elements.entries()) {
      context.save();
      drawElement(context, element, images[index]);
      context.restore();
    }
    if (instruction.reference.kind === "arena") {
      const position = northPosition[instruction.reference.north];
      context.fillStyle = "#f8fafc";
      context.font = "600 12px sans-serif";
      context.textAlign = "center";
      context.textBaseline = "middle";
      context.fillText(northLabel, position[0], position[1]);
    }
  };

export { drawInstruction };
