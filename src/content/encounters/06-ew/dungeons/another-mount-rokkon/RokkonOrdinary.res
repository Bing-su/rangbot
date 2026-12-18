open EncounterDefinition
let rules = (idFor: CriterionActions.idFor) => [
  onCast(
    "shishu-raiko-disciples-of-levin",
    {abilityId: One(idFor("8656")), source: "Shishu Raiko"},
    callout("global.getOut"),
  ),
  onCast("shishu-raiko-howl", {abilityId: One(idFor("8654")), source: "Shishu Raiko"}, aoe()),
  onCast(
    "shishu-raiko-master-of-levin",
    {abilityId: One(idFor("8655")), source: "Shishu Raiko"},
    callout("global.getUnder", ~options={severity: Info}),
  ),
  onCast(
    "shishu-fuko-scythe-tail",
    {abilityId: One(idFor("865A")), source: "Shishu Fuko"},
    callout("global.getOut"),
  ),
  onCast("shishu-fuko-twister", {abilityId: One(idFor("8658")), source: "Shishu Fuko"}, stack()),
  onCast(
    "shishu-fuko-crosswind",
    {abilityId: One(idFor("8659")), source: "Shishu Fuko"},
    knockback(),
  ),
  onCast("shishio-enkyo", {abilityId: One(idFor("841A")), source: "Shishio"}, aoe()),
  onCast(
    "shishio-splitting-cry",
    {abilityId: One(idFor("841B")), source: "Shishio"},
    tankBuster({}),
  ),
  bindAbility({
    id: "shishio-splitter",
    eventKind: ActionEffect,
    match: {abilityId: One(idFor("841B")), source: "Shishio"},
    suppressMs: Fixed(5000.0),
    alert: authoredAlert("goFrontOrSides", ~options={severity: Info}),
  }),
  onCast(
    "shishio-thunder-vortex",
    {abilityId: One(idFor("8412")), source: "Shishio"},
    callout("global.getUnder"),
  ),
  onCast(
    "shishu-kotengu-backward-blows",
    {abilityId: One(idFor("865C")), source: "Shishu Kotengu"},
    callout("shishuKotenguBackwardBlows", ~options={durationMs: 5700.0}),
  ),
  onCast(
    "shishu-kotengu-leftward-blows",
    {abilityId: One(idFor("865D")), source: "Shishu Kotengu"},
    callout("shishuKotenguLeftwardBlows", ~options={durationMs: 5700.0}),
  ),
  onCast(
    "shishu-kotengu-rightward-blows",
    {abilityId: One(idFor("865E")), source: "Shishu Kotengu"},
    callout("shishuKotenguRightwardBlows", ~options={durationMs: 5700.0}),
  ),
  onCast(
    "shishu-kotengu-wrath-of-the-tengu",
    {abilityId: One(idFor("8660")), source: "Shishu Kotengu"},
    callout("global.bleedAoe", ~options={severity: Info}),
  ),
  onCast(
    "shishu-kotengu-gaze-of-the-tengu",
    {abilityId: One(idFor("8661")), source: "Shishu Kotengu"},
    callout("global.lookAway"),
  ),
  onCast(
    "shishu-onmitsugashira-juji-shuriken",
    {abilityId: One(idFor("8664")), source: "Shishu Onmitsugashira"},
    getBehind(),
  ),
  onCast(
    "shishu-onmitsugashira-issen",
    {abilityId: One(idFor("8662")), source: "Shishu Onmitsugashira"},
    tankBuster({}),
  ),
  onCast(
    "shishu-onmitsugashira-huton",
    {abilityId: One(idFor("8663")), source: "Shishu Onmitsugashira"},
    callout("shishuOnmitsugashiraHuton"),
  ),
  onCast(
    "gorai-unenlightenment",
    {abilityId: One("8534"), source: "Gorai the Uncaged"},
    callout("global.bleedAoe", ~options={severity: Info}),
  ),
  onCast(
    "gorai-brazen-ballad-purple",
    {abilityId: One("8509"), source: "Gorai the Uncaged"},
    callout("goraiBrazenBalladPurple"),
  ),
  onCast(
    "gorai-brazen-ballad-blue",
    {abilityId: One("850A"), source: "Gorai the Uncaged"},
    callout("goraiBrazenBalladBlue"),
  ),
  onCast(
    "gorai-torching-torment",
    {abilityId: One("8532"), source: "Gorai the Uncaged"},
    tankBuster({}),
  ),
  onCast(
    "gorai-impure-purgation-first-hit",
    {abilityId: One("852F"), source: "Gorai the Uncaged"},
    callout("goraiImpurePurgationFirstHit"),
  ),
  bindAbility({
    id: "gorai-impure-purgation-second-hit",
    eventKind: StartsUsing,
    match: {abilityId: One(idFor("8531")), source: "Gorai the Uncaged"},
    suppressMs: Fixed(5000.0),
    response: moveAway(),
  }),
  onCast(
    "gorai-humble-hammer",
    {abilityId: One(idFor("8525")), source: "Gorai the Uncaged"},
    callout("goraiHumbleHammer"),
    ~options={condition: RokkonState.isYou},
  ),
  onCast(
    "gorai-fighting-spirits",
    {abilityId: One("852B"), source: "Gorai the Uncaged"},
    knockback(~options={severity: Info}, ()),
  ),
  bindAbility({
    id: "gorai-fire-spread",
    eventKind: ActionEffect,
    match: {abilityId: One(idFor("8511")), source: "Gorai the Uncaged"},
    suppressMs: Fixed(30000.0),
    response: moveAway(),
  }),
  onCast("moko-kenki-release", {abilityId: One(idFor("85E0")), source: "Moko the Restless"}, aoe()),
  onCast(
    "moko-lateral-slice",
    {abilityId: One(idFor("85E3")), source: "Moko the Restless"},
    tankBuster({}),
  ),
  onCast(
    "moko-scarlet-auspice",
    {abilityId: One(idFor("85D1")), source: "Moko the Restless"},
    callout("mokoScarletAuspice"),
  ),
  onCast(
    "moko-azure-auspice",
    {abilityId: One(idFor("85D4")), source: "Moko the Restless"},
    callout("mokoAzureAuspice"),
  ),
  bindAbility({
    id: "moko-azure-auspice-followup",
    eventKind: ActionEffect,
    match: {abilityId: One(idFor("85D4")), source: "Moko the Restless"},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("mokoAzureAuspiceFollowup", ~options={severity: Info}),
  }),
]
