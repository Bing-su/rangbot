import type { DrawingCanvas } from "./canvas-context";
import { drawAlerts } from "./draw-alerts";
import { drawTimeline } from "./draw-timeline";
import type { OverlayFrame } from "./overlay-frame";
import { type IconLoader, loadIcon } from "./overlay-icons";

// Both preview and live output use the same surface renderers.
const createOverlayRenderer =
  (iconLoader: IconLoader) =>
  async (
    canvas: DrawingCanvas,
    frame: OverlayFrame,
    surface: "timeline" | "alerts" = "timeline",
  ): Promise<boolean> => {
    const failed = await (surface === "timeline"
      ? drawTimeline(canvas, frame, iconLoader)
      : drawAlerts(canvas, frame, iconLoader));
    if (frame.positioning === true) {
      const context = canvas.getContext("2d");
      if (context === null) {
        throw new Error("Canvas is unavailable");
      }
      // Alpha on otherwise empty margins makes native resize edges and the drag surface hittable.
      context.resetTransform();
      context.globalCompositeOperation = "destination-over";
      context.fillStyle = "rgba(40,55,65,0.16)";
      context.fillRect(0, 0, canvas.width, canvas.height);
      context.globalCompositeOperation = "source-over";
      context.strokeStyle = "#227a83";
      context.lineWidth = 2;
      context.strokeRect(1, 1, canvas.width - 2, canvas.height - 2);
    }
    return failed;
  };

const drawOverlay = createOverlayRenderer(loadIcon);

export { createOverlayRenderer, drawOverlay };
