@val @scope("Math") external maximum: (float, float) => float = "max"

// Delays are relative to receipt. A shorter cast or effect warns immediately.
let remaining = (durationMs, leadMs) => maximum(0.0, durationMs -. leadMs)

type cast = {castTimeMs: float}
type castContext = {event: cast}
type effect = {durationMs: float}
type effectContext = {event: effect}

let beforeCastEnds = leadMs => ({event}: castContext) => remaining(event.castTimeMs, leadMs)

let beforeEffectExpires = leadMs => ({event}: effectContext) => remaining(event.durationMs, leadMs)
