open EncounterDefinition

type mark = {targetId: string, name: string}
type avarice = {marks: array<mark>}
type offset = {markerOffset: Null.t<float>}
@tag("stage")
type coherence = Tracking({flareOnYou: bool}) | Decided({untilMs: float})
type effect = {targetId: string, target: string, durationMs: float}
type marker = {markerId: string, targetId: string}
type cast = {castTimeMs: float}
type position = {x?: CompassGeometry.logCoordinate}
type markContext = Mechanic.context<avarice, effect>

let source = "Hippokampos"
let firstMarker = Int.toFloat(0x0103)
let coherenceLeadMs = 6000.0
let emptyMarks = () => {marks: []}
let clearCoherence = () => Tracking({flareOnYou: false})
let targetName = name => name == "" ? "???" : name

let avariceCallouts = ({localState: state, world}: markContext): Mechanic.decision<avarice> =>
  switch state.marks->Array.get(0) {
  | None => {}
  | Some(first) =>
    let onYou = state.marks->Array.some(mark => world.player.matches(Some(mark.targetId)))
    let second = state.marks->Array.get(1)->Option.mapOr("???", mark => mark.name)
    let options = {...info, values: dict{"player1": first.name, "player2": second}}
    let marks = onYou
      ? silentAlert("avariceMarks", options)
      : authoredAlert("avariceMarks", ~options={...options, speechKey: "avariceMarks"})
    {localState: emptyMarks(), alerts: onYou ? [authoredAlert("avariceOnYou"), marks] : [marks]}
  }

