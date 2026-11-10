import type { OverlayFrame } from "./overlay-frame";

export function alertCountdown(
  alert: OverlayFrame["alerts"][number],
  ageMs: number,
  language = "en",
): string | undefined {
  if (alert.countdownRemainingMs === undefined) {
    return undefined;
  }
  const remainingMs = Math.max(0, alert.countdownRemainingMs - ageMs);
  return (remainingMs / 1000).toLocaleString(language, {
    minimumFractionDigits: 1,
    maximumFractionDigits: 1,
    useGrouping: false,
  });
}
