open EncounterDefinition

type whisper = | @as("behind") Behind | @as("right") Right | @as("front") Front
type state = {nextWhisper: Null.t<whisper>, activeWhisper: Null.t<whisper>}
type context = {state: state}

let boss = enemy("Nechuciho")
let initialState = () => {nextWhisper: Null.null, activeWhisper: Null.null}
let whisperStarts = [("9A45", Behind), ("9A46", Right), ("9A47", Front)]
let whisperCombo = ["9A48"]

let rememberWhisper = (state, whisper) => {...state, nextWhisper: Null.make(whisper)}

let whisperKey = whisper =>
  switch whisper {
  | Some(Behind) => "whisper.behind"
  | Some(Right) => "whisper.right"
  | Some(Front) => "whisper.front"
  | None => "whisper.unknown"
  }

let matchesWhisper = (wanted, {state}: executionCheck<state, 'world>) =>
  state.nextWhisper->Null.toOption->Option.orElse(state.activeWhisper->Null.toOption) ==
    Some(wanted)

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-nechuciho",
  ~zones=Zone("4A3"),
  ~rootActor=HuntCasts.identifyActionSource,
  ~initialState,
  [
    boss.cast("word-of-the-wood", ["9BC0"], getBehind()),
    boss.mappedCast("whisper-order", whisperStarts, Collect(rememberWhisper)),
    boss.decideCast("whisper-combo", whisperCombo, ({state}: context) => {
      announce(
        whisperKey(state.nextWhisper->Null.toOption),
        ~state={nextWhisper: Null.null, activeWhisper: state.nextWhisper},
        ~options={severity: Info, durationMs: 14000.0},
      )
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
      condition: ({state}: context) =>
        state.nextWhisper->Null.toOption->Option.isSome ||
          state.activeWhisper->Null.toOption->Option.isSome,
      updateState: _ => initialState(),
    }),
    boss.cast("level-five-death", ["9A44"], interrupt()),
    boss.cast("sentinel-roar", ["9A43"], aoe()),
  ],
)
