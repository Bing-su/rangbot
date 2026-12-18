open EncounterDefinition
module Fight = HephaistosSavageState
type state = Fight.state
type context = Fight.context
let source = Fight.source

@val @scope("Number") external parseInt: (string, int) => int = "parseInt"

let imperfect = Map.fromArray([("D02", "alpha"), ("D03", "beta"), ("D04", "gamma")])
let perfected = Map.fromArray([("D05", "alpha"), ("D06", "beta"), ("D07", "gamma")])
let splices = Map.fromArray([("D11", "solo"), ("D12", "multi"), ("D13", "super")])
let assignmentEffects = ["D02", "D03", "D04", "D11", "D12", "D13"]
let conceptEffects =
  assignmentEffects->Array.concat([
    "D05",
    "D06",
    "D07",
    "D09",
    "D0A",
    "D0B",
    "D0C",
    "D0D",
    "D0E",
    "D0F",
    "D10",
  ])
let letters = ["alpha", "beta", "gamma"]
let channel: mapMatch = {flags: One("00020001")}
let info = {severity: Info}

let colorLetters = color =>
  switch color {
  | "green" => ["alpha", "beta"]
  | "blue" => ["alpha", "gamma"]
  | "purple" => ["beta", "gamma"]
  | _ => []
  }

let assignment = (concept, splice) =>
  switch (concept, splice) {
  | (Some(concept), _) if concept->String.startsWith("short-") =>
    Some(authoredAlert("concept." ++ concept, ~options={severity: Alarm}))
  | (Some(concept), Some(splice)) if concept->String.startsWith("long-") =>
    Some(
      authoredAlert("conceptSplice", ~options={values: dict{"concept": concept, "splice": splice}}),
    )
  | (Some(concept), None) if concept->String.startsWith("long-") =>
    Some(authoredAlert("concept." ++ concept))
  | (_, Some(splice)) => Some(authoredAlert("splice." ++ splice, ~options=info))
  | (None, None) => Some(authoredAlert("noDebuff", ~options={severity: Alarm}))
  | _ => None
  }

let towerColor = location => {
  let value = parseInt(location, 16)
  if value >= 0x1a && value <= 0x23 {
    Some("purple")
  } else if value >= 0x24 && value <= 0x2d {
    Some("blue")
  } else if value >= 0x2e && value <= 0x37 {
    Some("green")
  } else {
    None
  }
}

let partnersOf = (state: state, letter) =>
  state.concepts
  ->Dict.valuesToArray
  ->Array.filterMap(person => person.concept == Some(letter) ? Some(person.name) : None)

let avoidTower = color =>
  authoredAlert("avoidTower", ~options={...info, values: dict{"color": color}})
let namedLetter = (color, letter) =>
  authoredAlert("colorTowerLetter", ~options={values: dict{"color": color, "letter": letter}})
let namedPartners = (color, player1, player2) =>
  authoredAlert(
    "colorTowerPlayers",
    ~options={values: dict{"color": color, "player1": player1, "player2": player2}},
  )

let singleColor = (state: state, color, ownLetter) => {
  let possible = colorLetters(color)
  switch possible->Array.find(letter => letter != ownLetter) {
  | Some(other) if possible->Array.includes(ownLetter) =>
    let partners = partnersOf(state, other)
    switch (partners->Array.get(0), partners->Array.get(1)) {
    | (Some(player1), Some(player2)) => namedPartners(color, player1, player2)
    | (Some(player), None) =>
      authoredAlert("colorTowerPlayer", ~options={values: dict{"color": color, "player": player}})
    | _ => namedLetter(color, other)
    }
  | _ => avoidTower(color)
  }
}

