open EncounterDefinition
let info = {severity: Info}

let rules = [
  onCast(
    "cloister-demon-tidal-breath",
    {abilityId: One("A190"), source: "Cloister Demon"},
    getBehind(),
  ),
  onCast(
    "berserker-scathing-sweep",
    {abilityId: One("A6C3"), source: "Crescent Berserker"},
    getBehind(),
  ),
  onCast("hinkypunk-dread-dive", {abilityId: One("A1A4"), source: "Hinkypunk"}, tankBuster()),
  onCast(
    "hinkypunk-shades-nest",
    {abilityId: Many(["A19C", "A19D", "A430", "A431"]), source: "Hinkypunk"},
    callout("global.getIn"),
    ~suppressMs=1000.0,
  ),
  onCast(
    "hinkypunk-shades-crossing",
    {abilityId: Many(["A19F", "A1A0", "A432", "A433"]), source: "Hinkypunk"},
    callout("global.intercards"),
    ~suppressMs=1000.0,
  ),
  onCast(
    "hinkypunk-lamplight",
    {abilityId: Many(["A1A5", "A310"]), source: "Hinkypunk"},
    aoe(),
    ~suppressMs=1000.0,
  ),
  onCast(
    "black-star-choco-windstorm",
    {abilityId: One("A0BB"), source: "Black Star"},
    callout("global.getOut"),
  ),
  onCast(
    "black-star-choco-cyclone",
    {abilityId: One("A0BC"), source: "Black Star"},
    callout("global.getIn"),
  ),
  onCast("neo-garula-squash", {abilityId: One("A0E5"), source: "Neo Garula"}, tankBuster()),
  onCast(
    "lion-rampant-fearsome-glint",
    {abilityId: One("A1C3"), source: "Lion Rampant"},
    callout("global.awayFromFront"),
  ),
  onCast("death-claw-dirty-nails", {abilityId: One("A174"), source: "Death Claw"}, tankBuster()),
  onCast(
    "death-claw-grip-of-poison",
    {abilityId: One("A175"), source: "Death Claw"},
    callout("bleedAoe", ~options=info),
  ),
  onCast(
    "death-claw-vertical-crosshatch",
    {abilityId: Many(["A16B", "A172"]), source: "Death Claw"},
    callout("sidesThenFrontBack"),
  ),
  onCast(
    "death-claw-horizontal-crosshatch",
    {abilityId: Many(["A16C", "A173"]), source: "Death Claw"},
    callout("frontBackThenSides"),
  ),
  onCast(
    "repaired-lion-holy-blaze",
    {abilityId: One("A151"), source: "Repaired Lion"},
    callout("global.awayFromFront"),
  ),
  onCast("repaired-lion-scratch", {abilityId: One("A155"), source: "Repaired Lion"}, tankBuster()),
  onCast(
    "nymian-petalodus-hydrocleave",
    {abilityId: One("A88D"), source: "Nymian Petalodus"},
    callout("global.awayFromFront"),
  ),
  onCast(
    "giant-bird-gale-cannon",
    {abilityId: One("A13A"), source: "Giant Bird"},
    callout("global.awayFromFront"),
  ),
  onCast(
    "sisyphus-trounce",
    {abilityId: One("A3F4"), source: "Sisyphus"},
    callout("global.awayFromFront"),
  ),
  onCast("sisyphus-thunder-iv", {abilityId: One("A407"), source: "Sisyphus"}, aoe()),
  onCast(
    "sisyphus-thunderous-memory-in",
    {abilityId: Many(["A3F7", "A3F8"]), source: "Sisyphus"},
    callout("global.getIn"),
    ~suppressMs=1000.0,
  ),
  onCast(
    "sisyphus-thunderous-memory-out",
    {abilityId: Many(["A3F5", "A3F6"]), source: "Sisyphus"},
    callout("global.getOut"),
    ~suppressMs=1000.0,
  ),
  onCast(
    "sisyphus-thrice-come-thunder",
    {abilityId: One("A3FF"), source: "Sisyphus"},
    callout("dodgeRings", ~options=info),
    ~suppressMs=1000.0,
  ),
  onCast(
    "dehumidifier-fluid-swing",
    {abilityId: One("768F"), source: "Dehumidifier"},
    callout("global.awayFromFront"),
  ),
  onCast(
    "advanced-aevis-zombie-breath",
    {abilityId: One("A414"), source: "Advanced Aevis"},
    getBehind(),
  ),
  onCast(
    "advanced-aevis-triple-flight",
    {abilityId: One("A41C"), source: "Advanced Aevis"},
    callout("inOutSides", ~options=info),
  ),
  onCast(
    "advanced-aevis-quarry-lake",
    {abilityId: Many(["A412", "A413"]), source: "Advanced Aevis"},
    callout("lookAway", ~options=info),
    ~suppressMs=1000.0,
  ),
  onCast(
    "advanced-aevis-breath-wing",
    {abilityId: One("A418"), source: "Advanced Aevis"},
    callout("outInSides", ~options=info),
  ),
  onCast(
    "ropross-biting-scratch",
    {abilityId: One("A1AC"), source: "Ropross"},
    callout("global.awayFromFront"),
  ),
  onCast("ropross-aero-iv", {abilityId: One("A1AF"), source: "Ropross"}, aoe()),
  onCast(
    "lifereaper-soul-sweep",
    {abilityId: Many(["A4C1", "A4C5"]), source: "Lifereaper"},
    getBehind(),
  ),
  onCast(
    "lifereaper-menace",
    {abilityId: Many(["A4BF", "A4C4"]), source: "Lifereaper"},
    callout("global.getOut"),
  ),
  onCast("lifereaper-dismal-roar", {abilityId: One("A4C9"), source: "Lifereaper"}, aoe()),
  onCast(
    "lifereaper-sweeping-charge",
    {abilityId: One("A4C2"), source: "Lifereaper"},
    callout("followDashBehind", ~options=info),
  ),
  onCast(
    "lifereaper-menacing-charge",
    {abilityId: One("A4C3"), source: "Lifereaper"},
    callout("awayAfterDash", ~options=info),
  ),
  onCast(
    "gilded-headstone-flaring-epigraph",
    {abilityId: One("A350"), source: "Gilded Headstone"},
    aoe(),
    ~suppressMs=1000.0,
  ),
  onCast(
    "gilded-headstone-epigraph",
    {abilityId: One("A33E"), source: "Gilded Headstone"},
    callout("global.awayFromFront"),
  ),
  onCast(
    "gilded-headstone-erosive-eye-look-away",
    {abilityId: Many(["A340", "A341"]), source: "Gilded Headstone"},
    callout("lookAway", ~options=info),
  ),
  onCast(
    "gilded-headstone-erosive-eye-look-towards",
    {abilityId: Many(["A342", "A343"]), source: "Gilded Headstone"},
    callout("lookTowards", ~options=info),
  ),
  onCast(
    "execrator-mini",
    {abilityId: One("A826"), source: "Execrator"},
    callout("global.awayFromFront"),
  ),
  onCast(
    "execrator-dark-mist",
    {abilityId: One("A828"), source: "Execrator"},
    callout("global.getOut"),
  ),
  onCast(
    "observer-stare",
    {abilityId: One("A904"), source: "Observer"},
    callout("global.awayFromFront"),
  ),
  onCast(
    "observer-oogle",
    {abilityId: One("A823"), source: "Observer"},
    callout("lookAway", ~options=info),
  ),
  onCast(
    "nammu-receding-twin-tides",
    {abilityId: One("A32D"), source: "Nammu"},
    callout("outThenIn", ~options=info),
  ),
  onCast(
    "nammu-encroaching-twin-tides",
    {abilityId: One("A330"), source: "Nammu"},
    callout("inThenOut", ~options=info),
  ),
  onCast("nammu-left-twin-tentacle", {abilityId: One("A333"), source: "Nammu"}, rightThenLeft()),
  onCast("nammu-right-twin-tentacle", {abilityId: One("A335"), source: "Nammu"}, leftThenRight()),
  onCast(
    "nammu-void-water-iv",
    {abilityId: Many(["A339", "A33A"]), source: "Nammu"},
    aoe(),
    ~suppressMs=1000.0,
  ),
]
