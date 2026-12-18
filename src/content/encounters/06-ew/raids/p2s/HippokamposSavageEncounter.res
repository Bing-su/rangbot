open EncounterDefinition

type mark = {targetId: string, name: string}
type state = {
  markerOffset: Null.t<float>,
  marks: array<mark>,
  flareOnYou: bool,
  coherenceDecidedUntilMs: Null.t<float>,
}
type player = {matches: string => bool, isRole: string => bool}
type actor = {matches: string => bool}
type world = {player: player, actor: string => actor}
type event = {
  targetId: string,
  target: string,
  markerId: string,
  durationMs: float,
  castTimeMs: float,
  x?: CompassGeometry.logCoordinate,
}
type context = {event: event, state: state, world: world, nowMs: float}

@val @scope("Number") external parseInt: (string, int) => float = "parseInt"

let source = "Hippokampos"
let firstMarker = Int.toFloat(0x0103)
let coherenceLeadMs = 6000.0
let info = {severity: Info}
let initialState = () => {
  markerOffset: Null.null,
  marks: [],
  flareOnYou: false,
  coherenceDecidedUntilMs: Null.null,
}
let targetName = name => name == "" ? "???" : name

let avariceCallouts = ({state, world}: context): decision<state> =>
  switch state.marks->Array.get(0) {
  | None => {}
  | Some(first) =>
    let onYou = state.marks->Array.some(mark => world.player.matches(mark.targetId))
    let second = state.marks->Array.get(1)->Option.mapOr("???", mark => mark.name)
    let options = {...info, values: dict{"player1": first.name, "player2": second}}
    let marks = onYou
      ? silentAlert("avariceMarks", options)
      : authoredAlert("avariceMarks", ~options={...options, speechKey: "avariceMarks"})
    {state: {...state, marks: []}, alerts: onYou ? [authoredAlert("avariceOnYou"), marks] : [marks]}
  }

let warnKampeos = (id): decision<state> => {
  if id >= Int.toFloat(0x95) && id <= Int.toFloat(0x98) {
    let cue = authoredAlert("triangle", ~options={...info, speechKey: "triangleSpeech"})
    {alerts: [cue->withValues(dict{"num": Numeric(id -. Int.toFloat(0x94))})]}
  } else if id < Int.toFloat(0x91) || id > Int.toFloat(0x94) {
    {}
  } else {
    let num = id -. Int.toFloat(0x90)
    let across = Float.mod(num, 2.0) == 1.0
    let key = across ? "squareAcross" : "squareBoss"
    let severity = across ? Alarm : Alert
    let cue = authoredAlert(key, ~options={severity, speechKey: key ++ "Speech"})
    {alerts: [cue->withValues(dict{"num": Numeric(num)})]}
  }
}

let chamberMarker = ({state, event, world}: context): decision<state> => {
  let marker = parseInt(event.markerId, 16)
  switch state.markerOffset->Null.toOption {
  | None => {state: {...state, markerOffset: Null.make(marker -. firstMarker)}}
  | Some(offset) if world.player.matches(event.targetId) => warnKampeos(marker -. offset)
  | _ => {}
  }
}

let newMark = ({state, event, world}: context) =>
  !(state.marks->Array.some(mark => world.actor(mark.targetId).matches(event.targetId)))

let recordMark = ({state, event}: context) => {
  let mark = {targetId: event.targetId, name: targetName(event.target)}
  {...state, marks: state.marks->Array.concat([mark])}
}
let markBatchDelay = ({state}: context) => state.marks->Array.length == 2 ? 0.0 : 500.0
let personal = ({event, world}: context) => world.player.matches(event.targetId)
let channelingFlow = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.durationMs < 15000.0 ? "arrowFirst" : "spreadFirst")],
}
let dissociation = ({event}: context): decision<state> =>
  switch event.x->CompassGeometry.measured {
  | Some(x) if x != 100.0 => {
      alerts: [authoredAlert(x > 100.0 ? "global.direction.W" : "global.direction.E")],
    }
  | _ => {diagnostic: InsufficientEvidence}
  }

let flareTether = ({state, event, world, nowMs}: context): decision<state> => {
  let flareOnYou = world.player.matches(event.targetId)
  let alerts = flareOnYou ? [authoredAlert("flareTether", ~options=info)] : []
  let alreadyDecided =
    state.coherenceDecidedUntilMs->Null.mapOr(false, deadline => nowMs < deadline)
  alreadyDecided ? {alerts: alerts} : {state: {...state, flareOnYou}, alerts}
}

