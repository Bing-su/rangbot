open EncounterDefinition

type polarity = | @as("positive") Positive | @as("negative") Negative
type movement = In | Out
type attack = {charge: polarity, move: movement}
type state = {charge: Null.t<polarity>}
type castEvent = {abilityId: string}
type effectEvent = {effectId: string}
type castContext = {event: castEvent, state: state}
type effectContext = {event: effectEvent, world: HuntForcedMarch.world}

@module("#src/content/Responses.res.js") external isYou: effectContext => bool = "isYou"

let source = "Urna Variabilis"
let cast = castFrom(source)
let initialState = () => {charge: Null.null}
let magneticCasts = matchAbility([
  ("98C5", {charge: Positive, move: Out}),
  ("98C7", {charge: Negative, move: Out}),
  ("98C6", {charge: Positive, move: In}),
  ("98C8", {charge: Negative, move: In}),
])

let magneticCleave = ({event, state}: castContext): decision<state> =>
  switch magneticCasts.get(event.abilityId) {
  | None => {}
  | Some(attack) =>
    let move = switch attack.move {
    | In => "in"
    | Out => "out"
    }
    switch state.charge->Null.toOption {
    | None => {alerts: [authoredAlert("move." ++ move, ~options={durationMs: 8000.0})]}
    | Some(charge) =>
      let magnet = charge == attack.charge ? "repel" : "attract"
      {
        state: initialState(),
        alerts: [
          authoredAlert(
            "magneticCleave",
            ~options={durationMs: 8000.0, values: dict{"magnet": magnet, "move": move}},
          ),
        ],
      }
    }
  }

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-urna-variabilis",
  ~zones=Zone("4A7"),
  ~rootActor=HuntCasts.identifyCastOrEffectSource,
  ~initialState,
  [
    cast("proximity-plasma", One("98C2"), callout("global.getOut", ~options={severity: Info})),
    cast("ring-lightning", One("98C3"), callout("global.getIn", ~options={severity: Info})),
    cast("raidwide", Many(["98C4", "98CC"]), aoe()),
    cast("thunderous-shower", One("98CB"), stack()),
    bindEffect({
      id: "magnetron-charge",
      eventKind: GainsEffect,
      match: {effectId: Many(["FE7", "FE8"]), source},
      condition: isYou,
      updateState: ({event}: effectContext) => {
        charge: Null.make(event.effectId == "FE7" ? Positive : Negative),
      },
    }),
    bindAbility({
      id: "magnetic-cleave",
      eventKind: StartsUsing,
      match: {abilityId: Many(magneticCasts.keys), source},
      postRun: magneticCleave,
    }),
  ],
)
