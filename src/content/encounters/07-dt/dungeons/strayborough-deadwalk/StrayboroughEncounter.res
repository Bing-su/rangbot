open EncounterDefinition
module Compass = CompassGeometry

type state = {playerIsGhost: bool, solidLinesNext: bool}
type stateContext = {state: state}
type targetContext = {state: state, event: targetEvent, world: targetWorld}
type line = {x: option<Compass.logCoordinate>}
type lineContext = {event: line, state: state}

let leonogg = "His Royal Headness Leonogg I"
let leonoggCast = castFrom(leonogg)
let traumerei = "Träumerei"
let traumereiCast = castFrom(traumerei)
let phantagenitrix = "Stray Phantagenitrix"
let info = {severity: Info}
let initialState = () => {playerIsGhost: false, solidLinesNext: false}

// Lines centered at x=148 do not produce an x=0 sample.
let lineX = ({event}: lineContext) => event.x->Compass.measured->Option.filter(x => x != 0.0)

let ghostRule = (id, eventKind, playerIsGhost) =>
  bindEffect({
    id,
    eventKind,
    match: {effectId: One("F6D")},
    condition: ({event, world}: targetContext) => isTarget({event, world}),
    updateState: ({state}: targetContext) => {...state, playerIsGhost},
  })

let encounter = define({
  id: "dt-dungeon-strayborough-deadwalk",
  zoneId: Zone("4B4"),
  initialState,
  triggers: [
    leonoggCast("leonogg-malicious-mist", One("8EB1"), aoe()),
    onActionEffect(
      "falling-nightmare",
      {abilityId: One("8EAE"), source: leonogg},
      callout("avoidNightmares", ~options=info),
    ),
    leonoggCast("spirited-charge", One("8EF6"), callout("avoidDolls", ~options=info)),
    leonoggCast("evil-scheme", One("9B02"), callout("avoidExaflares", ~options=info)),
    bindMarker({
      id: "looming-nightmare",
      eventKind: HeadMarker,
      match: {markerId: One("00C5")},
      condition: isTarget,
      alert: authoredAlert("chasingPuddles"),
    }),
    bindMarker({
      id: "last-drop",
      eventKind: HeadMarker,
      match: {markerId: One("00DA")},
      response: tankBuster({}),
    }),
    onCast("sordid-steam", {abilityId: One("8F75"), source: "Jack-in-the-Pot"}, aoe()),
    ghostRule("ghostly-guise-gained", GainsEffect, true),
    ghostRule("ghostly-guise-lost", LosesEffect, false),
    traumereiCast("bitter-regret-middle", One("9113"), callout("global.sides")),
    traumereiCast("bitter-regret-sides", One("9114"), callout("getMiddle")),
    bindAbility({
      id: "ill-intent",
      eventKind: StartsUsing,
      match: {abilityId: One("9AB7"), source: "Stray Geist"},
      condition: ({event, world}: targetContext) => isTarget({event, world}),
      postRun: ({state}: targetContext) => {
        alerts: [authoredAlert(state.playerIsGhost ? "stretchTether" : "ghostThenStretch")],
      },
    }),
    bindAbility({
      id: "fleshbuster",
      eventKind: StartsUsing,
      match: {abilityId: One("911C"), source: traumerei},
      postRun: ({state}: stateContext) => {
        let alert = state.playerIsGhost
          ? authoredAlert("stayGhost", ~options=info)
          : authoredAlert("becomeGhost")
        {alerts: [alert]}
      },
    }),
    bindAbility({
      id: "ghostduster",
      eventKind: StartsUsing,
      match: {abilityId: One("9119"), source: traumerei},
      postRun: ({state}: stateContext) => {
        let alert = state.playerIsGhost
          ? authoredAlert("clearGhost")
          : authoredAlert("avoidGhostTiles", ~options=info)
        {alerts: [alert]}
      },
    }),
    traumereiCast("traumerei-malicious-mist", One("9130"), callout("bleedAoe", ~options=info)),
    bindAbility({
      id: "alternating-lines-next",
      eventKind: ActionEffect,
      match: {abilityId: Many(["9119", "911C"]), source: traumerei},
      updateState: ({state}: stateContext) => {...state, solidLinesNext: false},
    }),
    bindAbility({
      id: "solid-lines-next",
      eventKind: ActionEffect,
      match: {abilityId: One("910D"), source: traumerei},
      updateState: ({state}: stateContext) => {...state, solidLinesNext: true},
    }),
    bindAbility({
      id: "alternating-lines",
      eventKind: StartsUsing,
      match: {abilityId: One("91DC"), source: phantagenitrix},
      condition: ({state}: stateContext) => !state.solidLinesNext,
      suppressMs: Fixed(10000.0),
      alert: authoredAlert("dodgeLines", ~options=info),
    }),
    bindAbility({
      id: "solid-lines",
      eventKind: StartsUsing,
      match: {abilityId: One("91DC"), source: phantagenitrix},
      condition: ({state}: lineContext) => state.solidLinesNext,
      suppressMs: Computed(context => Option.isSome(lineX(context)) ? 1000.0 : 0.0),
      postRun: context =>
        switch lineX(context) {
        | None => {diagnostic: InsufficientEvidence}
        | Some(x) =>
          let key = Compass.round(x) > 149.0 ? "global.goLeft" : "global.goRight"
          {alerts: [authoredAlert(key, ~options=info)]}
        },
    }),
    onActionEffect("ghostcrusher", {abilityId: One("9118"), source: traumerei}, stack()),
  ],
})
