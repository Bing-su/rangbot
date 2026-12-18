open EncounterDefinition

type form = {ordinal: int, direction: string}
type state = {
  busterTargets: array<string>,
  soaringMinuet: bool,
  firstForm: Null.t<string>,
  secondForm: Null.t<string>,
}
type stateContext = {state: state}
type ability = {abilityId: string}
type formContext = {state: state, event: ability}
type player = {matches: string => bool, isRole: string => bool, isJob: string => bool}
type world = {player: player}
type markerContext = {state: state, event: targetEvent, world: world}
type namedMarker = {targetId: string, target: string}
type namedContext = {event: namedMarker, world: world}
type codeMarker = {markerId: string}
type codeContext = {event: codeMarker}

@module("#src/content/Responses.res.js") external tankOrBlueMage: player => bool = "tankOrBlueMage"

let thaliak = "Thaliak"
let thaliakCast = castFrom(thaliak)
let llymlaen = "Llymlaen"
let llymlaenCast = castFrom(llymlaen)
let oschon = "Oschon"
let oschonCast = castFrom(oschon)
let eulogia = "Eulogia"
let eulogiaCast = castFrom(eulogia)
let info = {severity: Info}
let forms = matchAbility([
  ("8A0A", {ordinal: 1, direction: "Left"}),
  ("8A0D", {ordinal: 1, direction: "Right"}),
  ("8A10", {ordinal: 1, direction: "Inside"}),
  ("8A0B", {ordinal: 2, direction: "Left"}),
  ("8A0E", {ordinal: 2, direction: "Right"}),
  ("8A11", {ordinal: 2, direction: "Inside"}),
  ("8A0C", {ordinal: 3, direction: "Left"}),
  ("8A0F", {ordinal: 3, direction: "Right"}),
  ("8A12", {ordinal: 3, direction: "Inside"}),
])
let thrusts = matchMarkers([
  ("0182", "thousandfoldBack"),
  ("0183", "thousandfoldFront"),
  ("0184", "thousandfoldLeft"),
  ("0185", "thousandfoldRight"),
])
let knockbackCues = [
  "thaliak/opening/rheognosis-10436",
  "thaliak/opening/rheognosis-11917",
  "thaliak/opening/rheognosis-13651",
  "thaliak/rotation/rheognosis-13651",
]

let bankCast = (id, abilityId, direction, delayMs) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {abilityId: One(abilityId), source: thaliak},
    delayMs: Fixed(delayMs),
    alert: authoredAlert(direction),
  })

let rememberBuster = ({state, event}: markerContext) => {
  let targets = state.busterTargets
  let busterTargets =
    targets->Array.includes(event.targetId) ? targets : targets->Array.concat([event.targetId])
  {...state, busterTargets}
}

let guideBusters = ({state, world}: markerContext): decision<state> =>
  if state.busterTargets->Array.length == 0 {
    {}
  } else {
    let targeted = state.busterTargets->Array.some(world.player.matches)
    let alert = if targeted {
      let severity = tankOrBlueMage(world.player) ? Alert : Alarm
      authoredAlert("global.tankCleaveOnYou", ~options={severity: severity})
    } else {
      authoredAlert("tankCleaves", ~options=info)
    }
    {state: {...state, busterTargets: []}, alerts: [alert]}
  }

let guideForm = ({event, state}: formContext): decision<state> =>
  switch forms.get(event.abilityId) {
  | None => {}
  | Some(form) =>
    let single = authoredAlert(
      "formDirection." ++ form.direction,
      ~options={...info, durationMs: 4000.0},
    )
    switch form.ordinal {
    | 1 => {
        state: {...state, firstForm: Null.make(form.direction), secondForm: Null.null},
        alerts: [single],
      }
    | 2 => {state: {...state, secondForm: Null.make(form.direction)}, alerts: [single]}
    | _ =>
      // The cast ID gives the slot even when an earlier cast is missing.
      let alert = switch (state.firstForm->Null.toOption, state.secondForm->Null.toOption) {
      | (Some(first), Some(second)) =>
        let values = dict{"form1": first, "form2": second, "form3": form.direction}
        authoredAlert("formSequence", ~options={...info, durationMs: 19000.0, values})
      | _ => single
      }
      {state: {...state, firstForm: Null.null, secondForm: Null.null}, alerts: [alert]}
    }
  }

