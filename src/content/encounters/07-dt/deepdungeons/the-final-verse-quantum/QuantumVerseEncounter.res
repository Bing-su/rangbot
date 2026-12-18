open EncounterDefinition
module Mechanics = FinalVerseMechanics
module Positions = QuantumVersePositions

type cast = {abilityId: string, castTimeMs: float}
type targeted = {targetId: string, target: string}
type gain = {targetId: string, effectId: string, count: string, target: string}
type marker = {markerId: string, targetId: string}
type context<'event> = Positions.context<'event>
type state = Positions.state

@val @scope("Number") external parseInt: (string, int) => float = "parseInt"

let grief = Mechanics.grief
let eater = Mechanics.eater
let castGrief = castFrom(grief)
let castEater = castFrom(eater)
let info = {severity: Info}
let comboState: Mechanics.comboState<state> = {
  read: state => {blade: state.blade, followup: state.followup},
  update: (state, combo) => {...state, blade: combo.blade, followup: combo.followup},
}

let bladeAndFollowup = Mechanics.comboTriggers(
  {
    durationMs: 8000.0,
    triggerIds: {blade: "blade", followup: "ball-or-chains", move: "ball-move"},
    bladeFirst: {blade: {sides: "AC46", middle: "AC47"}, followup: {ball: "AC49", chains: "AC4B"}},
    followupFirst: {
      blade: {sides: "AC4C", middle: "AC4D"},
      followup: {ball: "AC41", chains: "AC44"},
    },
    bladeFinisher: "AC4E",
  },
  comboState,
)

let towerOpening = "opening/main/abyssal-dawn-abyssal-sun-453"
let towerPrediction = "drain-one/main/abyssal-sun-prediction"
let towerThird = "spinelash-three/main/abyssal-dawn-abyssal-sun-12571"
let towerEvents = Many([towerOpening, towerPrediction, towerThird])

let quantumLevel = (state: state) =>
  state.offerings->Dict.valuesToArray->Array.reduce(0.0, (total, count) => total +. count)
let towerBleed = ({state}: timelineContext<state>) =>
  state->Option.mapOr(false, state => quantumLevel(state) >= 35.0)

let towers = [
  bindTimelineCue({
    id: "tower-light-vengeance",
    on: {kind: TimelineCue, eventId: Many([towerOpening, towerPrediction]), beforeMs: 16000.0},
    condition: towerBleed,
    alert: authoredAlert("towerLight", ~options=info),
  }),
  bindTimelineCue({
    id: "towers",
    on: {kind: TimelineCue, eventId: towerEvents, beforeMs: 4000.0},
    condition: context => !towerBleed(context),
    alert: authoredAlert("towersThenAoe"),
  }),
  bindTimelineCue({
    id: "towers-bleed",
    on: {kind: TimelineCue, eventId: towerEvents, beforeMs: 4000.0},
    condition: towerBleed,
    alert: authoredAlert("towersThenBleed"),
  }),
  bindEffectTargets({
    id: "offerings",
    eventKind: GainsEffect,
    match: {effectId: Many(["24A", "3FA", "11DA", "11DB", "11DC"]), targets: Mechanics.bosses},
    updateState: ({event, state}: context<gain>) => {
      let offerings = state.offerings->Dict.copy
      offerings->Dict.set(event.effectId, parseInt(event.count, 16))
      {...state, offerings}
    },
  }),
]

let gainOnYou = ({event, world}: context<gain>) => world.player.matches(event.targetId)
let markerOnYou = ({event, world}: context<marker>) => world.player.matches(event.targetId)

let namedTarget = (you, other, {event, world}: context<targeted>): decision<state> => {
  let alert = world.player.matches(event.targetId)
    ? authoredAlert(you, ~options=info)
    : authoredAlert(other, ~options={...info, values: dict{"player": event.target}})
  {alerts: [alert]}
}

let spinelash = ({event, world}: context<targeted>): decision<state> => {
  let alert = if world.player.matches(event.targetId) {
    authoredAlert("spinelashSelf")
  } else if event.target == "" {
    authoredAlert("spinelash")
  } else {
    authoredAlert("spinelashOther", ~options={values: dict{"player": event.target}})
  }
  {alerts: [alert]}
}

let drainDelay = (instantId, lead, {event}: context<cast>) =>
  event.abilityId == instantId ? 0.0 : ReactionTiming.remaining(event.castTimeMs, lead)

