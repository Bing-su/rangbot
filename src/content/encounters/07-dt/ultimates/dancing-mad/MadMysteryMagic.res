open EncounterDefinition
open! MadState
module Rules = MadRules
open MadPhase

let markers: matchTable<(magicElement, bool)> = matchMarkers([
  ("02A1", ((Fire: magicElement), false)),
  ("02A2", (Fire, true)),
  ("02A3", (Ice, false)),
  ("02A4", (Ice, true)),
  ("02A5", (Thunder, false)),
  ("02A6", (Thunder, true)),
])
let iceAndThunder = (ice, thunder) =>
  switch (ice, thunder) {
  | (true, true) => "magicAvoidBoth"
  | (true, false) => "magicLineOnly"
  | (false, true) => "magicConeOnly"
  | (false, false) => "magicConeAndLine"
  }
let fireMovement = ({tells, fireMarker}: magic) =>
  switch (tells->Dict.get("fire"), fireMarker->Null.toOption) {
  // A false fire tell reverses the stack/spread interpretation of the player mark.
  | (Some(real), Some(marker)) => Some((marker == Spread) == real ? "spread" : "stack")
  | _ => None
  }
let mysteryMagicTells_condition = ({state}: context) => state.phase == P1 || state.phase == P4
let mysteryMagicTells_updateState = ({state, event, nowMs}: context) =>
  switch markers.get(event.markerId) {
  | None => state
  | Some((element, real)) =>
    let element = magicKey(element)
    let tells = Input.collect(state.magic.tells, element, real)
    let tellTimes = Input.collect(state.magic.tellTimes, element, nowMs)
    {...state, magic: {...state.magic, tells, tellTimes}}
  }
let mysteryMagicFireMarker_updateState = ({state, event}: context) => {
  ...state,
  magic: {...state.magic, fireMarker: Null.make(event.markerId == "007F" ? Spread : Stack)},
}

let mysteryMagicIceFire_postRun = ({state}: context) =>
  switch (state.magic.tells->Dict.get("ice"), fireMovement(state.magic)) {
  | (Some(ice), Some(fire)) =>
    let values = dict{"fire": fire, "ice": ice ? "avoid" : "inCone"}
    Some(Rules.alerts([authoredAlert("magicIceFire", ~options={...Rules.info, values})]))
  | _ => None
  }
let mysteryMagicIceThunder_postRun = ({state}: context) =>
  switch (state.magic.tells->Dict.get("ice"), state.magic.tells->Dict.get("thunder")) {
  | (Some(ice), Some(thunder)) => Some(Rules.infoAlert(iceAndThunder(ice, thunder)))
  | _ => None
  }
let mysteryMagicIcePuddles_condition = ({state} as context: context) =>
  inP1(context) && hasOnlyIceTell(state.magic)
let mysteryMagicIcePuddles_postRun = ({state}: context) => {
  let ice = state.magic.tells->Dict.get("ice") == Some(true) ? "avoid" : "inCone"
  let alert = switch state.image.tether->Null.toOption {
  | Some(Unknown) =>
    authoredAlert("magicIcePuddles", ~options={...Rules.info, values: dict{"ice": ice}})
  | tether =>
    let movement = tether == Some(Vitrophyre) ? "spread" : "middle"
    authoredAlert(
      "magicIcePuddlesMove",
      ~options={...Rules.info, values: dict{"ice": ice, "movement": movement}},
    )
  }
  Rules.alerts([alert])
}
let mysteryMagicFireThunder_postRun = ({state}: context) =>
  switch (fireMovement(state.magic), state.magic.tells->Dict.get("thunder")) {
  | (Some(fire), Some(thunder)) =>
    let values = dict{"fire": fire, "thunder": thunder ? "avoid" : "inLine"}
    let alert = switch state.towers.gaze->Null.toOption {
    | None => authoredAlert("magicFireThunder", ~options={...Rules.info, values})
    | Some(gaze) =>
      authoredAlert(
        "magicFireThunderGaze",
        ~options={...Rules.info, values: Input.collect(values, "gaze", gazeKey(gaze))},
      )
    }
    Some(Rules.alerts([alert]))
  | _ => None
  }
let mysteryMagicClearTells_postRun = ({state}: context): Rules.decision => {
  state: {...state, magic: initialMagic()},
}

let rules = [
  bindMarker({
    id: "mystery-magic-tells",
    eventKind: HeadMarker,
    match: {markerId: Many(["02A1", "02A2", "02A3", "02A4", "02A5", "02A6"])},
    condition: mysteryMagicTells_condition,
    updateState: mysteryMagicTells_updateState,
  }),
  bindMarker({
    id: "mystery-magic-fire-marker",
    eventKind: HeadMarker,
    match: {markerId: Many(["007F", "0080"])},
    condition: inP1,
    suppressMs: Fixed(2000.0),
    updateState: mysteryMagicFireMarker_updateState,
  }),
  bindAbilityDecision({
    id: "mystery-magic-ice-fire",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: One("BA94")},
    condition: inP1,
    postRun: mysteryMagicIceFire_postRun,
  }),
  bindAbilityDecision({
    id: "mystery-magic-ice-thunder",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: One("BA94")},
    postRun: mysteryMagicIceThunder_postRun,
  }),
  bindAbility({
    id: "mystery-magic-ice-puddles",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: One("BA95")},
    condition: mysteryMagicIcePuddles_condition,
    postRun: mysteryMagicIcePuddles_postRun,
  }),
  bindAbilityDecision({
    id: "mystery-magic-fire-thunder",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: One("BA94")},
    condition: inP1,
    postRun: mysteryMagicFireThunder_postRun,
  }),
  bindAbilitySources({
    id: "mystery-magic-clear-tells",
    eventKind: StartsUsing,
    match: {sources: Many([kefka, neoExdeath]), abilityId: Many(["BA94", "C622", "BB14"])},
    delayMs: Fixed(200.0),
    task: {cancelOn: endKefkaPhase},
    postRun: mysteryMagicClearTells_postRun,
  }),
]
