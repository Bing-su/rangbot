open EncounterDefinition
module Window = PersonalTargetWindow
module Cues = UltimaCueEvents

type state = {homing: Null.t<Window.window>, boomCasts: int}
type player = {matches: string => bool, isRole: string => bool}
type world = {player: player}
type playerContext = {world: world}
type collectContext = {event: targetEvent, state: state, world: world, nowMs: float}
type homingContext = {event: targetEvent, state: state, world: targetWorld}
type stateContext = {state: state}

let boss = "The Ultima Weapon"
let homingTiming: Window.timing = {collectMs: 500.0, suppressMs: 5000.0}
let homingAetheroplasm: castMatch = {abilityId: One("6F07")}
let aethericBoom: castMatch = {abilityId: One("6EF6"), source: boss}
let boomOrbDirections = ["boomCardinals", "boomNorthSouthFirst", "boomIntercardinals"]
let info = {severity: Info}

let cue = (id, events, beforeMs, alert) =>
  bindTimelineCue({id, on: {kind: TimelineCue, eventId: Many(events), beforeMs}, alert})

let encounter = define({
  id: "ew-trial-ultima-un",
  zoneId: Zone("40B"),
  initialState: () => {homing: Null.null, boomCasts: 0},
  triggers: [
    cue("homing-lasers", Cues.homingLaserEvents, 4000.0, authoredAlert("homingLasers")),
    cue("diffractive-laser", Cues.diffractiveLaserEvents, 4000.0, tankCleaveCue()),
    cue(
      "vulcan-burst",
      Cues.vulcanBurstEvents,
      5000.0,
      authoredAlert("meleeKnockback", ~options=info),
    ),
    onCast("tank-purge", {abilityId: One("6EF9"), source: boss}, bigAoe()),
    bindCountedEffect({
      id: "viscous-aetheroplasm",
      eventKind: GainsEffect,
      match: {effectId: One("171"), count: One("04")},
      condition: ({world}: playerContext) => world.player.isRole("tank"),
      alert: authoredAlert("global.tankSwap"),
    }),
    bindAbility({
      id: "homing-aetheroplasm-targets",
      eventKind: ActionEffect,
      match: homingAetheroplasm,
      updateState: ({event, state, world, nowMs}: collectContext) => {
        // The same mechanic can mark targets through multiple unnamed actors.
        let homing =
          Window.collect(
            state.homing,
            nowMs,
            world.player.matches(event.targetId),
            homingTiming,
          )->Null.make
        homing === state.homing ? state : {...state, homing}
      },
    }),
    bindAbility({
      id: "homing-aetheroplasm",
      eventKind: ActionEffect,
      match: homingAetheroplasm,
      delayMs: Fixed(homingTiming.collectMs),
      suppressMs: Fixed(homingTiming.suppressMs),
      postRun: ({event, state, world}: homingContext) => {
        let relation = classifyTarget({event, world}).relation
        let onSelf = state.homing->Null.mapOr(false, homing => homing.onSelf)
        let message = if onSelf || relation == Self {
          "homingOnYou"
        } else if relation == Other {
          "avoidHomingAetheroplasm"
        } else {
          "checkHomingTarget"
        }
        {alerts: [authoredAlert(message, ~options=info)]}
      },
    }),
    bindAbility({
      id: "aetheric-boom-orbs",
      eventKind: StartsUsing,
      match: aethericBoom,
      postRun: ({state}: stateContext) =>
        // Only cast receipts count. The hit rows reuse the same ability ID.
        switch boomOrbDirections->Array.get(state.boomCasts) {
        | None => {}
        | Some(direction) => {
            state: {...state, boomCasts: state.boomCasts + 1},
            alerts: [authoredAlert(direction, ~options={severity: Alarm})],
          }
        },
    }),
    onCast("aetheric-boom-knockback", aethericBoom, knockback()),
  ],
})
