type state = {
  fluffleCount: Null.t<int>,
  cleaves: dict<Null.t<string>>,
  tethers: array<string>,
  followup: array<string>,
  storm: Null.t<bool>,
  seenFire: bool,
  seenWater: bool,
  pastFirstTiles: bool,
}

let initialState = () => {
  fluffleCount: Null.null,
  cleaves: Dict.make(),
  tethers: [],
  followup: [],
  storm: Null.null,
  seenFire: false,
  seenWater: false,
  pastFirstTiles: false,
}
