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
    onCast("uppercut", {abilityId: One("98DC"), source: drowsie}, tankBuster({})),
    bindAbility({
      id: "wallop-small",
      eventKind: StartsUsing,
      match: {abilityId: One("8E7F"), source: ivy},
      alert: authoredAlert("avoidSmallIvy", ~options={severity: Info}),
      delayMs: Fixed(2000.0),
      suppressMs: Fixed(1000.0),
    }),
    bindAbility({
      id: "wallop-large",
      eventKind: StartsUsing,
      match: {abilityId: One("8E82"), source: ivy},
      alert: authoredAlert("avoidLargeIvy", ~options={severity: Info}),
      delayMs: Fixed(2000.0),
      suppressMs: Fixed(1000.0),
    }),
    onCast("sneeze", {abilityId: One("8E7B"), source: drowsie}, callout("avoidFront")),
    bindMarker({
      id: "flagrant-spread",
      eventKind: HeadMarker,
      match: {markerId: One("008B")},
      alert: authoredAlert("moveAway", ~options={severity: Info}),
      condition: isTarget,
    }),
    onCast("blade", {abilityId: Many(["8DFB", "8E04"]), source: apollyon}, tankBuster({})),
    onCast("high-wind", {abilityId: One("8DF5"), source: apollyon}, aoe()),
    onActionEffect(
      "swarming-locust-first",
      {abilityId: One("8DF7"), source: apollyon},
      callout("awayFromThirdJump"),
    ),
    bindAbility({
      id: "swarming-locust-second",
      eventKind: ActionEffect,
      match: {abilityId: One("8DF7"), source: apollyon},
      alert: authoredAlert("awayFromThirdJump"),
      delayMs: Fixed(7500.0),
    }),
    bindMarker({
      id: "thunder-iii",
      eventKind: HeadMarker,
      match: {markerId: One("006C")},
      response: spread(),
      condition: isTarget,
    }),
    onActionEffect(
      "wind-sickle",
      {abilityId: One("8E05"), source: apollyon},
      callout("inThenFollowJump", ~options={severity: Info, durationMs: 8000.0}),
    ),
    bindAbility({
      id: "windwhistle-first",
      eventKind: ActionEffect,
      match: {abilityId: One("8E07"), source: apollyon},
      alert: authoredAlert("avoidWhirlwindLines", ~options={severity: Info}),
      delayMs: Fixed(7000.0),
    }),
    bindAbility({
      id: "windwhistle-second",
      eventKind: ActionEffect,
      match: {abilityId: One("8E07"), source: apollyon},
      alert: authoredAlert("avoidWhirlwindLines", ~options={severity: Info}),
      delayMs: Fixed(15000.0),
    }),
    bindAbility({
      id: "windwhistle-third",
      eventKind: ActionEffect,
      match: {abilityId: One("8E07"), source: apollyon},
      alert: authoredAlert("avoidWhirlwindLines", ~options={severity: Info}),
      delayMs: Fixed(23000.0),
    }),
  ],
})
