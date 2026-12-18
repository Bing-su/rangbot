open EncounterDefinition

type event = {x: option<CompassGeometry.logCoordinate>}
type context = {event: event, world: ObservedCombat.world}

@val @scope("Math") external absolute: float => float = "abs"

let explosiveEdge = ({event}: context) => {
  switch event.x->CompassGeometry.measured {
  | None => None
  | Some(x) =>
    // The two blasts are centred at x=650, or at x=650 ± 15.
    if absolute(x -. 650.0) < 0.1 {
      Some("eastWestEdge")
    } else if absolute(x -. 635.0) < 0.1 || absolute(x -. 665.0) < 0.1 {
      Some("northSouthEdge")
    } else {
      None
    }
  }
}

let source = "Chi"
let cast = HuntCasts.from(source)

let sequence = (id, abilityId, key) =>
  cast(id, One(abilityId), callout(key, ~options={severity: Info, speechKey: key ++ "Speech"}))

let encounter = HuntCasts.encounter(
  ~id="ew-hunt-chi",
  ~zones=Zone("3C0"),
  ~resetOn=[combatReset(Entered)],
  [
    cast(
      "carapace-donut",
      Many(["6561", "6254"]),
      callout("global.getUnder", ~options={severity: Info}),
    ),
    cast("carapace-line", Many(["6562", "6255"]), callout("global.sides")),
    cast("rear-guns", One("656A"), callout("global.goFront")),
    cast("fore-arms", One("6567"), getBehind()),
    sequence("rear-then-fore", "656B", "frontThenBack"),
    sequence("fore-then-rear", "6568", "backThenFront"),
    sequence("donut-then-fore", "6563", "underBack"),
    sequence("line-then-fore", "6565", "sidesBack"),
    sequence("donut-then-rear", "6564", "underFront"),
    sequence("line-then-rear", "6566", "sidesFront"),
    cast("missile-shower", One("6571"), aoe()),
    cast("hellburner", One("6574"), tankCleave(~options={severity: Alert}, ())),
    bindAbility({
      id: "thermobaric-explosive",
      eventKind: StartsUsing,
      match: {abilityId: One("656E"), source},
      condition: context => ObservedCombat.observedInCombat(context.world.combatState(None)),
      // A malformed first observation must leave the other blast eligible to warn.
      suppressMs: Computed(context => Option.isSome(explosiveEdge(context)) ? 1000.0 : 0.0),
      postRun: context =>
        switch explosiveEdge(context) {
        | Some(edge) => {alerts: [authoredAlert(edge, ~options={severity: Info})]}
        | None => {diagnostic: InsufficientEvidence}
        },
    }),
  ],
)
