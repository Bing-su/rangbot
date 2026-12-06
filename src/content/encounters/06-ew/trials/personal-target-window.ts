export type PersonalTargetWindow = { startedAtMs: number; onSelf: boolean };

export function collectPersonalTarget(
  current: PersonalTargetWindow | null,
  nowMs: number,
  onSelf: boolean,
  { collectMs, suppressMs }: { collectMs: number; suppressMs: number },
): PersonalTargetWindow {
  if (current === null || nowMs - current.startedAtMs >= suppressMs) {
    return { startedAtMs: nowMs, onSelf };
  }
  if (onSelf && !current.onSelf && nowMs - current.startedAtMs <= collectMs) {
    return { ...current, onSelf: true };
  }
  return current;
}
