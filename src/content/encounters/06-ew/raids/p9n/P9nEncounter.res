open EncounterDefinition

type player = {matches: string => bool, isRole: string => bool, isJob: string => bool}
type world = {player: player}
type recipient = {target: string, targetId: string}
type rampageContext = {event: recipient, world: world}

let source = "Kokytos"
let cast = castFrom(source)

let announceRampage = ({event, world: {player}}: rampageContext): decision<'state> => {
  if player.matches(event.targetId) {
    {alerts: [authoredAlert("stretchTether")]}
  } else if player.isRole("healer") || player.isJob("BLU") {
    {
      alerts: [
        authoredAlert("tankbusterOnPlayer", ~options={values: dict{"player": event.target}}),
      ],
    }
  } else {
    {}
  }
}

let encounter = casts(
  ~id="ew-raid-p9n",
  ~zoneId="47B",
  [
    cast("gluttonys-augur", One("8116"), aoe()),
    cast("global-spell", One("8141"), callout("global.bleedAoe", ~options={severity: Info})),
    cast("ascendant-fist", One("8131"), tankBuster({})),
    bindMarker({
      id: "pulverizing-pounce",
      eventKind: HeadMarker,
      match: {markerId: One("00A1")},
      response: stack(),
    }),
    bindMarker({
      id: "fire-spread",
      eventKind: HeadMarker,
      match: {markerId: One("01C5")},
      condition: isTarget,
      response: spread(),
    }),
    onCast(
      "charybdis",
      {abilityId: One("8133"), source},
      callout("dropPuddlesOutside", ~options={severity: Info}),
      ~options={condition: isTarget},
    ),
    cast("knockback", Many(["8128", "8138"]), knockback()),
    cast("archaic-demolish", One("812F"), callout("global.healerGroups")),
    cast("behindAndOut", One("8147"), callout("global.getBehindAndOut")),
    cast("behindAndUnder", One("8148"), callout("behindAndUnder")),
    cast("frontAndUnder", One("814A"), callout("frontAndUnder")),
    cast("frontAndOut", One("8149"), callout("frontAndOut")),
    cast("ecliptic-meteor", One("813B"), callout("hideBehindMeteor", ~options={severity: Info})),
    onCast("comet-burst", {abilityId: One("8136"), source: "Comet"}, moveAway()),
    bindMarker({
      id: "gluttonous-rampage",
      eventKind: HeadMarker,
      match: {markerId: One("013A")},
      postRun: announceRampage,
    }),
  ],
)
