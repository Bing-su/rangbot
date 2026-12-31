// Delays are relative to receipt. A shorter cast or effect warns immediately.
let remaining = (durationMs, leadMs) => Math.max(0.0, durationMs -. leadMs)

type cast = {castTimeMs: float}
type castContext = {event: cast}
type effect = {durationMs: float}
type effectContext = {event: effect}

let beforeCastEnds = leadMs => ({event}: castContext) => remaining(event.castTimeMs, leadMs)

let beforeEffectExpires = leadMs => ({event}: effectContext) => remaining(event.durationMs, leadMs)

type clock = CastEnd | EffectExpiry
type deadline = {clock: clock, leadMs: float}
@unboxed
type delay<'context, 'kind> =
  | Fixed(float)
  | Computed('context => float)
  | Relative(deadline)
