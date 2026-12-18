type cardinal = N | E | S | W
type firstLaser =
  | @as("laserSides") Sides | @as("laserMiddle") Middle | @as("unresolved") Unresolved
type sigil = {actorId: string, abilityId: string, x: float}
type eclipse = {flags: array<string>, locations: array<string>, explosions: int}

type state = {
  paradeigmaNumber: int,
  animalLocations: array<string>,
  firebarFlags: Null.t<string>,
  lastSigilDir: Null.t<cardinal>,
  portalRevision: int,
  frontSigils: array<sigil>,
  firstLaser: Null.t<firstLaser>,
  seenAdikia: bool,
  styxCount: int,
  eclipse: eclipse,
}

type context = {state: state}
type mapEvent = {flags: string, location: string}
type mapContext = {state: state, event: mapEvent}
type cast = {abilityId: string}
type castContext = {state: state, event: cast}

let zodiark = "Zodiark"

let emptyEclipse = (): eclipse => {flags: [], locations: [], explosions: 0}
let initialState = () => {
  paradeigmaNumber: 0,
  animalLocations: [],
  firebarFlags: Null.null,
  lastSigilDir: Null.null,
  portalRevision: 0,
  frontSigils: [],
  firstLaser: Null.null,
  seenAdikia: false,
  styxCount: 6,
  eclipse: emptyEclipse(),
}

let cardinalKey = (value: cardinal) => (value :> string)
