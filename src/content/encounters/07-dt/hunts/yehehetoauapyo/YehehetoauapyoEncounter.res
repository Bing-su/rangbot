open EncounterDefinition

type turn = | @as("left") Left | @as("right") Right
type followup = {ability: string, side: string}
type state = {windups: array<turn>, followup: Null.t<followup>}
type directions = {left: (string, string), right: (string, string), unknown: (string, string)}
type castEvent = {abilityId: string}
type effectEvent = {effectId: string}
type castContext = {event: castEvent, state: state}
type effectContext = {event: effectEvent, state: state}
type capturedSide = {side: string}

let source = "Yehehetoaua'pyo"
let initialState = () => {windups: [], followup: Null.null}

let cleaves = matchAbility([
  ("96E8", {left: ("back", "left"), right: ("back", "right"), unknown: ("back", "unknown")}),
  ("96E9", {left: ("front", "right"), right: ("front", "left"), unknown: ("front", "unknown")}),
  ("96EA", {left: ("right", "left"), right: ("left", "right"), unknown: ("unknown", "unknown")}),
  ("96EB", {left: ("left", "right"), right: ("right", "left"), unknown: ("unknown", "unknown")}),
])
let cleaveMatch: executionMatch = {abilityId: Many(cleaves.keys), source}

let identify = (event: rootEvent) =>
  event.kind == "GainsEffect" ? event.targetId : HuntCasts.identifyActionSource(event)

let nextSide = (state, event: castEvent) =>
  state.followup
  ->Null.toOption
  ->Option.filter(followup => followup.ability == event.abilityId && followup.side != "unknown")

let followup = bindCapturedExecution(
  {
    id: "spit-tail-followup",
    eventKind: ActionExecution,
    match: cleaveMatch,
    condition: ({state, event}: castContext) => nextSide(state, event)->Option.isSome,
    suppressMs: Fixed(1000.0),
    delayMs: Fixed(1000.0),
  },
  {
    capture: ({state}: castContext): capturedSide => {
      side: state.followup->Null.toOption->Option.mapOr("unknown", followup => followup.side),
    },
    postRun: ({capture}) => {alerts: [authoredAlert("side." ++ capture.side)]},
  },
)

let spitTail = ({state, event}: castContext): decision<state> => {
  let ability = event.abilityId
  let (first, second) = switch cleaves.get(ability) {
  | None => ("unknown", "unknown")
  | Some(directions) =>
    switch state.windups->Array.get(0) {
    | Some(Left) => directions.left
    | Some(Right) => directions.right
    | None => directions.unknown
    }
  }
  let key = first == "unknown" ? "side.unknown" : "cleave"
  {
    state: {
      windups: state.windups->Array.slice(~start=1),
      followup: Null.make({ability, side: second}),
    },
    alerts: [
      authoredAlert(
        key,
        ~options={
          severity: Info,
          durationMs: 6000.0,
          values: dict{"first": first, "second": second},
        },
      ),
    ],
  }
}

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-yehehetoauapyo",
  ~zones=Zone("4A6"),
  ~rootActor=identify,
  ~initialState,
  [
    castFrom(source)("whirling-omen", One("9BC6"), aoe()),
    bindEffect({
      id: "windup",
      eventKind: GainsEffect,
      match: {effectId: Many(["FBD", "FBF", "FBE", "FC0"]), target: source},
      updateState: ({state, event}: effectContext) => {
        let turn: turn = event.effectId == "FBD" || event.effectId == "FBF" ? Left : Right
        {...state, windups: state.windups->Array.concat([turn])}
      },
    }),
    bindAbility({
      id: "spit-tail",
      eventKind: StartsUsing,
      match: asCastMatch(cleaveMatch),
      postRun: spitTail,
    }),
    followup,
  ],
)
