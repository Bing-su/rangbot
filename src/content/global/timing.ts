// Delays remain relative to receipt; a shorter cast/effect warns immediately.
export function beforeEffectExpires(leadMs: number) {
  return ({ event }: { event: { durationMs: number } }): number =>
    Math.max(0, event.durationMs - leadMs);
}

export function beforeCastEnds(leadMs: number) {
  return ({ event }: { event: { castTimeMs: number } }): number =>
    Math.max(0, event.castTimeMs - leadMs);
}
