open EncounterDefinition
open! FruState
module Rules = FruRules

let fatebreaker = "Fatebreaker"
let image = "Fatebreaker's Image"
let casters = Many([fatebreaker, image])
external asTankResponse: castOutput => response<context, state> = "%identity"
let tankBuster = EncounterDefinition.tankBuster({})->asTankResponse
let powderMarkTrail_postRun = ({world} as context: context) =>
  if world.player.isRole("tank") && !isYou(context) {
    Rules.alerts([authoredAlert("tankSwap", ~options={severity: Alarm})])
  } else {
    tankBuster.evaluate(context)
  }
let utopianSky_updateState = ({state, event}: context) => {
  ...state,
  utopian: Null.make(event.abilityId == "9CDA" ? Stacks : Spread),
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
      let element = event.id == "00F9" ? Fire : Lightning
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
        authoredAlert("faithOrder", ~options={...Rules.info, durationMs: 12200.0, values})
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
  bindAbility({
    id: "powder-mark-trail",
    eventKind: StartsUsing,
    match: {source: fatebreaker, abilityId: One("9CE8")},
    postRun: powderMarkTrail_postRun,
  }),
  bindAbility({
    id: "utopian-sky",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9CDA", "9CDB"])},
    updateState: utopianSky_updateState,
  }),
  Rules.bindSetPosition({
    id: "conceal-clone-placement",
    eventKind: ActorSetPos,
    condition: concealClonePlacement_condition,
    updateState: concealClonePlacement_updateState,
  }),
  concealSafe,
  bindAbility({
    id: "burnished-glory",
    eventKind: StartsUsing,
    match: {source: fatebreaker, abilityId: One("9CEA")},
    alert: authoredAlert("bleedAoe", ~options={severity: Info}),
    updateState: burnishedGlory_updateState,
  }),
  bindAbility({
    id: "burnt-strike-fire",
    eventKind: StartsUsing,
    match: {source: fatebreaker, abilityId: One("9CC1")},
    alert: authoredAlert("lineThenKnockback", ~options={durationMs: 8000.0}),
  }),
  bindAbility({
    id: "burnt-strike-lightning",
    eventKind: StartsUsing,
    match: {source: fatebreaker, abilityId: One("9CC5")},
    alert: authoredAlert("lineThenOut", ~options={durationMs: 8000.0}),
  }),
  bindAbility({
    id: "turn-of-the-heavens-fire",
    eventKind: StartsUsing,
    match: {source: image, abilityId: One("9CD6")},
    alert: authoredAlert("lightningSafe", ~options={severity: Info, durationMs: 10000.0}),
  }),
  bindAbility({
    id: "turn-of-the-heavens-lightning",
    eventKind: StartsUsing,
    match: {source: image, abilityId: One("9CD7")},
    alert: authoredAlert("fireSafe", ~options={severity: Info, durationMs: 10000.0}),
  }),
  Rules.tetherSources({
    id: "fall-of-faith",
    eventKind: Tether,
    match: {sources: casters, id: Many(["00F9", "011F"])},
    postRun: fallOfFaith_postRun,
  }),
]