let twoColors = (state: state, ownLetter) =>
  switch letters->Array.filter(letter => partnersOf(state, letter)->Array.length == 2) {
  | [doubled] if doubled != ownLetter =>
    state.colors
    ->Array.find(color => colorLetters(color)->Array.includes(ownLetter))
    ->Option.map(color => {
      let partners = partnersOf(state, doubled)
      switch (partners->Array.get(0), partners->Array.get(1)) {
      | (Some(player1), Some(player2)) => namedPartners(color, player1, player2)
      | _ => namedLetter(color, doubled)
      }
    })
  | [_] =>
    switch letters->Array.filter(letter => letter != ownLetter) {
    | [letter1, letter2] =>
      let first = partnersOf(state, letter1)->Array.get(0)
      let second = partnersOf(state, letter2)->Array.get(0)
      let alert = switch (first, second) {
      | (Some(player1), Some(player2)) =>
        authoredAlert(
          "towerPlayers",
          ~options={values: dict{"player1": player1, "player2": player2}},
        )
      | _ =>
        authoredAlert(
          "towerLetters",
          ~options={values: dict{"letter1": letter1, "letter2": letter2}},
        )
      }
      Some(alert)
    | _ => None
    }
  | _ => None
  }

let ownConcept = ({state, world}: context) =>
  world.player.id->Option.flatMap(id => state.concepts->Dict.get(id))
let towerAssignment = (context: context) => {
  let state = context.state
  switch (state.colors->Array.get(0), context.world.player.id) {
  | (Some(color), Some(_)) =>
    let concept = ownConcept(context)->Option.flatMap(person => person.concept)
    let two = state.colors->Array.length > 1
    switch concept {
    | Some(letter) if letters->Array.includes(letter) =>
      two ? twoColors(state, letter) : Some(singleColor(state, color, letter))
    | _ if state.channel != 3 => Some(avoidTower(color))
    | Some("primal") if two => Some(authoredAlert("cloneTether"))
    | _ => None
    }
  | _ => None
  }
}

let resetConcepts = ({state}: context) => {...state, concepts: Dict.make(), colors: []}

let collectConcept = ({state, event}: context) => {
  let previous = state.concepts->Dict.get(event.targetId)->Option.getOr({name: event.target})
  let person = switch splices->Map.get(event.effectId) {
  | Some(splice) => {...previous, name: event.target, splice}
  | None =>
    let concept = switch imperfect->Map.get(event.effectId) {
    | Some(letter) => (event.durationMs > 10000.0 ? "long-" : "short-") ++ letter
    | None => perfected->Map.get(event.effectId)->Option.getOr("primal")
    }
    {...previous, name: event.target, concept}
  }
  let concepts = Dict.copy(state.concepts)
  concepts->Dict.set(event.targetId, person)
  {...state, concepts}
}

let warnAssignment = (context: context): decision<state> => {
  let own = ownConcept(context)
  let alert = assignment(
    own->Option.flatMap(person => person.concept),
    own->Option.flatMap(person => person.splice),
  )
  {alerts: alert->Option.mapOr([], alert => [alert])}
}

let inFinal = ({state}: context) => state.final
let rememberColor = ({state, event}: context) =>
  switch towerColor(event.location) {
  | Some(color) if !(state.colors->Array.includes(color)) => {
      ...state,
      colors: state.colors->Array.concat([color]),
    }
  | _ => state
  }

let hasColors = ({state}: context) => state.colors->Array.length > 0
let warnChannel = (context: context): decision<state> => {
  let state = context.state
  let alerts = towerAssignment(context)->Option.mapOr([], alert => [alert])
  {state: {...state, colors: [], channel: state.channel + 1}, alerts}
}

let rules = [
  bindAbility({
    id: "high-concept",
    eventKind: StartsUsing,
    match: {abilityId: One("79AC"), source},
    response: bigAoe(),
    updateState: resetConcepts,
  }),
  bindEffect({
    id: "concept-collect",
    eventKind: GainsEffect,
    match: {effectId: Many(conceptEffects)},
    updateState: collectConcept,
  }),
  bindEffect({
    id: "concept-assignment",
    eventKind: GainsEffect,
    match: {effectId: Many(assignmentEffects)},
    delayMs: Fixed(500.0),
    suppressMs: Fixed(1000.0),
    postRun: warnAssignment,
  }),
  bindMapEffect({
    id: "arcane-channel-collect",
    eventKind: MapEffect,
    match: channel,
    condition: inFinal,
    updateState: rememberColor,
  }),
  bindMapEffect({
    id: "arcane-channel",
    eventKind: MapEffect,
    match: channel,
    condition: hasColors,
    delayMs: Fixed(100.0),
    suppressMs: Fixed(1000.0),
    postRun: warnChannel,
  }),
]