let warnKampeos = (id): Mechanic.decision<offset> => {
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

let chamberMarker = (
  {localState, event, world}: Mechanic.context<offset, marker>,
): Mechanic.decision<offset> => {
  let marker = Float.parseInt(event.markerId, ~radix=16)
  switch localState.markerOffset->Null.toOption {
  | None => {localState: {markerOffset: Null.make(marker -. firstMarker)}}
  | Some(offset) if world.player.matches(Some(event.targetId)) => warnKampeos(marker -. offset)
  | _ => {}
  }
}

let newMark = ({localState, event, world}: markContext) =>
  !(
    localState.marks->Array.some(mark =>
      world.actor(Some(mark.targetId)).matches(Some(event.targetId))
    )
  )

let recordMark = ({localState, event}: markContext) => {
  let mark = {targetId: event.targetId, name: targetName(event.target)}
  {marks: localState.marks->Array.concat([mark])}
}
let markBatchDelay = ({localState}: markContext) =>
  localState.marks->Array.length == 2 ? 0.0 : 500.0
let channelingFlow = ({event}: targetedEffectContext): decision<unit> => {
  alerts: [authoredAlert(event.durationMs < 15000.0 ? "arrowFirst" : "spreadFirst")],
}
type positionContext = {event: position}
let dissociation = ({event}: positionContext): decision<unit> =>
  switch event.x->CompassGeometry.measured {
  | Some(x) if x != 100.0 => {
      alerts: [authoredAlert(x > 100.0 ? "global.direction.W" : "global.direction.E")],
    }
  | _ => {diagnostic: InsufficientEvidence}
  }

let flareTether = (
  {localState, event, world, nowMs}: Mechanic.context<coherence, targetEvent>,
): Mechanic.decision<coherence> => {
  let flareOnYou = world.player.matches(Some(event.targetId))
  let alerts = flareOnYou ? [authoredAlert("flareTether", ~options=info)] : []
  // Transfers until impact still announce the tether but cannot affect the next cast.
  switch localState {
  | Decided({untilMs}) if nowMs < untilMs => {alerts: alerts}
  | _ => {localState: Tracking({flareOnYou: flareOnYou}), alerts}
  }
}

let coherenceDelay = ({event}: Mechanic.context<coherence, cast>) =>
  ReactionTiming.remaining(event.castTimeMs, coherenceLeadMs)
let coherenceStack = (
  {localState, event, world, nowMs}: Mechanic.context<coherence, cast>,
): Mechanic.decision<coherence> => {
  let untilMs = nowMs +. Math.min(event.castTimeMs, coherenceLeadMs)
  let alerts = switch localState {
  | Tracking({flareOnYou: true}) => []
  | _ => [authoredAlert(world.player.isRole("tank", None) ? "flareLineTank" : "flareLineStack")]
  }
  {localState: Decided({untilMs: untilMs}), alerts}
}

let markOfTheTides: effectMatch = {effectId: One("AD0")}

let rules = [
  Mechanic.make(
    ~id="kampeos-harma",
    ~initial=() => {markerOffset: Null.null},
    [Mechanic.marker({match: {}, postRun: chamberMarker})],
  ),
  onCast("murky-depths", {abilityId: One("6833"), source}, aoe()),
  onCast("doubled-impact", {abilityId: One("6832"), source}, sharedTankBuster()),
  onCast("sewage-deluge", {abilityId: One("6810"), source}, bigAoe()),
  onCast(
    "spoken-cataract",
    {abilityId: Many(["6817", "6811", "6812", "6813"]), source},
    callout("backOfHead"),
    ~suppressMs=1000.0,
  ),
  onCast(
    "winged-cataract",
    {abilityId: Many(["6814", "6815", "6818", "6816"]), source},
    callout("frontOfHead"),
    ~suppressMs=1000.0,
  ),
  onCast(
    "ominous-bubbling",
    {abilityId: One("682B"), source},
    callout("global.healerGroups", ~options=info),
    ~suppressMs=1000.0,
  ),
  Mechanic.make(
    ~id="mark-of-the-tides",
    ~initial=emptyMarks,
    [
      Mechanic.gain({
        match: markOfTheTides,
        condition: newMark,
        preRun: recordMark,
        delayMs: Computed(markBatchDelay),
        task: {policy: ReplacePending},
        postRun: avariceCallouts,
      }),
    ],
  ),
  bindEffect({
    id: "mark-of-the-tides-move",
    eventKind: GainsEffect,
    match: markOfTheTides,
    condition: EffectReminder.isTarget,
    delayMs: EffectReminder.beforeExpiry(6000.0),
    guard: EffectReminder.isActive,
    task: {policy: ReplacePending},
    alert: authoredAlert("global.awayFromGroup", ~options=alarm),
  }),
  onGainsEffect(
    "mark-of-the-depths",
    {effectId: One("AD1")},
    callout("global.stackOnYou"),
    ~condition=isTarget,
  ),
  bindEffect({
    id: "channeling-flow",
    eventKind: GainsEffect,
    match: {effectId: Many(["AD2", "AD3", "AD4", "AD5"])},
    condition: isEffectTarget,
    postRun: channelingFlow,
  }),
  bindAbility({
    id: "dissociation",
    eventKind: StartsUsing,
    match: {abilityId: One("682E"), source},
    postRun: dissociation,
  }),
  onCast("tainted-flood", {abilityId: One("6838"), source}, spread(), ~condition=isTarget),
  Mechanic.make(
    ~id="coherence",
    ~initial=clearCoherence,
    [
      Mechanic.tether({
        id: "coherence-flare",
        match: {id: One("0054"), source},
        postRun: flareTether,
      }),
      Mechanic.cast({
        id: "coherence-stack",
        match: {abilityId: One("681B"), source},
        delayMs: Computed(coherenceDelay),
        task: {policy: ReplacePending, cancelOn: {triggerId: One("coherence-impact")}},
        postRun: coherenceStack,
      }),
      Mechanic.execution({
        id: "coherence-impact",
        match: {abilityId: Many(["681B", "681A", "681C"]), source},
        postRun: _ => {localState: clearCoherence()},
      }),
    ],
  ),
  onCast(
    "shockwave",
    {abilityId: One("682F"), source},
    knockback(),
    ~delayMs=beforeCastEnds(5000.0),
  ),
]

let encounter = define({
  id: "ew-raid-p2s",
  zoneId: Zone("3ED"),
  triggers: rules,
})
