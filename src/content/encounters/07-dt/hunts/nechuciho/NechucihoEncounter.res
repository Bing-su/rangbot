open EncounterDefinition

type whisper = | @as("behind") Behind | @as("right") Right | @as("front") Front
type state = {nextWhisper: Null.t<whisper>, activeWhisper: Null.t<whisper>}
type event = {abilityId: string}
type context = {state: state, event: event}

let source = "Nechuciho"
let cast = castFrom(source)
let initialState = () => {nextWhisper: Null.null, activeWhisper: Null.null}
let whisperStarts = matchAbility([("9A45", Behind), ("9A46", Right), ("9A47", Front)])
let whisperCombo = One("9A48")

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
    cast("word-of-the-wood", One("9BC0"), getBehind()),
    bindAbility({
      id: "whisper-order",
      eventKind: StartsUsing,
      match: {abilityId: Many(whisperStarts.keys), source},
      updateState: ({event, state}: context) => {
        ...state,
        nextWhisper: whisperStarts.get(event.abilityId)->Null.fromOption,
      },
    }),
    bindAbility({
      id: "whisper-combo",
      eventKind: StartsUsing,
      match: {abilityId: whisperCombo, source},
      postRun: ({state}: context) => {
        state: {nextWhisper: Null.null, activeWhisper: state.nextWhisper},
        alerts: [
          authoredAlert(
            whisperKey(state.nextWhisper->Null.toOption),
            ~options={severity: Info, durationMs: 14000.0},
          ),
        ],
      },
    }),
    onActionExecution(
      "whisper-go-front",
      {abilityId: whisperCombo, source},
      callout("global.goFront"),
      ~condition=matchesWhisper(Behind, _),
      ~suppressMs=4100.0,
      ~delayMs=4100.0,
    ),
    onActionExecution(
      "whisper-left-then-front",
      {abilityId: whisperCombo, source},
      callout("whisper.leftThenFront"),
      ~condition=matchesWhisper(Right, _),
      ~suppressMs=4100.0,
      ~delayMs=2100.0,
    ),
    bindExecution({
      id: "clear-whisper",
      eventKind: ActionExecution,
      match: {abilityId: whisperCombo, source},
      condition: ({state}: context) =>
        state.nextWhisper->Null.toOption->Option.isSome ||
          state.activeWhisper->Null.toOption->Option.isSome,
      updateState: _ => initialState(),
    }),
    cast("level-five-death", One("9A44"), interrupt()),
    cast("sentinel-roar", One("9A43"), aoe()),
  ],
)
