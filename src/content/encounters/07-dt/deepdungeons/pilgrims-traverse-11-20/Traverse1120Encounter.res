open EncounterDefinition

type state = {footOrder: array<string>}
type gain = {count: string}
type context = {event: gain, state: state}

let source = "Forgiven Emulation"
let feet = Map.fromArray([("395", "NE"), ("396", "NW"), ("397", "SE"), ("398", "SW")])
let initialState = () => {footOrder: []}

let touchdown = ({event, state}: context): decision<state> =>
  switch feet->Map.get(event.count) {
  | Some(direction) if !(state.footOrder->Array.includes(direction)) =>
    let footOrder = state.footOrder->Array.concat([direction])
    let state = {footOrder: footOrder}
    switch footOrder {
    | [first, _, _, last] => {
        state,
        alerts: [
          authoredAlert(
            "touchdown",
            ~options={severity: Info, values: dict{"first": first, "last": last}},
          ),
        ],
      }
    | _ => {state: state}
    }
  | _ => {}
  }

let encounter = TraverseFloor.restarting(
  ~id="dt-deep-dungeon-pilgrims-traverse-11-20",
  ~zoneId="502",
  ~initialState,
  [
    bindEffect({
      id: "touchdown",
      eventKind: GainsEffect,
      match: {effectId: One("808"), target: source},
      postRun: touchdown,
    }),
    bindAbility({
      id: "touchdown-cleanup",
      eventKind: ActionEffect,
      match: {abilityId: One("A9BF"), source},
      updateState: _ => initialState(),
    }),
    bindMarker({
      id: "bare-root-planting",
      eventKind: HeadMarker,
      match: {markerId: One("0017")},
      condition: isTarget,
      alert: authoredAlert("seedOnYou"),
    }),
  ],
)
