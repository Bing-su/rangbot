open EncounterDefinition

let silkie = "Silkie"
let silkieCast = castFrom(silkie)
let gladiator = "Gladiator of Sil'dih"
let gladiatorCast = castFrom(gladiator)
let shadowcaster = "Shadowcaster Zeless Gah"
let shadowCast = castFrom(shadowcaster)
let thorne = "Thorne Knight"
let thorneCast = castFrom(thorne)
let info = {severity: Info}

let encounter = define({
  id: "ew-dungeon-the-sildihn-subterrane",
  zoneId: Zone("42D"),
  initialState: SildihnGeryon.initialState,
  triggers: [
    bindTimelineCue({
      id: "geryon-intake-cue",
      on: {
        kind: TimelineCue,
        beforeMs: 5000.0,
        eventId: Many([
          "geryon-middle/opening/route/intake/intake-32762",
          "geryon-middle/opening/route/intake/intake-33906",
          "geryon-middle/opening/route/intake/intake-35263",
          "geryon-middle/fallback-intake/intake-33906",
          "geryon-middle/fallback-intake/intake-35263",
          "geryon-middle/repeat-intake/intake-33906",
        ]),
      },
      alert: authoredAlert("knockbackOntoBlue"),
    }),
  ]
  ->Array.concat(SildihnGeryon.triggers)
  ->Array.concat([
    silkieCast("total-wash", One("772C"), aoe()),
    silkieCast("squeaky-right", One("772D"), callout("backLeft")),
    silkieCast("squeaky-left", One("772E"), callout("backRight")),
    silkieCast("carpet-buster", One("772B"), tankBuster({})),
    silkieCast("dust-bluster", One("7744"), knockback()),
    bindAbility({
      id: "wash-out",
      eventKind: StartsUsing,
      match: {abilityId: One("7745"), source: silkie},
      delayMs: Fixed(3000.0),
      response: knockback(),
    }),
    silkieCast("chilling-duster", One("7738"), callout("dusterIntercards")),
    silkieCast("chilling-duster-slippery", One("773B"), callout("followIntercards")),
    silkieCast("chilling-duster-puffs", One("773F"), callout("avoidSilkieCrosses")),
    silkieCast("bracing-duster", One("7739"), callout("global.getUnder")),
    // The game may still report the preceding actor's name during this cast.
    onCast("bracing-duster-slippery", {abilityId: One("773C")}, callout("followUnder")),
    gladiatorCast("flash-of-steel", One("7656"), aoe()),
    gladiatorCast("sculptors-passion", One("764A"), getBehind()),
    gladiatorCast("mighty-smite", One("7657"), tankBuster({})),
    bindAbility({
      id: "shattering-steel",
      eventKind: StartsUsing,
      match: {abilityId: One("764B"), source: gladiator},
      delayMs: Fixed(7000.0),
      alert: authoredAlert("bigWindCircle"),
    }),
    gladiatorCast("ring-of-might-inner", One("763F"), callout("outsideInner")),
    gladiatorCast("ring-of-might-middle", One("7640"), callout("outsideMiddle")),
    gladiatorCast("ring-of-might-outer", One("7641"), callout("outsideOuter")),
    onActionEffect(
      "ring-of-might-followup",
      {abilityId: Many(["763F", "7640", "7641"]), source: gladiator},
      callout("global.getIn", ~options=info),
      ~suppressMs=1000.0,
    ),
    gladiatorCast("rush-of-might-close", One("763A"), callout("behindClose")),
    gladiatorCast("rush-of-might-middle", One("763B"), callout("behindMiddle")),
    gladiatorCast("rush-of-might-far", One("763C"), callout("behindFar")),
    onActionEffect(
      "rush-of-might-followup",
      {abilityId: One("763D"), source: gladiator},
      callout("moveThrough", ~options=info),
      ~suppressMs=1000.0,
    ),
    shadowCast("show-of-strength", One("74AE"), aoe()),
    shadowCast("firesteel-fracture", One("74AC"), tankBuster({})),
    onActionEffect(
      "infern-gale",
      {abilityId: One("74A2"), source: shadowcaster},
      knockback(),
      ~delayMs=1400.0,
      ~suppressMs=1000.0,
    ),
    onActionEffect(
      "infern-well",
      {abilityId: One("74A7"), source: shadowcaster},
      callout("drawIn"),
      ~delayMs=5000.0,
      ~suppressMs=1000.0,
    ),
    thorneCast("cogwheel", One("70EB"), aoe()),
    thorneCast("blistering-blow", One("70EA"), tankBuster({})),
    thorneCast("fore-honor", One("70EC"), getBehind()),
    bindMarker({
      id: "reversed-slashburn",
      eventKind: HeadMarker,
      match: {markerId: One("016B"), target: thorne},
      alert: authoredAlert("reversedSlashburn"),
    }),
  ]),
})
