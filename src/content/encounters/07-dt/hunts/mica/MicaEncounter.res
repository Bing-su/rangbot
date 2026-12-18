open EncounterDefinition

type card = {id: string, number: int}
type pattern = | @as("two") Two | @as("three") Three | @as("unknown") Unknown
type state = {
  cards: dict<card>,
  conflicting: bool,
  drawn: array<string>,
  safe: array<string>,
  pattern: pattern,
  index: int,
}

type memoryEvent = {id: string, change: string, entries: array<(string, string)>}
type ability = {abilityId: string}
type context<'event> = {event: 'event, state: state}
type cardObservation = NonCard | Unavailable | Located(string, card)

let directions8 = CompassGeometry.directions8

let source = "Mica the Magical Mu"
let cast = castFrom(source)
let directions = ["NW", "N", "NE", "SE", "S", "SW"]
let cardNumbers = Map.fromArray([
  ("43EE", 1),
  ("43EF", 2),
  ("43F0", 3),
  ("43F1", 4),
  ("43F2", 5),
  ("43F3", 6),
])
let firstDraw = matchAbility([
  ("970A", 1),
  ("970B", 2),
  ("970C", 3),
  ("970D", 4),
  ("970E", 5),
  ("970F", 6),
])
let laterDraw = matchAbility([
  ("9710", 1),
  ("9711", 2),
  ("9712", 3),
  ("9713", 4),
  ("9714", 5),
  ("9715", 6),
])
let threeCard = Map.fromArray([
  ("970A", ["SE", "SW", "N"]),
  ("970B", ["N", "SE", "SW"]),
  ("970C", ["NW", "NE", "S"]),
  ("970D", ["NE", "S", "NW"]),
  ("970E", ["SW", "N", "SE"]),
  ("970F", ["S", "NW", "NE"]),
])

let initialState = () => {
  cards: Dict.make(),
  conflicting: false,
  drawn: [],
  safe: [],
  pattern: Unknown,
  index: 0,
}

let cardSlot = (position: CompassGeometry.point) =>
  // Project the eight bearings into the six card slots around the source's arena centre.
  CompassGeometry.bearingRadians({x: 791.0, y: 593.0}, position)->Option.flatMap(bearing => {
    let direction = CompassGeometry.selectDirection(directions8, bearing)
    let octant = directions8->Array.indexOf(direction)
    let octant = mod(octant + 2, 8)
    directions->Array.get(octant >= 4 ? octant - 2 : octant - 1)
  })

let readCard = (event: memoryEvent) => {
  let memory: MemoryFields.event = {entries: event.entries}
  switch MemoryFields.readMemoryField(memory, "BNpcID") {
  | Duplicate(_) => Unavailable
  | Missing(_) => NonCard
  | Value(_) =>
    switch MemoryFields.memoryNpcId(memory)->Option.flatMap(id => cardNumbers->Map.get(id)) {
    | None => NonCard
    | Some(number) =>
      switch MemoryFields.memoryPosition(memory)->Option.flatMap(({x, y}) => cardSlot({x, y})) {
      | None => Unavailable
      | Some(direction) => Located(direction, {id: event.id, number})
      }
    }
  }
}

let withoutCard = (cards: dict<card>, actorId) =>
  cards->Dict.toArray->Array.filter(((_, card)) => card.id != actorId)->Dict.fromArray

let observeCard = ({event, state}: context<memoryEvent>): option<decision<state>> =>
  if event.change == "Remove" {
    Some({state: {...state, cards: withoutCard(state.cards, event.id)}})
  } else {
    switch readCard(event) {
    | NonCard => None
    | Unavailable => Some({diagnostic: InsufficientEvidence})
    | Located(direction, card) =>
      switch state.cards->Dict.get(direction) {
      | Some(previous) if previous.id != card.id =>
        Some({state: {...state, conflicting: true}, diagnostic: InsufficientEvidence})
      | Some(_) | None =>
        let cards = withoutCard(state.cards, card.id)
        cards->Dict.set(direction, card)
        Some({state: {...state, cards}})
      }
    }
  }

let numberAt = (cards, direction) => cards->Dict.get(direction)->Option.map(card => card.number)
let directionAt = (cards, number) =>
  directions->Array.find(candidate => numberAt(cards, candidate) == number)

let choosePattern = cards =>
  if (
    numberAt(cards, "NW") == Some(1) &&
    numberAt(cards, "N") == Some(2) &&
    numberAt(cards, "NE") == Some(3)
  ) {
    Two
  } else {
    Three
  }

