// Keep the backing store between animation frames; shared RGBA transport reads pixels each frame.
const canvasContext = (
  canvas: DrawingCanvas,
  width: number,
  height: number,
  scale: number,
): DrawingContext => {
  const pixelsWide = Math.round(width * scale),
    pixelsHigh = Math.max(1, Math.round(height * scale));
  if (canvas.width !== pixelsWide) {
    canvas.width = pixelsWide;
  }
  if (canvas.height !== pixelsHigh) {
    canvas.height = pixelsHigh;
  }
  const context = canvas.getContext("2d", { willReadFrequently: true });
  if (context === null) {
    throw new Error("Canvas is unavailable");
  }
  context.resetTransform();
  context.clearRect(0, 0, canvas.width, canvas.height);
  context.scale(scale, scale);
  return context;
};

export { canvasContext };
type DrawingContext = Pick<
  CanvasRenderingContext2D,
  | "arc"
  | "beginPath"
  | "clearRect"
  | "closePath"
  | "drawImage"
  | "fill"
  | "fillRect"
  | "fillStyle"
  | "fillText"
  | "font"
  | "globalAlpha"
  | "globalCompositeOperation"
  | "lineCap"
  | "lineJoin"
  | "lineTo"
  | "lineWidth"
  | "moveTo"
  | "resetTransform"
  | "restore"
  | "roundRect"
  | "save"
  | "scale"
  | "stroke"
  | "strokeRect"
  | "strokeStyle"
  | "strokeText"
  | "textAlign"
  | "textBaseline"
  | "translate"
> & {
  measureText(text: string): Pick<TextMetrics, "width">;
};

interface DrawingCanvas {
  width: number;
  height: number;
  getContext(kind: "2d", options?: CanvasRenderingContext2DSettings): DrawingContext | null;
}

export type { DrawingCanvas, DrawingContext };
