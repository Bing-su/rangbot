open EncounterDefinition

type state = {footOrder: array<string>}
type gain = {count: string}
type context = Mechanic.context<state, gain>

let source = "Forgiven Emulation"
let feet = Map.fromArray([("395", "NE"), ("396", "NW"), ("397", "SE"), ("398", "SW")])
let empty = () => {footOrder: []}

let touchdown = ({event, localState}: context): Mechanic.decision<state> =>
  switch feet->Map.get(event.count) {
  | Some(direction) if !(localState.footOrder->Array.includes(direction)) =>
    let footOrder = localState.footOrder->Array.concat([direction])
    let localState = {footOrder: footOrder}
    switch footOrder {
    | [first, _, _, last] => {
        localState,
        alerts: [
          authoredAlert(
            "touchdown",
            ~options={severity: Info, values: dict{"first": first, "last": last}},
          ),
        ],
      }
    | _ => {localState: localState}
    }
  | _ => {}
  }

let encounter = TraverseFloor.restarting(
  ~id="dt-deep-dungeon-pilgrims-traverse-11-20",
  ~zoneId="502",
  [
    Mechanic.make(
      ~id="touchdown",
      ~initial=empty,
      [
        Mechanic.gain({match: {effectId: One("808"), target: source}, postRun: touchdown}),
        Mechanic.resetOnExecution({abilityId: One("A9BF"), source}),
      ],
    ),
    onHeadMarker("bare-root-planting", One("0017"), callout("seedOnYou"), ~condition=isTarget),
  ],
)
