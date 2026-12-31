open EncounterDefinition
module Window = PersonalTargetWindow
module Cues = UltimaCueEvents

type state = {boomCasts: int}
type player = {matches: string => bool, isRole: string => bool}
type world = {player: player}
type playerContext = {world: world}
type stateContext = {state: state}

let boss = "The Ultima Weapon"
let homingAetheroplasm: castMatch = {abilityId: One("6F07")}
let aethericBoom: castMatch = {abilityId: One("6EF6"), source: boss}
let boomOrbDirections = ["boomCardinals", "boomNorthSouthFirst", "boomIntercardinals"]

let cue = (id, events, beforeMs, alert) =>
  bindTimelineCue({id, eventId: Many(events), beforeMs, alert})

let encounter = define({
  id: "ew-trial-ultima-un",
  zoneId: Zone("40B"),
  initialState: () => {boomCasts: 0},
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
    // Several unnamed actors can mark targets in one batch.
    Window.observe(
      "homing-aetheroplasm",
      Hits(homingAetheroplasm),
      ~collectMs=500.0,
      ~suppressMs=5000.0,
      (onSelf, event, world) => {
        let relation = Responses.targetRelation(world, event.targetId)
        let message = if onSelf || relation == Self {
          "homingOnYou"
        } else if relation == Other {
          "avoidHomingAetheroplasm"
        } else {
          "checkHomingTarget"
        }
        [authoredAlert(message, ~options=info)]
      },
    ),
    bindAbility({
      id: "aetheric-boom-orbs",
      eventKind: StartsUsing,
      match: aethericBoom,
      postRun: ({state}: stateContext) =>
        // Only cast receipts count. The hit rows reuse the same ability ID.
        switch boomOrbDirections->Array.get(state.boomCasts) {
        | None => {}
        | Some(direction) => {
            state: {boomCasts: state.boomCasts + 1},
            alerts: [authoredAlert(direction, ~options=alarm)],
          }
        },
    }),
    onCast("aetheric-boom-knockback", aethericBoom, knockback()),
  ],
})
