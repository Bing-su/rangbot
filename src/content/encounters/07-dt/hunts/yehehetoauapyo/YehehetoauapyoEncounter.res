open EncounterDefinition

type turn = | @as("left") Left | @as("right") Right
type followup = {ability: string, side: string}
type state = {windups: array<turn>, followup: Null.t<followup>}
type directions = {left: (string, string), right: (string, string), unknown: (string, string)}
type castEvent = {abilityId: string}
type effectEvent = {effectId: string}
type castContext = {event: castEvent, state: state}
type effectContext = {event: effectEvent, state: state}

let boss = enemy("Yehehetoaua'pyo")
let initialState = () => {windups: [], followup: Null.null}

let windups: matchTable<turn> = matchEffects([
  ("FBD", (Left: turn)),
  ("FBF", Left),
  ("FBE", Right),
  ("FC0", Right),
])
let cleaves = boss.casts([
  ("96E8", {left: ("back", "left"), right: ("back", "right"), unknown: ("back", "unknown")}),
  ("96E9", {left: ("front", "right"), right: ("front", "left"), unknown: ("front", "unknown")}),
  ("96EA", {left: ("right", "left"), right: ("left", "right"), unknown: ("unknown", "unknown")}),
  ("96EB", {left: ("left", "right"), right: ("right", "left"), unknown: ("unknown", "unknown")}),
])

let identify = (event: rootEvent) =>
  event.kind == "GainsEffect" ? event.targetId : HuntCasts.identifyActionSource(event)

let followup = bindCapturedExecution(
  {
    id: "spit-tail-followup",
    eventKind: ActionExecution,
    match: cleaves.sameIdExecution,
    condition: ({state, event}: castContext) =>
      state.followup->Null.mapOr(false, followup => followup.ability == event.abilityId),
    suppressMs: Fixed(1000.0),
    delayMs: Fixed(1000.0),
  },
  {
    capture: ({state}: castContext) => state.followup->Null.toOption->Option.getOrThrow,
    postRun: ({capture}) => announce("side." ++ capture.side),
  },
)

let spitTail = ({state, event}: castContext): decision<state> => {
  let ability = event.abilityId
  let directions: directions = cleaves.decode(ability)
  let (first, second) = switch state.windups->Array.get(0) {
  | Some(Left) => directions.left
  | Some(Right) => directions.right
  | None => directions.unknown
  }
  let key = first == "unknown" ? "side.unknown" : "cleave"
  announce(
    key,
    ~state={
      windups: state.windups->Array.slice(~start=1),
      followup: second == "unknown" ? Null.null : Null.make({ability, side: second}),
    },
    ~options={severity: Info, durationMs: 6000.0, values: dict{"first": first, "second": second}},
  )
}

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-yehehetoauapyo",
  ~zones=Zone("4A6"),
  ~rootActor=identify,
  ~initialState,
  [
    boss.cast("whirling-omen", ["9BC6"], aoe()),
    bindEffect({
      id: "windup",
      eventKind: GainsEffect,
      match: {effectId: Many(windups.keys), target: boss.name},
      updateState: ({state, event}: effectContext) => {
        let turn = windups.require(event.effectId)
        {...state, windups: state.windups->Array.concat([turn])}
      },
    }),
    bindAbility({
      id: "spit-tail",
      eventKind: StartsUsing,
      match: cleaves.match,
      postRun: spitTail,
    }),
    followup,
  ],
)
