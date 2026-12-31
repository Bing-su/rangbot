open EncounterDefinition
open! FruState
module Rules = FruRules

let fatebreaker = enemy("Fatebreaker")
let image = enemy("Fatebreaker's Image")
let casters = Many([fatebreaker.name, image.name])
let faithElements = matchTethers([("00F9", Fire), ("011F", Lightning)])
let powderBuster = Responses.responses.tankBuster(None)
let powderMarkTrail_postRun = ({world} as context: Responses.context<Responses.target>) =>
  if world.player.isRole("tank", None) && !Responses.isYou(context) {
    announce("tankSwap", ~options=alarm)
  } else {
    powderBuster.evaluate(context)->responseDecision
  }
let utopianPlans = matchAbility([("9CDA", Stacks), ("9CDB", Spread)])
let utopianSky_updateState = ({state, event}: context) => {
  ...state,
  utopian: Null.make(utopianPlans.require(event.abilityId)),
}
let concealClonePlacement_condition = ({state, event}: context) =>
  state.placements->Null.toOption->Option.isSome && event.id->String.startsWith("4")
let concealClonePlacement_updateState = ({event, state, world}: context) =>
  switch (
    state.placements->Null.toOption,
    world.actor(Some(event.id)).reference->Null.toOption,
    event.heading,
  ) {
  | (Some(placements), Some(actor), Compass.Measured(heading)) =>
    let facing = Input.direction8(Compass.headingBearingRadians(heading))
    let placements = Input.collect(placements, event.id, {facing, actor})
    {...state, placements: Null.make(placements)}
  | _ => state
  }

let concealSafe = bindExtraControlDecision({
  id: "conceal-safe",
  eventKind: ActorControlExtra,
  match: {category: One("003F"), param1: One("4")},
  postRun: ({event, state, world}: context): option<Rules.decision> => {
    let placement =
      state.placements->Null.toOption->Option.flatMap(placements => placements->Dict.get(event.id))
    switch (state.utopian->Null.toOption, placement) {
    | (Some(utopian), Some({facing, actor}))
      if world.actor(Some(event.id)).matchesReference(Null.make(actor)) =>
      let opposite = rotate8(facing, 4.0)
      let concealSafe = state.concealSafe->Array.filter(dir => dir != facing && dir != opposite)
      switch concealSafe {
      | [first, second] =>
        let values = dict{"first": first, "second": second, "followup": utopianKey(utopian)}
        Some({
          state: {...state, placements: Null.null, concealSafe},
          alerts: [authoredAlert("concealSafe", ~options={durationMs: 8000.0, values})],
        })
      | _ => Some({state: {...state, concealSafe}})
      }
    | _ => None
    }
  },
})
let burnishedGlory_updateState = ({state}: context) => {
  ...state,
  faithTethers: Null.make(state.faithTethers->Null.toOption->Option.getOr([])),
  placements: Null.null,
}
let fallOfFaith_postRun = ({state, event, world}: context): option<Rules.decision> =>
  switch state.faithTethers->Null.toOption {
  | Some(tethers) if tethers->Array.length < 4 =>
    let id = event.sourceId ++ "/" ++ event.targetId ++ "/" ++ event.id
    if tethers->Array.some(tether => tether.id == id) {
      None
    } else {
      let element = faithElements.require(event.id)
      let faithTethers = tethers->Array.concat([{id, element}])
      let next = {...state, faithTethers: Null.make(faithTethers)}
      let alert = switch faithTethers {
      | [first, second, third, fourth] =>
        let values = dict{
          "first": elementKey(first.element),
          "second": elementKey(second.element),
          "third": elementKey(third.element),
          "fourth": elementKey(fourth.element),
        }
        authoredAlert("faithOrder", ~options={...info, durationMs: 12200.0, values})
      | _ =>
        let local = world.player.matches(event.targetId)
        let values = dict{
          "number": Numeric(Int.toFloat(faithTethers->Array.length)),
          "element": Text(elementKey(element)),
          "target": Text(event.target),
        }
        withValues(
          authoredAlert(
            local ? "faithOnYou" : "faithOnPlayer",
            ~options={severity: local ? Alert : Info},
          ),
          values,
        )
      }
      Some({state: next, alerts: [alert]})
    }
  | _ => None
  }

let rules = [
  bindAbilitySources({
    id: "cyclonic-break-fire",
    eventKind: StartsUsing,
    match: {sources: casters, abilityId: Many(["9CD0", "9D89"])},
    alert: authoredAlert("clockPairs", ~options={durationMs: 8000.0}),
  }),
  bindAbilitySources({
    id: "cyclonic-break-lightning",
    eventKind: StartsUsing,
    match: {sources: casters, abilityId: Many(["9CD4", "9D8A"])},
    alert: authoredAlert("clockSpread", ~options={durationMs: 8000.0}),
  }),
  fatebreaker.decideCast("powder-mark-trail", ["9CE8"], powderMarkTrail_postRun),
  bindAbility({
    id: "utopian-sky",
    eventKind: StartsUsing,
    match: {abilityId: Many(utopianPlans.keys)},
    updateState: utopianSky_updateState,
  }),
  observeActor({
    id: "conceal-clone-placement",
    eventKind: ActorSetPos,
    condition: concealClonePlacement_condition,
    updateState: concealClonePlacement_updateState,
  }),
  concealSafe,
  fatebreaker.cast(
    "burnished-glory",
    ["9CEA"],
    callout("bleedAoe", ~options=info),
    ~updateState=burnishedGlory_updateState,
  ),
  fatebreaker.cast(
    "burnt-strike-fire",
    ["9CC1"],
    callout("lineThenKnockback", ~options={durationMs: 8000.0}),
  ),
  fatebreaker.cast(
    "burnt-strike-lightning",
    ["9CC5"],
    callout("lineThenOut", ~options={durationMs: 8000.0}),
  ),
  image.cast(
    "turn-of-the-heavens-fire",
    ["9CD6"],
    callout("lightningSafe", ~options={severity: Info, durationMs: 10000.0}),
  ),
  image.cast(
    "turn-of-the-heavens-lightning",
    ["9CD7"],
    callout("fireSafe", ~options={severity: Info, durationMs: 10000.0}),
  ),
  bindTetherSourcesDecision({
    id: "fall-of-faith",
    eventKind: Tether,
    match: {sources: casters, id: Many(faithElements.keys)},
    postRun: fallOfFaith_postRun,
  }),
]
