open EncounterDefinition

let source = "Agdistis"
let cast = castFrom(source)

let encounter = define({
  id: "ew-raid-p7n",
  zoneId: Zone("43D"),
  initialState: TankCleaveMarkers.initialState,
  triggers: [
    bindTimelineCue({
      id: "burst-towers",
      on: {kind: TimelineCue, eventId: One("fight/forbidden-fruit/burst"), beforeMs: 4000.0},
      alert: authoredAlert("getTowers"),
    }),
    cast("bough-out", One("77F9"), callout("global.getOut")),
    cast("bough-in", One("77FE"), callout("global.getIn")),
    cast("bough-left", One("77FC"), goLeft()),
    cast("bough-right", One("77FB"), goRight()),
    bindMarker({
      id: "hemitheos-holy-spread",
      eventKind: HeadMarker,
      match: {markerId: One("0137")},
      condition: isTarget,
      response: spread(),
    }),
    bindAbility({
      id: "hemitheos-glare",
      eventKind: StartsUsing,
      match: {abilityId: One("79FA"), source},
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("moveCenterWhenSafe", ~options={severity: Info}),
    }),
    cast("immortals-obol", One("77F5"), callout("edgeInCircle")),
    ...TankCleaveMarkers.rules("aero", "016C"),
    cast("spark-of-life", One("780B"), callout("global.bleedAoe", ~options={severity: Info})),
    bindAbility({
      id: "static-moon",
      eventKind: StartsUsing,
      match: {abilityId: One("7802"), source: "Immature Io"},
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("avoidBehemoths"),
    }),
    bindAbility({
      id: "stymphalian-strike",
      eventKind: StartsUsing,
      match: {abilityId: One("7803"), source: "Immature Stymphalide"},
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("avoidLineDashes", ~options={severity: Info}),
    }),
    bindAbility({
      id: "blades-of-attis",
      eventKind: StartsUsing,
      match: {abilityId: One("7805"), source},
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("avoidExaflares", ~options={severity: Info}),
    }),
    bindAbility({
      id: "hemitheos-aero-iv",
      eventKind: StartsUsing,
      match: {abilityId: One("7840"), source},
      delayMs: Computed(ReactionTiming.beforeCastEnds(6000.0)),
      response: knockback(~options={severity: Info}, ()),
    }),
  ],
})
