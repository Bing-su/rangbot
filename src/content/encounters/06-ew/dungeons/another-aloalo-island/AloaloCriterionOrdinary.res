open EncounterDefinition
let rules = (idFor: CriterionActions.idFor) => [
  onCast(
    "kiwakin-sharp-strike",
    {abilityId: One(idFor("8C63")), source: "Aloalo Kiwakin"},
    tankBuster({}),
  ),
  onCast(
    "kiwakin-tail-screw",
    {abilityId: One(idFor("8BB8")), source: "Aloalo Kiwakin"},
    moveAway(),
  ),
  onCast("snipper-water-iii", {abilityId: One(idFor("8C64")), source: "Aloalo Snipper"}, stack()),
  onCast(
    "snipper-bubble-shower",
    {abilityId: One(idFor("8BB9")), source: "Aloalo Snipper"},
    callout("backThenFront", ~options={severity: Info}),
  ),
  bindAbility({
    id: "snipper-crab-dribble",
    eventKind: ActionEffect,
    match: {abilityId: One(idFor("8BB9")), source: "Aloalo Snipper"},
    suppressMs: Fixed(5000.0),
    alert: authoredAlert("global.goFront", ~options={severity: Info}),
  }),
  onCast("ray-hydrocannon", {abilityId: One(idFor("8BBD")), source: "Aloalo Ray"}, getBehind()),
  onCast(
    "ray-expulsion",
    {abilityId: One(idFor("8BBF")), source: "Aloalo Ray"},
    callout("global.getOut"),
  ),
  onCast(
    "ray-electric-whorl",
    {abilityId: One(idFor("8BBE")), source: "Aloalo Ray"},
    callout("global.getUnder", ~options={severity: Info}),
  ),
  onCast(
    "monk-cross-attack",
    {abilityId: One(idFor("8BBB")), source: "Aloalo Monk"},
    tankBuster({}),
  ),
  onCast(
    "ketuduke-tidal-roar",
    {abilityId: One("8AD4"), source: "Ketuduke"},
    callout("global.bleedAoe", ~options={severity: Info}),
  ),
  onCast("ketuduke-bubble-net", {abilityId: Many(["8AC5", "8AAD"]), source: "Ketuduke"}, aoe()),
  onCast(
    "wood-golem-ovation",
    {abilityId: One(idFor("8BC1")), source: "Aloalo Wood Golem"},
    getBehind(~options={severity: Info}, ()),
  ),
  onCast(
    "islekeeper-gravity-force",
    {abilityId: One(idFor("8BC5")), source: "Aloalo Islekeeper"},
    stack(),
  ),
  onCast(
    "islekeeper-isle-drop",
    {abilityId: One(idFor("8C6F")), source: "Aloalo Islekeeper"},
    callout("islekeeperIsleDrop", ~options={severity: Info}),
  ),
  onCast(
    "islekeeper-ancient-quaga",
    {abilityId: One(idFor("8C4E")), source: "Aloalo Islekeeper"},
    callout("global.bleedAoe", ~options={severity: Info}),
  ),
  onCast("lala-inferno-theorem", {abilityId: One(idFor("88AE")), source: "Lala"}, aoe()),
  onCast("lala-strategic-strike", {abilityId: One(idFor("88AD")), source: "Lala"}, tankBuster({})),
  onCast("statice-aero-iv", {abilityId: One(idFor("8949")), source: "Statice"}, aoe()),
  onCast(
    "statice-shocking-abandon",
    {abilityId: One(idFor("8948")), source: "Statice"},
    tankBuster({}),
  ),
]
