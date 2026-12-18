type seal = | @as("fire") Fire | @as("wind") Wind | @as("thunder") Thunder | @as("rain") Rain
type kasumi = {first: Null.t<string>}
type state = {
  seals: array<seal>,
  tatami: array<string>,
  kasumi: Null.t<kasumi>,
  summon: Null.t<string>,
  thralls: PositionEvidence.actorsForPosition,
  piped: bool,
}

let initialState = (): state => {
  seals: [],
  tatami: [],
  kasumi: Null.null,
  summon: Null.null,
  thralls: [],
  piped: false,
}
