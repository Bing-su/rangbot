import { alertCountdown } from "./alert-countdown";
import type { OverlayFrame } from "./overlay-frame";

type SurfacePlan = {
  empty: boolean;
  animated: boolean;
  nextChangeMs: number | undefined;
  refreshMs: number;
  key: string;
};

// Keep static alerts asleep; countdowns wake only to update their numeric label.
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
    countdownActive = alerts.some(
      (alert) => alert.countdownRemainingMs !== undefined && alert.countdownRemainingMs > age,
    ),
    expirations = positioning
      ? []
      : alerts.flatMap((alert) =>
          alert.remainingMs === undefined ? [] : [alert.remainingMs - age],
        ),
    changes = positioning ? [] : [...expirations, ...(countdownActive ? [100] : [])];
  return {
    empty,
    refreshMs: empty || positioning ? Infinity : 1000,
    animated: surface === "timeline" && !positioning && !empty,
    nextChangeMs: surface === "alerts" && changes.length > 0 ? Math.min(...changes) : undefined,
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
          ? alerts.map((alert) =>
              Object.assign({}, alert, {
                remainingMs: undefined,
                countdownRemainingMs: undefined,
                countdown: alertCountdown(alert, age, frame.language),
              }),
            )
          : frame.timeline,
      title: surface === "timeline" ? frame.title : undefined,
      density: surface === "timeline" ? frame.timelineDensity : undefined,
    }),
  };
};

export { surfacePlan };
