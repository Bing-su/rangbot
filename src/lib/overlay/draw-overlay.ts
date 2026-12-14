import type { DrawingCanvas } from "./canvas-context";
import { drawAlerts } from "./draw-alerts";
import { drawTimeline } from "./draw-timeline";
import type { OverlayFrame } from "./overlay-frame";
import { type IconLoader, loadIcon } from "./overlay-icons";
import type { TimelineViewport } from "./timeline-layout";
// oxlint-disable-next-line import/no-unassigned-import -- Standalone previews also need the overlay typeface.
import "@fontsource-variable/inter";

// oxlint-disable-next-line import/no-unassigned-import -- Registers the tabular face for Canvas.
import "./overlay-font.css";

// Both preview and live output use the same surface renderers.
const createOverlayRenderer =
  (iconLoader: IconLoader) =>
  async (
    canvas: DrawingCanvas,
    frame: OverlayFrame,
    surface: "timeline" | "alerts" = "timeline",
    options?: {
      viewport?: TimelineViewport | undefined;
      current: () => boolean;
    },
  ): Promise<boolean> => {
    const failed = await (surface === "timeline"
      ? drawTimeline(canvas, frame, iconLoader, options?.viewport, options?.current)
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

const renderOverlay = createOverlayRenderer(loadIcon);
let fontsReady: Promise<PromiseSettledResult<FontFace[]>[]> | undefined;
async function prepareOverlayFonts(): Promise<void> {
  fontsReady ??= Promise.allSettled([
    document.fonts.load('600 14px "Inter Variable"'),
    document.fonts.load('600 14px "Inter Tabular"'),
    document.fonts.load('700 14px "Inter Variable"'),
    document.fonts.load('700 14px "Inter Tabular"'),
  ]);
  await fontsReady;
}
const drawOverlay: typeof renderOverlay = async (...args) => {
  await prepareOverlayFonts();
  return renderOverlay(...args);
};

export { createOverlayRenderer, drawOverlay, prepareOverlayFonts };