let coherenceDelay = ({event}: context) =>
  ReactionTiming.remaining(event.castTimeMs, coherenceLeadMs)
let coherenceStack = ({state, event, world, nowMs}: context): decision<state> => {
  // A later transfer can announce a personal tether, but still belongs to this cast.
  let next = {
    ...state,
    flareOnYou: false,
    coherenceDecidedUntilMs: Null.make(nowMs +. Math.min(event.castTimeMs, coherenceLeadMs)),
  }
  let alerts = state.flareOnYou
    ? []
    : [authoredAlert(world.player.isRole("tank") ? "flareLineTank" : "flareLineStack")]
  {state: next, alerts}
}
let clearCoherence = ({state}: context) => {
  ...state,
  flareOnYou: false,
  coherenceDecidedUntilMs: Null.null,
}

let rules = [
  bindMarkerObserver({
    id: "kampeos-harma",
    eventKind: HeadMarker,
    postRun: chamberMarker,
  }),
  onCast("murky-depths", {abilityId: One("6833"), source}, aoe()),
  onCast("doubled-impact", {abilityId: One("6832"), source}, sharedTankBuster()),
  onCast("sewage-deluge", {abilityId: One("6810"), source}, bigAoe()),
  bindAbility({
    id: "spoken-cataract",
    eventKind: StartsUsing,
    match: {abilityId: Many(["6817", "6811", "6812", "6813"]), source},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("backOfHead"),
  }),
  bindAbility({
    id: "winged-cataract",
    eventKind: StartsUsing,
    match: {abilityId: Many(["6814", "6815", "6818", "6816"]), source},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("frontOfHead"),
  }),
  bindAbility({
    id: "ominous-bubbling",
    eventKind: StartsUsing,
    match: {abilityId: One("682B"), source},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("global.healerGroups", ~options={severity: Info}),
  }),
  bindEffect({
    id: "mark-of-the-tides",
    eventKind: GainsEffect,
    match: {effectId: One("AD0")},
    condition: newMark,
    updateState: recordMark,
    delayMs: Computed(markBatchDelay),
    task: {policy: ReplacePending},
    postRun: avariceCallouts,
  }),
  bindEffect({
    id: "mark-of-the-tides-move",
    eventKind: GainsEffect,
    match: {effectId: One("AD0")},
    condition: isEffectTarget,
    delayMs: Computed(effectLeadTime(6000.0, _)),
    task: {policy: ReplacePending},
    alert: authoredAlert("global.awayFromGroup", ~options={severity: Alarm}),
  }),
  bindEffect({
    id: "mark-of-the-depths",
    eventKind: GainsEffect,
    match: {effectId: One("AD1")},
    condition: isTarget,
    alert: authoredAlert("global.stackOnYou"),
  }),
  bindEffect({
    id: "channeling-flow",
    eventKind: GainsEffect,
    match: {effectId: Many(["AD2", "AD3", "AD4", "AD5"])},
    condition: personal,
    postRun: channelingFlow,
  }),
  bindAbility({
    id: "dissociation",
    eventKind: StartsUsing,
    match: {abilityId: One("682E"), source},
    postRun: dissociation,
  }),
  onCast(
    "tainted-flood",
    {abilityId: One("6838"), source},
    spread(),
    ~options={condition: isTarget},
  ),
  bindTether({
    id: "coherence-flare",
    eventKind: Tether,
    match: {id: One("0054"), source},
    postRun: flareTether,
  }),
  bindAbility({
    id: "coherence-stack",
    eventKind: StartsUsing,
    match: {abilityId: One("681B"), source},
    delayMs: Computed(coherenceDelay),
    task: {policy: ReplacePending, cancelOn: {triggerId: One("coherence-impact")}},
    postRun: coherenceStack,
  }),
  bindAbility({
    id: "coherence-impact",
    eventKind: ActionEffect,
    match: {abilityId: Many(["681B", "681A", "681C"]), source},
    updateState: clearCoherence,
  }),
  bindAbility({
    id: "shockwave",
    eventKind: StartsUsing,
    match: {abilityId: One("682F"), source},
    delayMs: Computed(ReactionTiming.beforeCastEnds(5000.0)),
    response: knockback(),
  }),
]

let encounter = define({
  id: "ew-raid-p2s",
  zoneId: Zone("3ED"),
  initialState,
  triggers: rules,
})
