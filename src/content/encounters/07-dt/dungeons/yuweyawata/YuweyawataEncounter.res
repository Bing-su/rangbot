open EncounterDefinition

let zaghnal = "Lindblum Zaghnal"
let kanilokka = "Overseer Kanilokka"
let lunipyati = "Lunipyati"
let zaghnalCast = castFrom(zaghnal)
let kanilokkaCast = castFrom(kanilokka)
let lunipyatiCast = castFrom(lunipyati)

let personalSpread = (id, abilityId, source) =>
  onCast(id, {abilityId: One(abilityId), source}, spread(), ~options={condition: isTarget})

let encounter = casts(
  ~id="dt-dungeon-yuweyawata",
  ~zoneId="4DA",
  [
    zaghnalCast("zaghnal-raidwide", Many(["9EBB", "9EB7", "A133"]), aoe()),
    bindAbility({
      id: "caber-toss",
      eventKind: StartsUsing,
      match: {abilityId: One("9EB0"), source: zaghnal},
      delayMs: Computed(ReactionTiming.beforeCastEnds(5000.0)),
      alert: authoredAlert("awayFromPillar", ~options={severity: Info, durationMs: 5000.0}),
    }),
    personalSpread("lightning-storm", "9EBD", zaghnal),
    bindCombatant({
      id: "raw-electrope",
      eventKind: AddedCombatant,
      match: {npcNameId: One("13622")},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("killAdds", ~options={severity: Info}),
    }),
    bindAbility({
      id: "sparking-fissure-big",
      eventKind: StartsUsing,
      match: {abilityId: One("A12A"), source: zaghnal},
      delayMs: Computed(ReactionTiming.beforeCastEnds(5000.0)),
      response: bigAoe(~options={severity: Alert, durationMs: 5000.0}, ()),
    }),
    kanilokkaCast("dark-souls", One("9ED2"), tankBuster({})),
    kanilokkaCast("kanilokka-raidwide", Many(["9EC0", "9EC7"]), aoe()),
    kanilokkaCast("phantom-flood", One("9EC4"), callout("global.getIn")),
    personalSpread("telltale-tears", "9EC9", kanilokka),
    onActionEffect(
      "lost-hope",
      {abilityId: One("9EC5"), source: kanilokka},
      callout("global.getOut", ~options={durationMs: 17000.0}),
      ~suppressMs=1000.0,
    ),
    bindAbility({
      id: "necrohazard",
      eventKind: StartsUsing,
      match: {abilityId: One("9EC6"), source: kanilokka},
      delayMs: Computed(ReactionTiming.beforeCastEnds(4000.0)),
      response: bigAoe(),
    }),
    kanilokkaCast("soul-douse", One("9ECB"), stack()),
    lunipyatiCast("raging-claw", One("9EA4"), getBehind()),
    lunipyatiCast("lunipyati-raidwide", Many(["9E9B", "9EAA"]), aoe()),
    personalSpread("jagged-edge", "9EA7", lunipyati),
    bindAbility({
      id: "crater-carve",
      eventKind: StartsUsing,
      match: {abilityId: One("9E9D"), source: lunipyati},
      delayMs: Computed(ReactionTiming.beforeCastEnds(4000.0)),
      alert: authoredAlert("global.getOut"),
    }),
    lunipyatiCast("beastly-roar", One("9EA2"), callout("awayFromBoss")),
    lunipyatiCast("turali-stone-iv", One("9EA8"), stack()),
    lunipyatiCast("slabber", One("9EAB"), tankBuster({})),
  ],
)
