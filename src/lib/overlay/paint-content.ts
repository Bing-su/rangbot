import { type DrawingCanvas, type DrawingContext, canvasContext } from "./canvas-context";

const layers = new WeakMap<DrawingCanvas, HTMLCanvasElement>(),
  paintContent = (
    canvas: DrawingCanvas,
    target: DrawingContext,
    scale: number,
    opacity: number,
    paint: (context: DrawingContext) => void,
  ): void => {
    if (opacity === 0) {
      return;
    }
    if (opacity === 100) {
      paint(target);
      return;
    }
    let layer = layers.get(canvas);
    if (layer === undefined) {
      layer = document.createElement("canvas");
      layers.set(canvas, layer);
    }
    const width = canvas.width / scale,
      height = canvas.height / scale;
    // Fade the completed layer once so overlapping glyph outlines and bars do not become darker.
    paint(canvasContext(layer, width, height, scale));
    target.globalAlpha = opacity / 100;
    target.drawImage(layer, 0, 0, width, height);
    target.globalAlpha = 1;
  };

export { paintContent };
