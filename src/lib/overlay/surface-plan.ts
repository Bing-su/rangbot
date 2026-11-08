import type { OverlayFrame } from "./overlay-frame";

type SurfacePlan = {
  empty: boolean;
  animated: boolean;
  nextChangeMs: number | undefined;
  refreshMs: number;
  key: string;
};

// Describe visible data, not pixels; elapsed alert lifetimes only change the image at expiry.
const surfacePlan = (
  surface: "timeline" | "alerts",
  frame: OverlayFrame,
  age: number,
  positioning: boolean,
): SurfacePlan => {
  const alerts = frame.alerts.filter(
      (alert) => alert.remainingMs === undefined || alert.remainingMs > age,
    ),
    empty =
      surface === "timeline"
        ? frame.timelineVisible === false ||
          (frame.timeline.length === 0 && frame.title === undefined)
        : alerts.length === 0,
    expirations = positioning
      ? []
      : alerts.flatMap((alert) =>
          alert.remainingMs === undefined ? [] : [alert.remainingMs - age],
        );
  return {
    empty,
    refreshMs: empty || positioning ? Infinity : 1000,
    animated: surface === "timeline" && !positioning && !empty,
    nextChangeMs:
      surface === "alerts" && expirations.length > 0 ? Math.min(...expirations) : undefined,
    key: JSON.stringify({
      empty,
      positioning: frame.positioning,
      size: frame.surfaceSizes[surface],
      opacity: frame.surfaceOpacity[surface],
      scale: frame.scale,
      style: frame.style,
      maximumHeight: frame.maximumHeight,
      language: frame.language,
      northLabel: frame.northLabel,
      overflow: frame.overflowLabel(alerts.length),
      content:
        surface === "alerts"
          ? alerts.map(({ remainingMs: _remainingMs, ...alert }) => alert)
          : frame.timeline,
      title: surface === "timeline" ? frame.title : undefined,
      density: surface === "timeline" ? frame.timelineDensity : undefined,
    }),
  };
};

export { surfacePlan };
