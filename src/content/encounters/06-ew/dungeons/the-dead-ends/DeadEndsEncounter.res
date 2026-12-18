open EncounterDefinition

@tag("kind")
type embrace = | @as("center") Center({expiresAtMs: float}) | @as("edge") Edge({})
type state = {embrace: Null.t<embrace>}
type stateTime = {nowMs: float, state: state}
type castEvent = {abilityId: string}
type castContext = {event: castEvent, nowMs: float, state: state}
type partyMember = {role: unit => option<string>}

@get external player: targetWorld => partyMember = "player"

let grebuloff = "Caustic Grebuloff"
let grebuloffCast = castFrom(grebuloff)
let peacekeeper = "Peacekeeper"
let peacekeeperCast = castFrom(peacekeeper)
let rala = "Ra-la"
let ralaCast = castFrom(rala)
let info = {severity: Info}
// Opening Benevolence precedes the center cleave by about 13s. The next cleave is over 70s later.
let centerEvidenceMs = 25000.0

let rememberCenter = ({nowMs, state}: stateTime): state =>
  switch state.embrace->Null.toOption {
  | Some(Edge(_)) => state
  | _ => {embrace: Null.make(Center({expiresAtMs: nowMs +. centerEvidenceMs}))}
  }

let rememberEdge = (_): state => {embrace: Null.make(Edge({}))}
let initialState = (): state => {embrace: Null.null}

let elimination = (context: targetContext) => {
  let target = classifyTarget(context)
  let alert = if target.relation == Self {
    authoredAlert("tankLaserOnYou")
  } else {
    switch (target.relation, target.name, player(context.world).role()) {
    | (Other, Some(name), Some(role)) =>
      let values = dict{"player": name}
      role == "healer"
        ? authoredAlert("tankLaserOnPlayer", ~options={values: values})
        : authoredAlert("avoidLaserOnPlayer", ~options={...info, values})
    | _ => authoredAlert("tankLaser", ~options=info)
    }
  }
  {alerts: [alert]}
}

let lovingEmbrace = ({event, nowMs, state}: castContext): decision<state> => {
  let rightCleave = event.abilityId == "6557"
  switch state.embrace->Null.toOption {
  | Some(Edge(_)) => {alerts: [authoredAlert(rightCleave ? "global.goRight" : "global.goLeft")]}
  | Some(Center({expiresAtMs})) if nowMs < expiresAtMs => {
      state: rememberEdge(),
      alerts: [authoredAlert(rightCleave ? "global.goLeft" : "global.goRight")],
    }
  | _ => {alerts: [authoredAlert("dodgeCleave")]}
  }
}

let encounter = define({
  id: "ew-dungeon-the-dead-ends",
  zoneId: Zone("3CD"),
  initialState,
  triggers: [
    grebuloffCast("miasmata", One("653C"), aoe()),
    onActionEffect(
      "certain-solitude",
      {abilityId: One("6EBD"), source: grebuloff},
      callout("global.doritoStack"),
      ~options={condition: isTarget},
    ),
    grebuloffCast("blighted-water", One("6542"), stack()),
    onCast(
      "befoulment",
      {abilityId: One("6544"), source: grebuloff},
      spread(),
      ~options={condition: isTarget},
    ),
    bindEffect({
      id: "necrosis",
      eventKind: GainsEffect,
      match: {effectId: One("B95")},
      condition: canCleanse,
      alert: authoredAlert("global.esunaPlayer", ~options=info),
      resolve: cleanseTarget,
    }),
    grebuloffCast("pox-flail", One("6540"), tankBuster({})),
    peacekeeperCast("decimation", One("6550"), aoe()),
    onCast(
      "peacekeeper-spread",
      {abilityId: Many(["6EC7", "6548"]), source: peacekeeper},
      spread(),
      ~options={condition: isTarget},
    ),
    peacekeeperCast("order-to-fire", One("6EBF"), callout("betweenBits", ~options=info)),
    peacekeeperCast("eclipsing-exhaust", One("654B"), knockback()),
    bindAbility({
      id: "elimination",
      eventKind: StartsUsing,
      match: {abilityId: One("654F"), source: peacekeeper},
      postRun: elimination,
    }),
    bindSystemLog({
      id: "ra-la-arena-seal",
      eventKind: SystemLogMessage,
      match: {id: One("7DC"), param1: One("100A")},
      updateState: _ => initialState(),
    }),
    ralaCast("warm-glow", One("655E"), aoe()),
    ralaCast("pity", One("655D"), tankBuster({})),
    ralaCast("benevolence", One("655A"), stack()),
    CastActionGroup.bind({
      id: "center-embrace-evidence",
      eventGroup: "openingBenevolence",
      match: {source: rala, phase: "ra-la/opening"},
      events: {
        cast: {match: {abilityId: One("655A")}, updateState: rememberCenter},
        effect: {match: {abilityId: One("6559")}, updateState: rememberCenter},
      },
    }),
    bindAbility({
      id: "edge-embrace-evidence",
      eventKind: ActionEffect,
      match: {abilityId: One("6554"), source: rala, phase: "ra-la/rotation"},
      updateState: rememberEdge,
    }),
    CastActionGroup.bind({
      // Still Embrace precedes only edge cleaves, even when the timeline is unavailable.
      id: "still-embrace-evidence",
      eventGroup: "stillEmbrace",
      match: {source: rala},
      events: {
        cast: {match: {abilityId: One("655C")}, updateState: rememberEdge},
        effect: {match: {abilityId: One("655B")}, updateState: rememberEdge},
      },
    }),
    bindAbility({
      id: "loving-embrace",
      eventKind: StartsUsing,
      match: {abilityId: Many(["6557", "6558"]), source: rala},
      postRun: lovingEmbrace,
    }),
    onCast(
      "still-embrace",
      {abilityId: One("655C"), source: rala},
      spread(),
      ~options={condition: isTarget},
    ),
    bindEffect({
      id: "doom",
      eventKind: GainsEffect,
      match: {effectId: One("6E9")},
      condition: canCleanse,
      alert: authoredAlert("healPlayerToFull"),
      resolve: cleanseTarget,
    }),
  ],
})