let encounter = define({
  id: "dt-deep-dungeon-the-final-verse-quantum",
  zoneId: Zone("51F"),
  initialState: Positions.initialState,
  resetOn: [actorControlReset(One("4000000F"))],
  triggers: towers
  ->Array.concat(Mechanics.vengeanceTriggers)
  ->Array.concat(Positions.triggers)
  ->Array.concat([
    bindMarker({
      id: "partner-stack",
      eventKind: HeadMarker,
      match: {markerId: Many(["004D", "004E"])},
      condition: markerOnYou,
      postRun: ({event}: context<marker>) => {
        let key = event.markerId == "004D" ? "darkPartner" : "lightPartner"
        {alerts: [authoredAlert(key, ~options=info)]}
      },
    }),
  ])
  ->Array.concat(bladeAndFollowup)
  ->Array.concat([
    bindMarker({
      id: "stack-for-chains",
      eventKind: HeadMarker,
      match: {markerId: One("0061")},
      condition: isTarget,
      alert: authoredAlert("stackForChains", ~options=info),
    }),
    bindEffect({
      id: "break-chains",
      eventKind: GainsEffect,
      match: {effectId: Many(["301", "11D3"])},
      condition: gainOnYou,
      postRun: ({state}: context<gain>) => {
        alerts: [authoredAlert(quantumLevel(state) < 20.0 ? "breakChains" : "breakSearingChains")],
      },
    }),
    bindMarker({
      id: "spinelash",
      eventKind: HeadMarker,
      match: {markerId: One("0017")},
      postRun: spinelash,
    }),
    bindCombatant({
      id: "vodoriga",
      eventKind: AddedCombatant,
      match: {npcNameId: One("14039")},
      alert: authoredAlert("killAdd", ~options=info),
    }),
    castEater("shackles", Many(["AC72", "AF01"]), callout("shackles", ~options=info)),
    bindTether({
      id: "hellish-earth-tether",
      eventKind: Tether,
      match: {id: One("0005"), source: grief},
      postRun: namedTarget("tetherSelf", "tetherOther", _),
    }),
    castGrief("hellish-earth-draw-in", One("AC78"), callout("aoeDrawIn")),
    bindEffect({
      id: "hellish-earth-gain",
      eventKind: GainsEffect,
      match: {effectId: One("11D6")},
      condition: gainOnYou,
      updateState: ({state}: context<gain>) => {...state, hellishEarth: true},
    }),
    bindCombatant({
      id: "arcane-font",
      eventKind: AddedCombatant,
      match: {npcNameId: One("14042")},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("killTowers", ~options=info),
    }),
    bindAbility({
      id: "eruption",
      eventKind: StartsUsing,
      match: {abilityId: One("AC7C"), source: grief},
      suppressMs: Fixed(7000.0),
      postRun: ({state}: Positions.stateContext) => {
        state: {...state, eruptions: state.eruptions + 1},
        alerts: state.hellishEarth && state.eruptions < 2
          ? []
          : [authoredAlert("baitThree", ~options=info)],
      },
    }),
    bindAbility({
      id: "lashings-position",
      eventKind: StartsUsing,
      match: {abilityId: Many(["AC7D", "AC7E"]), source: grief},
      updateState: ({event, state}: context<cast>) => {
        ...state,
        lashings: Null.make(event.abilityId == "AC7D" ? "left" : "right"),
      },
    }),
    castGrief("lashings-tankbuster", One("AC7F"), callout("tankbusterBleed")),
    bindAbility({
      id: "lashings-laser",
      eventKind: StartsUsing,
      match: {abilityId: One("AC81"), source: grief},
      postRun: ({state}: Positions.stateContext) => {
        let side = state.lashings->Null.toOption->Option.getOr("unknown")
        {
          state: {...state, lashings: Null.null},
          alerts: [authoredAlert("avoidLaser", ~options={...info, values: dict{"side": side}})],
        }
      },
    }),
    castEater("unholy-darkness", Many(["AC84", "AC90"]), callout("bleedAoe")),
    castEater("crime-and-punishment", One("AC85"), callout("getDark", ~options=info)),
    bindAbility({
      id: "first-sin-bearer",
      eventKind: ActionEffect,
      match: {abilityId: One("AC86"), source: eater},
      postRun: namedTarget("sinBearerSelf", "sinBearerOther", _),
    }),
    bindEffect({
      id: "sin-bearer-gain",
      eventKind: GainsEffect,
      match: {effectId: One("11D7")},
      condition: gainOnYou,
      postRun: ({event, state}: context<gain>) => {
        state: {...state, sinBearer: true},
        alerts: parseInt(event.count, 16) == 14.0 ? [authoredAlert("passSinBearer")] : [],
      },
    }),
    bindEffect({
      id: "sin-bearer-lose",
      eventKind: LosesEffect,
      match: {effectId: One("11D7")},
      condition: gainOnYou,
      updateState: ({state}: context<gain>) => {...state, sinBearer: false},
    }),
    bindEffect({
      id: "doom",
      eventKind: GainsEffect,
      match: {effectId: One("11F2")},
      condition: ({world}: context<gain>) => world.player.hasCapability("cleanse"),
      postRun: ({event}: context<gain>) => {
        alerts: [authoredAlert("cleanseDoom", ~options={values: dict{"player": event.target}})],
      },
    }),
    bindAbility({
      id: "light-drain-aether",
      eventKind: StartsUsing,
      match: {abilityId: Many(["AC61", "AC62"]), source: grief},
      delayMs: Computed(drainDelay("AC61", 5000.0, _)),
      postRun: ({state}: context<cast>) => {
        let key = state.sinBearer ? "stayDark" : "getLight"
        {alerts: [authoredAlert(key, ~options=info)]}
      },
    }),
    bindAbility({
      id: "dark-drain-aether",
      eventKind: StartsUsing,
      match: {abilityId: Many(["AC63", "AC65"]), source: eater},
      delayMs: Computed(drainDelay("AC63", 4000.0, _)),
      alert: authoredAlert("getDark", ~options=info),
    }),
    bindCombatant({
      id: "flameborn",
      eventKind: AddedCombatant,
      match: {npcNameId: One("14041")},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("baitFlameborn", ~options=info),
    }),
    onCast(
      "flameborn-self-destruct",
      {abilityId: One("AC8B"), source: "Flameborn"},
      callout("global.aoe"),
    ),
    bindEffectTargets({
      id: "borrowed-time",
      eventKind: GainsEffect,
      match: {effectId: One("11D1"), targets: Mechanics.bosses},
      postRun: ({event}: context<gain>) => {
        alerts: [
          authoredAlert("bossDead", ~options={...info, values: dict{"target": event.target}}),
        ],
      },
    }),
  ]),
})
