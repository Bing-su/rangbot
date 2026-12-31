open EncounterDefinition
module Compass = CompassGeometry
module Query = PositionQueryFields

type state = {hasCoherenceFlare: bool, pendingStack: Null.t<string>}
type cataract = {abilityId: string}
type cataractContext = {nowMs: float, event: cataract, query: option<Query.outcome>}
type coherenceTarget = {...ActionExecutions.fields, target: string}
type coherenceContext = {state: state, event: coherenceTarget}
type dissociation = {x: option<Compass.logCoordinate>}
type dissociationContext = {event: dissociation}

let source = "Hippokampos"
let cast = castFrom(source)
let initialState = () => {hasCoherenceFlare: false, pendingStack: Null.null}
let coherenceKey = (event: coherenceTarget) =>
  ActionExecutions.actionExecutionKey((event :> ActionExecutions.fields))

let cataractKey = (abilityId, heading) => {
  let bearing = Compass.headingBearingRadians(heading)
  if abilityId == "67F8" {
    "corners." ++ Compass.direction4(bearing)
  } else {
    let turn = (abilityId == "67F7" ? -.Math.Constants.pi : Math.Constants.pi) /. 2.0
    "direction." ++ Compass.direction4(bearing +. turn)
  }
}

let spokenCataract = ({event, query}: cataractContext): decision<state> =>
  switch Query.positions(query) {
  | Some([sample]) =>
    switch sample.heading {
    | Some(heading) => {alerts: [authoredAlert(cataractKey(event.abilityId, heading))]}
    | None => {diagnostic: InsufficientEvidence}
    }
  | _ => {diagnostic: InsufficientEvidence}
  }

let coherenceStack = One("6D14")

let encounter = define({
  id: "ew-raid-p2n",
  zoneId: Zone("3EC"),
  initialState,
  triggers: [
    cast("raidwide", Many(["680F", "67F6"]), aoe()),
    cast("doubled-impact", One("680E"), sharedTankBuster()),
    bindPositionCast({
      id: "spoken-cataract",
      eventKind: StartsUsing,
      match: {abilityId: Many(["67F8", "67F7", "67F9"]), source},
      delayMs: Fixed(1000.0),
      request: ({nowMs}: cataractContext) => Some(
        Query.npc({
          bnpcId: 13721.0,
          maxAgeMs: 500.0,
          timeoutMs: 500.0,
          notBeforeMs: nowMs,
          required: [Heading],
        }),
      ),
      postRun: spokenCataract,
    }),
    onCast("tainted-flood", {abilityId: One("6809"), source}, spread(), ~condition=isTarget),
    onCast(
      "predatory-sight",
      {abilityId: One("680A"), source},
      callout("global.doritoStack"),
      ~delayMs=Fixed(3000.0),
    ),
    bindMarker({
      id: "coherence-flare",
      eventKind: HeadMarker,
      match: {markerId: One("0057")},
      condition: isTarget,
      updateState: _ => {hasCoherenceFlare: true, pendingStack: Null.null},
      alert: authoredAlert("flareOnYou"),
    }),
    bindExecution({
      id: "coherence-assignment",
      eventKind: ActionExecution,
      match: {abilityId: coherenceStack},
      updateState: ({state, event}: coherenceContext) => {
        hasCoherenceFlare: false,
        pendingStack: state.hasCoherenceFlare ? Null.null : Null.make(coherenceKey(event)),
      },
    }),
    bindAbility({
      id: "coherence-stack",
      eventKind: ActionEffect,
      match: {abilityId: coherenceStack, targetIndex: 0},
      condition: ({state, event}: coherenceContext) =>
        state.pendingStack->Null.toOption == Some(coherenceKey(event)),
      postRun: ({event}: coherenceContext) => {
        state: initialState(),
        alerts: [authoredAlert("lineStackOn", ~options={values: dict{"player": event.target}})],
      },
    }),
    bindAbility({
      id: "coherence-start",
      eventKind: StartsUsing,
      match: {abilityId: One("6801"), source},
      updateState: _ => initialState(),
    }),
    cast("shockwave", One("6807"), knockback()),
    bindAbility({
      id: "dissociation",
      eventKind: StartsUsing,
      match: {abilityId: One("6806"), source},
      postRun: ({event}: dissociationContext) =>
        switch event.x->Compass.measured {
        | Some(x) if x != 100.0 => {
            alerts: [authoredAlert(x > 100.0 ? "direction.W" : "direction.E")],
          }
        | _ => {diagnostic: InsufficientEvidence}
        },
    }),
  ],
})
