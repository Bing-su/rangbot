open EncounterDefinition

type breath = {heads: dict<float>, openingCenterAtMs: Null.t<float>}
type state = {breath: breath, isHermes: bool}
type effect = {effectId: string}
type headContext = {event: effect, nowMs: float, state: state}
type stateContext = {state: state}
type stateTime = {nowMs: float, state: state}

let lyssaCast = castFrom("Lyssa")
let ladon = "Ladon Lord"
let ladonCast = castFrom(ladon)
let hermesCast = castFrom("Hermes")
let centerHead = "AFC"
let headIds = [centerHead, "AFD", "AFE"]
// The next breath follows more than 25s after the previous centering cast.
let breathEvidenceMs = 15000.0
let emptyBreath = (): breath => {heads: Dict.make(), openingCenterAtMs: Null.null}

let safeFromHead = head =>
  switch head {
  | "AFD" => "backLeft"
  | "AFE" => "backRight"
  | _ => "global.goFront"
  }

let warnBreath = ({nowMs, state}: stateTime): decision<state> => {
  let activeHeads =
    state.breath.heads
    ->Dict.toArray
    ->Array.filterMap(((head, observedAtMs)) =>
      nowMs -. observedAtMs < breathEvidenceMs ? Some(head) : None
    )
  let next = {...state, breath: emptyBreath()}
  let message = switch activeHeads {
  | [first, second] =>
    headIds->Array.find(head => head != first && head != second)->Option.map(safeFromHead)
  | [head]
    if head == centerHead &&
      state.breath.openingCenterAtMs->Null.mapOr(false, start =>
        nowMs -. start < breathEvidenceMs
      ) =>
    Some("global.awayFromFront")
  | _ => None
  }
  switch message {
  | Some(message) => {state: next, alerts: [authoredAlert(message)]}
  | None => {state: next, diagnostic: InsufficientEvidence}
  }
}

let enterHermes = ({state}: stateContext) => {...state, isHermes: true}

let encounter = define({
  id: "ew-dungeon-ktisis-hyperboreia",
  zoneId: Zone("3CE"),
  initialState: () => {breath: emptyBreath(), isHermes: false},
  triggers: [
    lyssaCast("skull-dasher", One("625E"), tankBuster({})),
    lyssaCast("frigid-stomp", One("625D"), aoe()),
    lyssaCast("heavy-smash", One("625C"), stack()),
    ladonCast("scratch", One("648F"), tankBuster({})),
    ladonCast("intimidation", One("648D"), aoe()),
    ladonCast("pyric-blast", One("648E"), stack()),
    bindEffect({
      id: "pyric-breath-heads",
      eventKind: GainsEffect,
      match: {effectId: Many(headIds)},
      updateState: ({event, nowMs, state}: headContext) => {
        let heads = Dict.copy(state.breath.heads)
        heads->Dict.set(event.effectId, nowMs)
        {...state, breath: {...state.breath, heads}}
      },
    }),
    bindAbility({
      id: "opening-centering",
      eventKind: ActionEffect,
      match: {abilityId: One("6485"), source: ladon, phase: "ladon/first"},
      updateState: ({nowMs, state}: stateTime) => {
        ...state,
        breath: {...state.breath, openingCenterAtMs: Null.make(nowMs)},
      },
    }),
    bindAbility({
      id: "pyric-breath",
      eventKind: ActionEffect,
      match: {abilityId: One("6485"), source: ladon},
      delayMs: Fixed(2000.0),
      suppressMs: Fixed(5000.0),
      postRun: warnBreath,
    }),
    bindSystemLog({
      id: "hermes-arena-seal",
      eventKind: SystemLogMessage,
      match: {id: One("7DC"), param1: One("EB8")},
      updateState: enterHermes,
    }),
    bindAbility({
      id: "trismegistos",
      eventKind: StartsUsing,
      match: {abilityId: One("651E"), source: "Hermes"},
      updateState: enterHermes,
      response: aoe(),
    }),
    bindMarker({
      id: "true-tornado",
      eventKind: HeadMarker,
      match: {markerId: One("00DA")},
      condition: ({state}: stateContext) => state.isHermes,
      response: tankCleave(~options={severity: Alert}, ()),
    }),
    hermesCast("true-aero", One("652B"), spread()),
    hermesCast("true-bravery", One("6533"), interrupt()),
    onActionEffect(
      "cosmic-kiss",
      {abilityId: One("6523"), source: "Meteor"},
      callout("unbrokenMeteor", ~options={severity: Info}),
      ~suppressMs=5000.0,
    ),
  ],
})
