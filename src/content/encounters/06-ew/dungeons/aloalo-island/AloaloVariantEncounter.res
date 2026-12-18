open EncounterDefinition

type state = AloaloVariantState.state
type stateContext = {state: state}
type executionContext = {state: state, event: ActionExecutions.fields}

let quaqua = "Quaqua"
let quaquaCast = castFrom(quaqua)
let ketuduke = "Ketuduke"
let ketudukeCast = castFrom(ketuduke)
let statice = "Statice"
let staticeCast = castFrom(statice)
let loquloquiCast = castFrom("Loquloqui")
let armaments = ["awayFromOrbs", "underOrbs", "underDonutAwayFromAxe"]
let info = {severity: Info}

let ketudukeActive = ({state}: stateContext) => state.ketudukeActive

let loadBullet = ({state, event}: executionContext) => {
  let action = ActionExecutions.actionExecutionKey(event)
  switch state.reload->Null.toOption {
  | Some(reload) if !(reload.actions->Array.includes(action)) =>
    let actions = reload.actions->Array.concat([action])
    let failed =
      event.abilityId == "8926"
        ? reload.failed->Array.concat([Array.length(actions)])
        : reload.failed
    {...state, reload: Null.make({AloaloVariantState.actions, failed})}
  | _ => state
  }
}

let triggerHappy = ({state}: stateContext): decision<state> => {
  let alert = switch state.reload->Null.toOption {
  | Some(reload) if reload.actions->Array.length == 6 && reload.failed->Array.length == 2 =>
    let safe = reload.failed->Array.map(chamber => Int.toString(chamber))->Array.join(", ")
    authoredAlert("safeChambers", ~options={...info, values: dict{"safe": safe}})
  | _ => authoredAlert("watchChambers", ~options=info)
  }
  {state: {...state, reload: Null.null}, alerts: [alert]}
}

let encounter = define({
  id: "ew-dungeon-aloalo-island",
  zoneId: Zone("498"),
  initialState: AloaloVariantState.initialState,
  triggers: [
    onCast("soundwave", {abilityId: One("8869"), source: "Aloalo Ahool"}, aoe()),
    quaquaCast("made-magic", One("8B94"), aoe()),
    bindAbility({
      id: "arcane-armaments",
      eventKind: StartsUsing,
      match: {abilityId: One("8B88"), source: quaqua},
      postRun: ({state}: stateContext) => {
        let message = armaments->Array.get(state.armaments)->Option.getOr("underDonutAwayFromAxe")
        {
          state: {...state, armaments: state.armaments + 1},
          alerts: [authoredAlert(message, ~options=info)],
        }
      },
    }),
    quaquaCast("armaments-knockback", One("8B8C"), callout("threeKnockbacks", ~options=info)),
    quaquaCast("armaments-rout", One("8B90"), callout("fourCharges", ~options=info)),
    quaquaCast("water-spear", One("8B9F"), callout("awayFromSpears", ~options=info)),
    quaquaCast("poison-spear", One("8BA3"), callout("spreadingSpearPuddles", ~options=info)),
    quaquaCast("violet-storm", One("8B95"), getBehind()),
    bindAbility({
      id: "arcane-intervention",
      eventKind: StartsUsing,
      match: {abilityId: One("8BAE"), source: quaqua},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("lookAwayFromRings", ~options=info),
    }),
    bindAbility({
      id: "tidal-roar",
      eventKind: StartsUsing,
      match: {abilityId: One("8AA5"), source: ketuduke},
      updateState: ({state}: stateContext) => {...state, ketudukeActive: true},
      response: aoe(),
    }),
    ketudukeCast(
      "encroaching-twintides",
      One("8A9F"),
      callout("inThenOut", ~options={...info, speechKey: "global.inThenOutSpeech"}),
    ),
    ketudukeCast(
      "receding-twintides",
      One("8A9D"),
      callout("outThenIn", ~options={...info, speechKey: "global.outThenInSpeech"}),
    ),
    ketudukeCast("fluke-typhoon", One("8A84"), callout("bubblesTwoTiles", ~options=info)),
    bindTether({
      id: "water-three",
      eventKind: Tether,
      match: {id: One("0001"), source: "Summoned Apa"},
      condition: isTarget,
      alert: authoredAlert("stretchTether", ~options=info),
    }),
    ketudukeCast("tidal-wave", One("8D12"), callout("knockbackThenBubble")),
    bindCombatant({
      id: "zaratan",
      eventKind: AddedCombatant,
      match: {npcNameId: One("12539"), npcBaseId: One("16538")},
      condition: ketudukeActive,
      suppressMs: Fixed(5000.0),
      delayMs: Fixed(16000.0),
      alert: authoredAlert("behindNonBubbledZaratan"),
    }),
    bindCombatant({
      id: "ogrebon",
      eventKind: AddedCombatant,
      match: {npcNameId: One("12540")},
      condition: ketudukeActive,
      suppressMs: Fixed(5000.0),
      delayMs: Fixed(18000.0),
      alert: authoredAlert("getInBubble"),
    }),
    ketudukeCast("hydroblast", One("8AA3"), tankBuster({})),
  ]
  ->Array.concat(AloaloVariantLala.rules)
  ->Array.concat([
    staticeCast("beguiling-glitter", One("892F"), knockback()),
    bindAbility({
      id: "trick-reload",
      eventKind: StartsUsing,
      match: {abilityId: One("892A"), source: statice},
      updateState: ({state}: stateContext) => {
        ...state,
        reload: Null.make({AloaloVariantState.actions: [], failed: []}),
      },
    }),
    bindAbility({
      id: "load-bullet",
      eventKind: ActionEffect,
      match: {abilityId: Many(["8925", "8926"]), source: statice},
      updateState: loadBullet,
    }),
    bindAbility({
      id: "trigger-happy",
      eventKind: StartsUsing,
      match: {abilityId: One("892B"), source: statice},
      postRun: triggerHappy,
    }),
    staticeCast("aero-four", One("8929"), aoe()),
    staticeCast("trickshot", One("8928"), tankBuster({})),
    staticeCast("fair-flight", One("8946"), callout("standOnCushion", ~options=info)),
    loquloquiCast("long-lost-light", One("87BC"), aoe()),
    loquloquiCast(
      "o-life-flourish",
      One("87C4"),
      callout("glowingAddsExpand", ~options={...info, durationMs: 10000.0}),
    ),
    loquloquiCast("protective-will", One("87BE"), tankBuster({})),
    loquloquiCast(
      "o-petals-unfurl",
      One("87C5"),
      callout("awayFromTetherEnds", ~options={...info, durationMs: 10000.0}),
    ),
    loquloquiCast("land-wave", One("87BD"), getBehind()),
    loquloquiCast(
      "o-isle-bloom",
      One("87C7"),
      callout("afterLastBloom", ~options={...info, durationMs: 10000.0}),
    ),
    loquloquiCast(
      "sanctuary",
      One("87CA"),
      callout("global.getOut", ~options={durationMs: 4500.0}),
    ),
    loquloquiCast(
      "stirring-of-spirits",
      One("87CB"),
      callout("fiveKnockbacks", ~options={durationMs: 10000.0}),
    ),
  ]),
})
