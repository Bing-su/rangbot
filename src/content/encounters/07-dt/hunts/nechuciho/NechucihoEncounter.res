open EncounterDefinition

type whisper = | @as("behind") Behind | @as("right") Right | @as("front") Front
type order = {direction: whisper, announced: bool}
type state = {order: Null.t<order>}
type context = {state: state}

let boss = enemy("Nechuciho")
let initialState = () => {order: Null.null}
let whisperStarts = [("9A45", Behind), ("9A46", Right), ("9A47", Front)]
let whisperCombo = ["9A48"]

let rememberWhisper = (_, direction) => {order: Null.make({direction, announced: false})}

let whisperKey = whisper =>
  switch whisper {
  | Behind => "whisper.behind"
  | Right => "whisper.right"
  | Front => "whisper.front"
  }

let matchesWhisper = (wanted, {state}: executionCheck<state, 'world>) =>
  state.order->Null.mapOr(false, order => order.direction == wanted)

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-nechuciho",
  ~zones=Zone("4A3"),
  ~rootActor=HuntCasts.identifyActionSource,
  ~initialState,
  [
    boss.cast("word-of-the-wood", ["9BC0"], getBehind()),
    boss.casts(whisperStarts).on("whisper-order", Collect(rememberWhisper)),
    boss.decideCast("whisper-combo", whisperCombo, ({state}: context) => {
      let (key, next) = switch state.order->Null.toOption {
      | Some({direction, announced: false}) => (
          whisperKey(direction),
          {order: Null.make({direction, announced: true})},
        )
      | Some(_) | None => ("whisper.unknown", initialState())
      }
      announce(key, ~state=next, ~options={severity: Info, durationMs: 14000.0})
    }),
    boss.execute(
      "whisper-go-front",
      whisperCombo,
      callout("global.goFront"),
      ~condition=matchesWhisper(Behind, _),
      ~suppressMs=4100.0,
      ~delayMs=4100.0,
    ),
    boss.execute(
      "whisper-left-then-front",
      whisperCombo,
      callout("whisper.leftThenFront"),
      ~condition=matchesWhisper(Right, _),
      ~suppressMs=4100.0,
      ~delayMs=2100.0,
    ),
    bindExecution({
      id: "clear-whisper",
      eventKind: ActionExecution,
      match: {abilityId: Many(whisperCombo), source: boss.name},
      condition: ({state}: context) => state.order->Null.toOption->Option.isSome,
      updateState: _ => initialState(),
    }),
    boss.cast("level-five-death", ["9A44"], interrupt()),
    boss.cast("sentinel-roar", ["9A43"], aoe()),
  ],
)
