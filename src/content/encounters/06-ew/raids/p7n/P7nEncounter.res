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
      eventId: One("fight/forbidden-fruit/burst"),
      beforeMs: 4000.0,
      alert: authoredAlert("getTowers"),
    }),
    cast("bough-out", One("77F9"), callout("global.getOut")),
    cast("bough-in", One("77FE"), callout("global.getIn")),
    cast("bough-left", One("77FC"), goLeft()),
    cast("bough-right", One("77FB"), goRight()),
    onHeadMarker("hemitheos-holy-spread", One("0137"), spread(), ~condition=isTarget),
    onCast(
      "hemitheos-glare",
      {abilityId: One("79FA"), source},
      callout("moveCenterWhenSafe", ~options={severity: Info}),
      ~suppressMs=5000.0,
    ),
    cast("immortals-obol", One("77F5"), callout("edgeInCircle")),
    ...TankCleaveMarkers.rules("aero", "016C"),
    cast("spark-of-life", One("780B"), callout("global.bleedAoe", ~options={severity: Info})),
    onCast(
      "static-moon",
      {abilityId: One("7802"), source: "Immature Io"},
      callout("avoidBehemoths"),
      ~suppressMs=5000.0,
    ),
    onCast(
      "stymphalian-strike",
      {abilityId: One("7803"), source: "Immature Stymphalide"},
      callout("avoidLineDashes", ~options={severity: Info}),
      ~suppressMs=5000.0,
    ),
    onCast(
      "blades-of-attis",
      {abilityId: One("7805"), source},
      callout("avoidExaflares", ~options={severity: Info}),
      ~suppressMs=5000.0,
    ),
    onCast(
      "hemitheos-aero-iv",
      {abilityId: One("7840"), source},
      knockback(~options={severity: Info}, ()),
      ~delayMs=beforeCastEnds(6000.0),
    ),
  ],
})
