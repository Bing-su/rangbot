open EncounterDefinition

let punutiy = "Prime Punutiy"
let punutiyCast = castFrom(punutiy)
let drowsie = "Drowsie"
let ivy = "Ihuykatumu Ivy"
let apollyon = "Apollyon"

let encounter = define({
  id: "dt-dungeon-ihuykatumu",
  zoneId: Zone("48F"),
  triggers: [
    DungeonArena.boundary(Many(["132A", "132B", "132C"])),
    punutiyCast("punutiy-press", One("8E8C"), aoe()),
    onCast(
      "decay",
      {abilityId: One("8E99"), source: "Ihuykatumu Flytrap"},
      callout("underFlytrap"),
    ),
    punutiyCast("inhale", One("8E8E"), callout("avoidInhale", ~options={durationMs: 10000.0})),
    punutiyCast(
      "shore-shaker",
      One("8EA2"),
      callout("outThenIn", ~options={severity: Info, durationMs: 6000.0}),
    ),
    onCast("uppercut", {abilityId: One("98DC"), source: drowsie}, tankBuster()),
    onCast(
      "wallop-small",
      {abilityId: One("8E7F"), source: ivy},
      callout("avoidSmallIvy", ~options=info),
      ~task={cancelOn: DungeonArena.cancelOnOpening},
      ~delayMs=Fixed(2000.0),
      ~suppressMs=1000.0,
    ),
    onCast(
      "wallop-large",
      {abilityId: One("8E82"), source: ivy},
      callout("avoidLargeIvy", ~options=info),
      ~task={cancelOn: DungeonArena.cancelOnOpening},
      ~delayMs=Fixed(2000.0),
      ~suppressMs=1000.0,
    ),
    onCast("sneeze", {abilityId: One("8E7B"), source: drowsie}, callout("avoidFront")),
    onHeadMarker(
      "flagrant-spread",
      One("008B"),
      callout("moveAway", ~options=info),
      ~condition=isTarget,
    ),
    onCast("blade", {abilityId: Many(["8DFB", "8E04"]), source: apollyon}, tankBuster()),
    onCast("high-wind", {abilityId: One("8DF5"), source: apollyon}, aoe()),
    onActionExecution(
      "swarming-locust-first",
      {abilityId: One("8DF7"), source: apollyon},
      callout("awayFromThirdJump"),
    ),
    onActionExecution(
      "swarming-locust-second",
      {abilityId: One("8DF7"), source: apollyon},
      callout("awayFromThirdJump"),
      ~task={cancelOn: DungeonArena.cancelOnOpening},
      ~delayMs=7500.0,
    ),
    onHeadMarker("thunder-iii", One("006C"), spread(), ~condition=isTarget),
    onActionExecution(
      "wind-sickle",
      {abilityId: One("8E05"), source: apollyon},
      callout("inThenFollowJump", ~options={severity: Info, durationMs: 8000.0}),
    ),
    onActionExecution(
      "windwhistle-first",
      {abilityId: One("8E07"), source: apollyon},
      callout("avoidWhirlwindLines", ~options=info),
      ~task={cancelOn: DungeonArena.cancelOnOpening},
      ~delayMs=7000.0,
    ),
    onActionExecution(
      "windwhistle-second",
      {abilityId: One("8E07"), source: apollyon},
      callout("avoidWhirlwindLines", ~options=info),
      ~task={cancelOn: DungeonArena.cancelOnOpening},
      ~delayMs=15000.0,
    ),
    onActionExecution(
      "windwhistle-third",
      {abilityId: One("8E07"), source: apollyon},
      callout("avoidWhirlwindLines", ~options=info),
      ~task={cancelOn: DungeonArena.cancelOnOpening},
      ~delayMs=23000.0,
    ),
  ],
})
