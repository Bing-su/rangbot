// Keep the backing store between animation frames; shared RGBA transport reads pixels each frame.
const canvasContext = (
  canvas: HTMLCanvasElement,
  width: number,
  height: number,
  scale: number,
): CanvasRenderingContext2D => {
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
