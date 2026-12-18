open EncounterDefinition
open! MadState

let kefka = "Kefka"
let image = "Graven Image"
let chaos = "Chaos"
let exdeath = "Exdeath"
let neoExdeath = "Neo Exdeath"
let inP1 = ({state}: context) => state.phase == P1
let phaseThree = (state: state) => state.phase == P3
let inP3 = ({state}: context) => phaseThree(state)
let inP4 = ({state}: context) => state.phase == P4
type enemy = Chaos | Neo
type tell = {enemy: enemy, real: bool}
let crossTell = rawCount =>
  switch Float.parseInt(rawCount, ~radix=16) {
  | 1119.0 => Some({enemy: Chaos, real: false})
  | 1120.0 => Some({enemy: Chaos, real: true})
  | 1121.0 => Some({enemy: Neo, real: false})
  | 1122.0 => Some({enemy: Neo, real: true})
  | _ => None
  }
let phases = matchAbility([
  ("C24C", P2),
  ("BABC", P2),
  ("BABE", P2),
  ("BAD2", P2),
  ("BAD3", P2),
  ("BADC", P2),
  ("BADD", P2),
  ("C3F7", P3),
  ("BAE2", P3),
  ("BAF2", P3),
  ("BB12", P3),
  ("BB13", P3),
  ("BB00", P3),
  ("BAE5", P3),
  ("BAFB", P3),
  ("BAFC", P3),
  ("BD66", P3),
  ("BB11", P3),
  ("C2DC", P4),
  ("BB14", P4),
  ("BAA4", P4),
  ("BAA5", P4),
  ("C5DE", P4),
  ("C392", P4),
  ("C393", P4),
  ("C3A1", P4),
  ("C3A2", P4),
  ("BB40", P5),
])
let directorPhase = data0 =>
  switch data0 {
  | "05" | "0D" | "06" | "0E" => Some(P2)
  | "14" => Some(P3)
  | "2E" => Some(P4)
  | "22" => Some(P5)
  | _ => None
  }
let order = phase =>
  switch phase {
  | P1 => 0
  | P2 => 1
  | P3 => 2
  | P4 => 3
  | P5 => 4
  }
let advances = (current, next) => next->Option.mapOr(false, next => order(next) > order(current))
let advanceTo = phase => ({state}: context) => {...state, phase, magic: initialMagic()}
let viaAbility = (id, eventKind) =>
  bindAbilitySources({
    id,
    eventKind,
    match: {
      sources: Many([kefka, chaos, exdeath, "Black Hole", neoExdeath]),
      abilityId: Many(phases.keys),
    },
    condition: ({state, event}: context) => advances(state.phase, phases.get(event.abilityId)),
    updateState: ({state, event}: context) => {
      ...state,
      phase: phases.get(event.abilityId)->Option.getOr(state.phase),
      magic: initialMagic(),
    },
  })
let kefkaPhaseBlaster_condition = ({state}: context) => advances(state.phase, Some(P3))
let kefkaPhaseCrossTell_condition = ({state, event}: context) =>
  advances(state.phase, Some(P4)) && crossTell(event.count)->Option.isSome
let kefkaPhaseFinalMiddle_condition = ({state}: context) => advances(state.phase, Some(P5))
let kefkaPhaseFinalMiddleFromEvidence_condition = ({state, nowMs} as context: context) =>
  // A mechanic can recover when the timeline missed the phase-four anchor.
  inP4(context) &&
  (state.grandCross.mana.started ||
  state.grandCross.openedAtMs
  ->Null.toOption
  ->Option.mapOr(false, start => nowMs -. start >= 25300.0))
let kefkaPhaseDirector_condition = ({state, event}: context) =>
  advances(state.phase, directorPhase(event.data0))
let kefkaPhaseDirector_updateState = ({state, event}: context) => {
  ...state,
  phase: directorPhase(event.data0)->Option.getOr(state.phase),
  magic: initialMagic(),
}
let endKefkaPhase = {
  triggerId: Many([
    "kefka-phase-cast",
    "kefka-phase-hit",
    "kefka-phase-blaster",
    "kefka-phase-cross-tell",
    "kefka-phase-final-middle",
    "kefka-phase-final-middle-from-evidence",
    "kefka-phase-director",
  ]),
}

let rules = [
  viaAbility("kefka-phase-cast", StartsUsing),
  viaAbility("kefka-phase-hit", ActionEffect),
  bindCastExtra({
    id: "kefka-phase-blaster",
    eventKind: AbilityExtra,
    match: {id: One("BAE3")},
    condition: kefkaPhaseBlaster_condition,
    updateState: advanceTo(P3),
  }),
  bindEffect({
    id: "kefka-phase-cross-tell",
    eventKind: GainsEffect,
    match: {effectId: One("808")},
    condition: kefkaPhaseCrossTell_condition,
    updateState: advanceTo(P4),
  }),
  bindAbility({
    id: "kefka-phase-final-middle",
    eventKind: ActionEffect,
    match: {source: kefka, abilityId: One("C3FD"), phase: "p5/fight"},
    condition: kefkaPhaseFinalMiddle_condition,
    updateState: advanceTo(P5),
  }),
  bindAbility({
    id: "kefka-phase-final-middle-from-evidence",
    eventKind: ActionEffect,
    match: {source: kefka, abilityId: One("C3FD")},
    condition: kefkaPhaseFinalMiddleFromEvidence_condition,
    updateState: advanceTo(P5),
  }),
  bindActorControl({
    id: "kefka-phase-director",
    eventKind: ActorControl,
    match: {command: One("80000027"), data0: Many(["05", "06", "0D", "0E", "14", "2E", "22"])},
    condition: kefkaPhaseDirector_condition,
    updateState: kefkaPhaseDirector_updateState,
  }),
]
