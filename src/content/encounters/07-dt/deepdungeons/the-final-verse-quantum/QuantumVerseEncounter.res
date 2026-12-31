open EncounterDefinition
module Mechanics = FinalVerseMechanics
module Positions = QuantumVersePositions

type cast = {abilityId: string, castTimeMs: float}
type targeted = {targetId: string, target: string}
type gain = {targetId: string, effectId: string, count: string, target: string}
type marker = {markerId: string, targetId: string}
type state = {
  offerings: dict<float>,
}
type player = {matches: string => bool, hasCapability: string => bool}
type world = {player: player}
type context<'event> = {event: 'event, state: state, world: world}

let grief = enemy(Mechanics.grief)
let eater = Mechanics.eater
let lashings = grief.casts([("AC7D", "left"), ("AC7E", "right")])
let castEater = castFrom(eater)
let bladeAndFollowup = Mechanics.comboTriggers({
  durationMs: 8000.0,
  triggerIds: {blade: "blade", followup: "ball-or-chains", move: "ball-move"},
  bladeFirst: {blade: {sides: "AC46", middle: "AC47"}, followup: {ball: "AC49", chains: "AC4B"}},
  followupFirst: {
    blade: {sides: "AC4C", middle: "AC4D"},
    followup: {ball: "AC41", chains: "AC44"},
  },
  bladeFinisher: "AC4E",
})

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
    eventId: Many([towerOpening, towerPrediction]),
    beforeMs: 16000.0,
    condition: towerBleed,
    alert: authoredAlert("towerLight", ~options=info),
  }),
  bindTimelineCue({
    id: "towers",
    eventId: towerEvents,
    beforeMs: 4000.0,
    condition: context => !towerBleed(context),
    alert: authoredAlert("towersThenAoe"),
  }),
  bindTimelineCue({
    id: "towers-bleed",
    eventId: towerEvents,
    beforeMs: 4000.0,
    condition: towerBleed,
    alert: authoredAlert("towersThenBleed"),
  }),
  bindEffectTargets({
    id: "offerings",
    eventKind: GainsEffect,
    match: {effectId: Many(["24A", "3FA", "11DA", "11DB", "11DC"]), targets: Mechanics.bosses},
    updateState: ({event, state}: context<gain>) => {
      let offerings = state.offerings->Dict.copy
      offerings->Dict.set(event.effectId, Float.parseInt(event.count, ~radix=16))
      {offerings: offerings}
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

type eruption = {hellishEarth: bool, eruptions: int}
type drain = {sinBearer: bool}
let personal = ({event, world}: Mechanic.context<_, gain>) =>
  world.player.matches(Some(event.targetId))
let drainDelay = (instantId, lead, event: cast) =>
  event.abilityId == instantId ? 0.0 : ReactionTiming.remaining(event.castTimeMs, lead)

let encounter = define({
  id: "dt-deep-dungeon-the-final-verse-quantum",
  zoneId: Zone("51F"),
  initialState: () => {offerings: Dict.make()},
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
    onHeadMarker(
      "stack-for-chains",
      One("0061"),
      callout("stackForChains", ~options=info),
      ~condition=isTarget,
    ),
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
      match: {id: One("0005"), source: grief.name},
      postRun: namedTarget("tetherSelf", "tetherOther", _),
    }),
    grief.cast("hellish-earth-draw-in", ["AC78"], callout("aoeDrawIn")),
    bindCombatant({
      id: "arcane-font",
      eventKind: AddedCombatant,
      match: {npcNameId: One("14042")},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("killTowers", ~options=info),
    }),
    Mechanic.make(
      ~id="hellish-earth",
      ~initial=() => {hellishEarth: false, eruptions: 0},
      [
        Mechanic.gain({
          id: "hellish-earth-gain",
          match: {effectId: One("11D6")},
          condition: personal,
          collect: ({localState}) => {...localState, hellishEarth: true},
        }),
        Mechanic.cast({
          id: "eruption",
          match: {abilityId: One("AC7C"), source: grief.name},
          suppressMs: 7000.0,
          postRun: ({localState}) => {
            localState: {...localState, eruptions: localState.eruptions + 1},
            alerts: localState.hellishEarth && localState.eruptions < 2
              ? []
              : [authoredAlert("baitThree", ~options=info)],
          },
        }),
      ],
    ),
    grief.cast("lashings-tankbuster", ["AC7F"], callout("tankbusterBleed")),
    Mechanic.onEach(
      "lashings-laser",
      grief.casts([("AC81", ())]),
      ~latest=lashings,
      ~access=Once,
      ((_, side)) =>
        Mechanic.show(
          "avoidLaser",
          ~options={...info, values: dict{"side": side->Option.getOr("unknown")}},
        ),
    ),
    castEater("unholy-darkness", Many(["AC84", "AC90"]), callout("bleedAoe")),
    castEater("crime-and-punishment", One("AC85"), callout("getDark", ~options=info)),
    bindAbility({
      id: "first-sin-bearer",
      eventKind: ActionEffect,
      match: {abilityId: One("AC86"), source: eater, targetIndex: 0},
      postRun: namedTarget("sinBearerSelf", "sinBearerOther", _),
    }),
    Mechanic.make(
      ~id="sin-bearer",
      ~initial=() => {sinBearer: false},
      [
        Mechanic.gain({
          id: "sin-bearer-gain",
          match: {effectId: One("11D7")},
          condition: personal,
          postRun: ({event}) => {
            localState: {sinBearer: true},
            alerts: Float.parseInt(event.count, ~radix=16) == 14.0
              ? [authoredAlert("passSinBearer")]
              : [],
          },
        }),
        Mechanic.loss({
          id: "sin-bearer-lose",
          match: {effectId: One("11D7")},
          condition: personal,
          collect: _ => {sinBearer: false},
        }),
        Mechanic.cast({
          id: "light-drain-aether",
          match: {abilityId: Many(["AC61", "AC62"]), source: grief.name},
          delayMs: Computed(({event}) => drainDelay("AC61", 5000.0, event)),
          postRun: ({localState}) => {
            let key = localState.sinBearer ? "stayDark" : "getLight"
            {alerts: [authoredAlert(key, ~options=info)]}
          },
        }),
      ],
    ),
    bindEffect({
      id: "doom",
      eventKind: GainsEffect,
      match: {effectId: One("11F2")},
      condition: ({world}: context<gain>) => world.player.hasCapability("cleanse"),
      postRun: ({event}: context<gain>) => {
        alerts: [authoredAlert("cleanseDoom", ~options={values: dict{"player": event.target}})],
      },
    }),
    onCast(
      "dark-drain-aether",
      {abilityId: Many(["AC63", "AC65"]), source: eater},
      callout("getDark", ~options=info),
      ~delayMs=Computed(({event}: context<cast>) => drainDelay("AC63", 4000.0, event)),
    ),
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
