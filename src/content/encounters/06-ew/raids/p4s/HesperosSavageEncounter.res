open EncounterDefinition
module Data = HesperosSavageState

let initialState = Data.initialState
let kickRows = ["fight/acts/kothornos-kick-1-11633", "fight/acts/kothornos-kick-2-11735"]
let kickCues = Many(kickRows)
let unknownJump = ({state}: timelineContext<Data.state>) =>
  state->Option.mapOr(false, state => state.jumpSide == Null.null)

let knownJumps =
  kickRows
  ->Array.mapWithIndex((eventId, index) =>
    [Data.E, Data.W]->Array.map(side => {
      let dir = index == 0 ? side == Data.E ? Data.W : Data.E : side
      bindTimelineCue({
        id: "kothornos-" ++ Int.toString(index) ++ "-" ++ Data.jumpKey(side),
        on: {kind: TimelineCue, beforeMs: 5300.0, eventId: One(eventId)},
        condition: ({state}: timelineContext<Data.state>) =>
          state->Option.mapOr(false, state => state.jumpSide == Null.make(side)),
        alert: authoredAlert("baitJump" ++ Data.jumpKey(dir), ~options=Data.info),
      })
    })
  )
  ->Array.flatMap(cues => cues)

let rules =
  HesperosSavagePinax.rules
  ->Array.concat(HesperosSavageActs.rules)
  ->Array.concat([
    bindTimelineCue({
      id: "dark-design",
      on: {kind: TimelineCue, beforeMs: 5000.0, eventId: One("fight/acts/dark-design-11137")},
      alert: authoredAlert("darkDesign", ~options={severity: Info}),
    }),
    bindTimelineCue({
      id: "kothornos-quake",
      on: {
        kind: TimelineCue,
        beforeMs: 5000.0,
        eventId: Many(["fight/acts/kothornos-quake-1-11674", "fight/acts/kothornos-quake-2-11775"]),
      },
      alert: authoredAlert("baitQuake", ~options={severity: Info}),
    }),
    bindTimelineCue({
      id: "hemitheos-water",
      on: {
        kind: TimelineCue,
        beforeMs: 5000.0,
        eventId: One("fight/acts/hemitheos-s-water-iv-11702"),
      },
      alert: authoredAlert("middleKnockback"),
    }),
    bindTimelineCue({
      id: "unknown-kothornos",
      on: {
        kind: TimelineCue,
        beforeMs: 5300.0,
        eventId: Many(["fight/acts/kothornos-kick-1-11633", "fight/acts/kothornos-kick-2-11735"]),
      },
      condition: unknownJump,
      alert: authoredAlert("baitJump", ~options={severity: Info}),
    }),
  ])
  ->Array.concat(knownJumps)

let encounter = define({
  id: "ew-raid-p4s",
  zoneId: Zone("3F1"),
  initialState,
  triggers: rules,
})
