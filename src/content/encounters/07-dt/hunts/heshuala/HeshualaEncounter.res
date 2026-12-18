open EncounterDefinition

type safe = | @as("cardinals") Cardinals | @as("intercards") Intercards
type state = {safe: Null.t<safe>}
type effect = {effectId: string}
type context = {state: state, event: effect}

let source = "Heshuala"
let initialState = () => {safe: Null.null}

let identify = (event: rootEvent) =>
  switch event.kind {
  | "StartsUsing" => event.sourceId
  | "GainsEffect" | "LosesEffect" => event.targetId
  | _ => None
  }

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-heshuala",
  ~zones=Zone("4A7"),
  ~rootActor=identify,
  ~initialState,
  [
    castFrom(source)("electrical-overload", One("98C1"), aoe()),
    bindEffect({
      id: "stored",
      eventKind: GainsEffect,
      match: {effectId: Many(["F89", "F8A"]), target: source},
      updateState: ({event}: context) => {
        safe: Null.make(event.effectId == "F89" ? Intercards : Cardinals),
      },
      postRun: ({state}: context) => {
        let key =
          state.safe->Null.toOption == Some(Cardinals) ? "laterCardinals" : "laterIntercards"
        {alerts: [authoredAlert(key, ~options={severity: Info})]}
      },
    }),
    bindEffect({
      id: "release",
      eventKind: LosesEffect,
      match: {effectId: One("F8B"), target: source},
      postRun: ({state}: context) =>
        switch state.safe->Null.toOption {
        | None => {diagnostic: InsufficientEvidence}
        | Some(safe) =>
          let key = switch safe {
          | Cardinals => "cardinals"
          | Intercards => "intercards"
          }
          {state: initialState(), alerts: [authoredAlert(key)]}
        },
    }),
  ],
)