let firstDrawAlerts = (safe, pattern, id) =>
  switch safe->Array.get(0) {
  | None => []
  | Some(start) =>
    let opening = authoredAlert("start_" ++ start, ~options={durationMs: 21000.0})
    switch pattern {
    | Three => [opening, silentAlert("three" ++ id, {severity: Info, durationMs: 21000.0})]
    | Two | Unknown => [opening]
    }
  }

let revealFirst = ({state, event}: context<ability>): decision<state> => {
  let complete =
    !state.conflicting &&
    directions->Array.every(direction => state.cards->Dict.get(direction)->Option.isSome) &&
    state.cards->Dict.valuesToArray->Array.map(card => card.number)->Set.fromArray->Set.size == 6
  let drawn = [event.abilityId]
  if !complete {
    {state: {...state, drawn}, diagnostic: InsufficientEvidence}
  } else {
    let pattern = choosePattern(state.cards)
    let safe = switch pattern {
    | Two =>
      switch directionAt(state.cards, firstDraw.get(event.abilityId)) {
      | None => []
      | Some(direction) => [direction]
      }
    | Three => threeCard->Map.get(event.abilityId)->Option.mapOr([], Array.copy)
    | Unknown => []
    }
    {
      state: {...state, pattern, drawn, safe},
      alerts: firstDrawAlerts(safe, pattern, event.abilityId),
    }
  }
}

let revealLater = ({state, event}: context<ability>): decision<state> => {
  let safe = switch (state.pattern, directionAt(state.cards, laterDraw.get(event.abilityId))) {
  | (Two, Some(direction)) => state.safe->Array.concat([direction])
  | _ => state.safe
  }
  let alerts = if state.pattern == Two && safe->Array.length == 2 {
    [authoredAlert("two_" ++ safe->Array.join("_"), ~options={severity: Info, durationMs: 12000.0})]
  } else {
    []
  }
  {state: {...state, drawn: state.drawn->Array.concat([event.abilityId]), safe}, alerts}
}

let suppressed = (id, abilityId, ~alert=?, ~response=?, ()) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {abilityId: One(abilityId), source},
    suppressMs: Fixed(1000.0),
    ?alert,
    ?response,
  })

let afterAction = (id, abilityId, key) =>
  onActionEffect(id, {abilityId: One(abilityId), source}, callout(key), ~suppressMs=1000.0)

let reactions = [
  cast("spark-of-imagination", One("9732"), aoe()),
  suppressed("shimmerstorm-cleave", "9731", ~response=tankCleave(), ()),
  suppressed("shimmerstorm", "972F", ~alert=authoredAlert("dodgePuddles"), ()),
  cast("round-of-applause", One("972B"), callout("inThenOut", ~options={severity: Info})),
  afterAction("twinkling-ring", "972D", "global.getOut"),
  cast("flourishing-bow", One("9728"), callout("outThenIn", ~options={severity: Info})),
  afterAction("twinkling-flourish", "972A", "global.getIn"),
  cast("double-misdirect", One("9725"), callout("proteanTwice", ~options={severity: Info})),
  afterAction("double-misdirect-move", "9727", "global.move"),
]

let encounter = HuntCasts.encounter(
  ~id="dt-fate-mica",
  ~zones=Zone("4A8"),
  ~rootActor=HuntCasts.identifyActionSource,
  ~initialState,
  reactions->Array.concat([
    bindAbility({
      id: "deal",
      eventKind: StartsUsing,
      match: {abilityId: One("9709"), source},
      // Each Deal begins a new board.
      updateState: _ => initialState(),
    }),
    bindMemory({
      id: "cards",
      eventKind: CombatantMemory,
      match: {change: Many(["Add", "Change", "Remove"])},
      postRun: observeCard,
    }),
    bindAbility({
      id: "first-draw",
      eventKind: StartsUsing,
      match: {abilityId: Many(firstDraw.keys), source},
      condition: ({state}: context<ability>) => state.drawn->Array.length == 0,
      postRun: revealFirst,
    }),
    bindAbility({
      id: "later-draw",
      eventKind: StartsUsing,
      match: {abilityId: Many(laterDraw.keys), source},
      condition: ({state}: context<ability>) => state.drawn->Array.length > 0,
      postRun: revealLater,
    }),
    bindAbility({
      id: "card-trick",
      eventKind: ActionEffect,
      match: {abilityId: One("9716"), source},
      postRun: ({state}: context<ability>) => {
        let index = state.index + 1
        let alerts = switch state.safe->Array.get(index) {
        | None => []
        | Some(direction) => [authoredAlert(direction, ~options={durationMs: 7000.0})]
        }
        {state: {...state, index}, alerts}
      },
    }),
  ]),
)
