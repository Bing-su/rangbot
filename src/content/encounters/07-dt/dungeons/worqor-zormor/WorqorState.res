type coldFeat = {
  cleaves: dict<Null.t<string>>,
  tethers: array<string>,
  followup: array<string>,
}
let emptyColdFeat = () => {cleaves: Dict.make(), tethers: [], followup: []}

type state = {
  fluffleCount: Null.t<int>,
  coldFeat: coldFeat,
  storm: Null.t<bool>,
  seenFire: bool,
  seenWater: bool,
  pastFirstTiles: bool,
}

let initialState = () => {
  fluffleCount: Null.null,
  coldFeat: emptyColdFeat(),
  storm: Null.null,
  seenFire: false,
  seenWater: false,
  pastFirstTiles: false,
}
