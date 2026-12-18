open EncounterDefinition

let zaghnal = "Lindblum Zaghnal"
let kanilokka = "Overseer Kanilokka"
let lunipyati = "Lunipyati"
let zaghnalCast = castFrom(zaghnal)
let kanilokkaCast = castFrom(kanilokka)
let lunipyatiCast = castFrom(lunipyati)

let personalSpread = (id, abilityId, source) =>
  onCast(id, {abilityId: One(abilityId), source}, spread(), ~condition=isTarget)

let encounter = casts(
  ~id="dt-dungeon-yuweyawata",
  ~zoneId="4DA",
  [
    DungeonArena.boundary(Many(["1408", "1409", "140A"])),
    zaghnalCast("zaghnal-raidwide", Many(["9EBB", "9EB7", "A133"]), aoe()),
    onCast(
      "caber-toss",
      {abilityId: One("9EB0"), source: zaghnal},
      callout("awayFromPillar", ~options={severity: Info, durationMs: 5000.0}),
      ~task={cancelOn: DungeonArena.cancelOnOpening},
      ~delayMs=beforeCastEnds(5000.0),
    ),
    personalSpread("lightning-storm", "9EBD", zaghnal),
    bindCombatant({
      id: "raw-electrope",
      eventKind: AddedCombatant,
      match: {npcNameId: One("13622")},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("killAdds", ~options=info),
    }),
    onCast(
      "sparking-fissure-big",
      {abilityId: One("A12A"), source: zaghnal},
      bigAoe(~options={severity: Alert, durationMs: 5000.0}, ()),
      ~task={cancelOn: DungeonArena.cancelOnOpening},
      ~delayMs=beforeCastEnds(5000.0),
    ),
    kanilokkaCast("dark-souls", One("9ED2"), tankBuster()),
    kanilokkaCast("kanilokka-raidwide", Many(["9EC0", "9EC7"]), aoe()),
    kanilokkaCast("phantom-flood", One("9EC4"), callout("global.getIn")),
    personalSpread("telltale-tears", "9EC9", kanilokka),
    onActionExecution(
      "lost-hope",
      {abilityId: One("9EC5"), source: kanilokka},
      callout("global.getOut", ~options={durationMs: 17000.0}),
      ~suppressMs=1000.0,
    ),
    onCast(
      "necrohazard",
      {abilityId: One("9EC6"), source: kanilokka},
      bigAoe(),
      ~task={cancelOn: DungeonArena.cancelOnOpening},
      ~delayMs=beforeCastEnds(4000.0),
    ),
    kanilokkaCast("soul-douse", One("9ECB"), stack()),
    lunipyatiCast("raging-claw", One("9EA4"), getBehind()),
    lunipyatiCast("lunipyati-raidwide", Many(["9E9B", "9EAA"]), aoe()),
    personalSpread("jagged-edge", "9EA7", lunipyati),
    onCast(
      "crater-carve",
      {abilityId: One("9E9D"), source: lunipyati},
      callout("global.getOut"),
      ~task={cancelOn: DungeonArena.cancelOnOpening},
      ~delayMs=beforeCastEnds(4000.0),
    ),
    lunipyatiCast("beastly-roar", One("9EA2"), callout("awayFromBoss")),
    lunipyatiCast("turali-stone-iv", One("9EA8"), stack()),
    lunipyatiCast("slabber", One("9EAB"), tankBuster()),
  ],
)
