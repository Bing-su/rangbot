open EncounterDefinition

type spawnEvent = {name: string}
type spawnContext = {event: spawnEvent}
type player = {matches: string => bool}
type world = {player: player}
type aimedContext = {event: targetEvent, world: world}

let bullCast = castFrom("Bull Apollyon")
let molter = "Golden Molter"
let molterCast = castFrom(molter)
let info = {severity: Info}

let fortuneSpawn = (id, npcNameId) =>
  bindCombatant({
    id,
    eventKind: AddedCombatant,
    scope: Territory,
    match: {npcNameId: One(npcNameId)},
    suppressMs: Fixed(1000.0),
    postRun: ({event}: spawnContext) => {
      alerts: [authoredAlert("fortuneSpawn", ~options={...info, values: dict{"name": event.name}})],
    },
  })

let encounter = casts(
  ~id="dt-map-cenote-ja-ja-gural",
  ~zoneId="4B9",
  [
    fortuneSpawn("alpaca-of-fortune", "13240"),
    fortuneSpawn("uolon-of-fortune", "13241"),
    bindCombatant({
      id: "tuligora-troupes",
      eventKind: AddedCombatant,
      scope: Territory,
      match: {npcNameId: Many(["13242", "13243", "13244", "13245", "13246"])},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("troupesSpawn", ~options=info),
    }),
    bullCast("pyreburst", One("9576"), aoe()),
    bullCast("blade", One("9575"), tankBuster({})),
    molterCast("golden-gall", One("957B"), getBehind()),
    onCast(
      "blinding-light",
      {abilityId: One("96B4"), source: molter},
      spread(),
      ~options={
        condition: ({event, world}: aimedContext) => world.player.matches(event.targetId),
      },
    ),
    molterCast("lightburst", One("9583"), aoe()),
    molterCast("lap", One("9582"), tankBuster({})),
  ],
)
