import type { OverlayFrame } from "./overlay-frame";

type Alert = OverlayFrame["alerts"][number];

const severityOrder = { alarm: 0, alert: 1, info: 2 };

function sameVisibleAction(prior: Alert, alert: Alert) {
  if (
    prior.actionKey === undefined ||
    prior.actionKey !== alert.actionKey ||
    prior.issuedAtMs === undefined ||
    prior.issuedAtMs !== alert.issuedAtMs
  ) {
    return false;
  }
  // A diagram can illustrate text-only guidance for the same action at the same instant.
  return (
    prior.instruction === undefined ||
    alert.instruction === undefined ||
    JSON.stringify(prior.instruction) === JSON.stringify(alert.instruction)
  );
}

function visibleAlerts(frame: OverlayFrame): Alert[] {
  const active = frame.alerts
    .filter(
      (alert) => alert.remainingMs === undefined || alert.remainingMs > (frame.timeOffsetMs ?? 0),
    )
    // Sort a filtered copy without changing the engine output.
    // oxlint-disable-next-line unicorn/no-array-sort
    .sort(
      (left, right) =>
        severityOrder[left.severity ?? "info"] - severityOrder[right.severity ?? "info"],
    );
  const result: Alert[] = [];
  for (const alert of active) {
    const duplicate = result.findIndex((prior) => sameVisibleAction(prior, alert));
    const prior = result[duplicate];
    if (prior === undefined) {
      result.push(alert);
    } else if (prior.instruction === undefined && alert.instruction !== undefined) {
      result[duplicate] = {
        ...prior,
        instruction: alert.instruction,
        icon: prior.icon ?? alert.icon,
      };
    }
  }
  return result;
}

export { severityOrder, visibleAlerts };