let encounter = define({
  id: "ew-alliance-thaleia",
  zoneId: Zone("49A"),
  initialState: () => {
    busterTargets: [],
    soaringMinuet: false,
    firstForm: Null.null,
    secondForm: Null.null,
  },
  triggers: [
    bindTimelineCue({
      id: "rheognosis-knockback",
      on: {kind: TimelineCue, eventId: Many(knockbackCues), beforeMs: 5000.0, suppressMs: 5000.0},
      alert: authoredAlert("global.knockback"),
    }),
    thaliakCast("katarraktes", One("88D1"), callout("global.bleedAoe", ~options=info)),
    thaliakCast("thlipsis", One("88D8"), stack()),
    bankCast("left-bank", "88D2", "global.goRight", 0.0),
    bankCast("right-bank", "88D3", "global.goLeft", 0.0),
    bankCast("left-bank-hieroglyphika", "8C2C", "global.goRight", 12000.0),
    bankCast("right-bank-hieroglyphika", "8C2D", "global.goLeft", 12000.0),
    onCast(
      "hydroptosis",
      {abilityId: One("88D5"), source: thaliak},
      spread(),
      ~options={condition: isTarget},
    ),
    bindMarker({
      id: "tank-cleave-markers",
      // Sunbeam reuses the Arrow's small marker.
      eventKind: HeadMarker,
      match: {markerId: Many(["01D7", "0158", "01F4"])},
      updateState: rememberBuster,
      delayMs: Computed(
        ({state}: markerContext) => state.busterTargets->Array.length == 3 ? 0.0 : 500.0,
      ),
      postRun: guideBusters,
    }),
    thaliakCast("rheognosis", One("88C4"), callout("rheognosis", ~options=info)),
    thaliakCast("rheognosis-petrine", One("88C5"), callout("rheognosisPetrine", ~options=info)),
    thaliakCast("thaliak-hieroglyphika", One("88CF"), callout("hieroglyphika", ~options=info)),
    llymlaenCast("tempest", One("880B"), aoe()),
    llymlaenCast("seafoam-spiral", One("880D"), callout("global.getUnder", ~options=info)),
    llymlaenCast("wind-rose", One("880C"), callout("global.getOut")),
    llymlaenCast("trident-knockback", One("8811"), callout("global.knockback", ~options=info)),
    llymlaenCast("surging-wave", One("8812"), callout("surgingWave", ~options=info)),
    llymlaenCast("left-strait", One("8851"), goRight()),
    llymlaenCast("right-strait", One("8852"), goLeft()),
    llymlaenCast("deep-dive", Many(["8819", "8834"]), stack()),
    onCast(
      "stormwinds",
      {abilityId: One("881F"), source: llymlaen},
      spread(),
      ~options={condition: isTarget},
    ),
    llymlaenCast(
      "llymlaen-tridents",
      One("881A"),
      callout("tridents", ~options={...info, durationMs: 12000.0}),
    ),
    llymlaenCast("godsbane", One("8824"), callout("global.bleedAoe", ~options=info)),
    oschonCast("sudden-downpour", Many(["8999", "899A"]), aoe()),
    oschonCast("trek-shot", One("898E"), callout("trekShot")),
    bindAbility({
      id: "reproduce",
      eventKind: StartsUsing,
      match: {abilityId: One("8989"), source: oschon},
      postRun: ({state}: stateContext) => {
        alerts: [authoredAlert(state.soaringMinuet ? "reproduceTwo" : "reproduceOne")],
      },
    }),
    bindMarker({
      id: "flinted-foehn",
      eventKind: HeadMarker,
      match: {markerId: One("013C")},
      postRun: ({event, world}: namedContext) => {
        let alert = world.player.matches(event.targetId)
          ? authoredAlert("flintedFoehnSelf")
          : authoredAlert("flintedFoehnOther", ~options={values: dict{"player": event.target}})
        {alerts: [alert]}
      },
    }),
    bindAbility({
      id: "oschon-soaring-minuet",
      eventKind: StartsUsing,
      match: {abilityId: Many(["8D0E", "8994"]), source: oschon},
      updateState: ({state}: stateContext) => {...state, soaringMinuet: true},
      response: getBehind(),
    }),
    bindAbility({
      id: "oschon-climbing-shot",
      eventKind: StartsUsing,
      match: {abilityId: Many(["8990", "8991", "8992", "8993"]), source: oschon},
      suppressMs: Fixed(10000.0),
      alert: authoredAlert("oschonClimbingShot"),
    }),
    oschonCast("lofty-peaks", One("89A7"), callout("loftyPeaks", ~options=info)),
    oschonCast("piton-pull-ne-sw", One("89A9"), callout("pitonPullNeSw")),
    oschonCast("piton-pull-nw-se", One("89AA"), callout("pitonPullNwSe")),
    oschonCast("altitude", One("89AF"), callout("altitude")),
    oschonCast("wandering-shot-north", One("8CF6"), callout("wanderingShotNorth")),
    oschonCast("wandering-shot-south", One("8CF7"), callout("wanderingShotSouth")),
    oschonCast("wandering-volley-north", One("89AC"), callout("wanderingVolleyNorth")),
    oschonCast("wandering-volley-south", One("89AD"), callout("wanderingVolleySouth")),
    eulogiaCast("dawn-of-time", One("8A03"), aoe()),
    bindExecution({
      id: "reset-eulogia-forms",
      eventKind: ActionExecution,
      match: {abilityId: Many(["8A08", "8A16"]), source: eulogia},
      updateState: ({state}: stateContext) => {
        ...state,
        firstForm: Null.null,
        secondForm: Null.null,
      },
    }),
    bindAbility({
      id: "eulogia-forms",
      eventKind: StartsUsing,
      match: {abilityId: Many(forms.keys), source: eulogia},
      postRun: guideForm,
    }),
    eulogiaCast("the-whorl", One("8A2F"), bigAoe()),
    eulogiaCast(
      "loves-light",
      One("8A30"),
      callout("lovesLight", ~options={...info, durationMs: 10000.0}),
    ),
    eulogiaCast(
      "hydrostasis",
      One("8A37"),
      callout("hydrostasis", ~options={...info, durationMs: 13000.0}),
    ),
    eulogiaCast(
      "eulogia-hieroglyphika",
      One("8A43"),
      callout("hieroglyphika", ~options={...info, durationMs: 20000.0}),
    ),
    eulogiaCast("destroyer-red", One("8A47"), callout("destroyerRed")),
    eulogiaCast("destroyer-blue", One("8A48"), callout("destroyerBlue")),
    eulogiaCast(
      "eulogia-tridents",
      One("8A4E"),
      callout("tridents", ~options={...info, durationMs: 8000.0}),
    ),
    eulogiaCast("destructive-bolt", One("8CFD"), stack()),
    eulogiaCast("byregots-strike", One("8A52"), callout("byregotsStrike")),
    bindMarker({
      id: "thousandfold-thrust",
      eventKind: HeadMarker,
      match: {markerId: Many(thrusts.keys), target: eulogia},
      postRun: ({event}: codeContext) =>
        switch thrusts.get(event.markerId) {
        | None => {}
        | Some(message) => {alerts: [authoredAlert(message)]}
        },
    }),
    eulogiaCast("above-below-blue-safe", One("8A5B"), callout("blueIsSafe", ~options=info)),
    eulogiaCast("above-below-red-safe", One("8A5C"), callout("redIsSafe", ~options=info)),
    eulogiaCast("eulogia-climbing-shot", One("8D0B"), knockback()),
    eulogiaCast("eulogia-soaring-minuet", One("8A69"), getBehind()),
    eulogiaCast("eudaimon-eorzea", One("8A2C"), aoe(~options={durationMs: 18000.0}, ())),
  ],
})
