open EncounterDefinition

type spawnEvent = {name: string}
type spawnContext = {event: spawnEvent}
let march = ForcedMarch.effectIds

let leonCast = castFrom("Gymnasiou Leon")
let satyros = "Gymnasiou Satyros"
let satyrosCast = castFrom(satyros)
let tritonCast = castFrom("Gymnasiou Triton")
let tigrisCast = castFrom("Gymnasiou Tigris")
let pithekosCast = castFrom("Gymnasiou Pithekos")
let megakanthaCast = castFrom("Gymnasiou Megakantha")
let acheloiosCast = castFrom("Gymnasiou Acheloios")
let meganereis = "Gymnasiou Meganereis"
let meganereisCast = castFrom(meganereis)
let sphinx = "Gymnasiou Sphinx"
let sphinxCast = castFrom(sphinx)
let styphnolobion = "Gymnasiou Styphnolobion"
let styphnolobionCast = castFrom(styphnolobion)
let lyssaCast = castFrom("Lyssa Chrysine")
let lampasCast = castFrom("Lampas Chrysine")
let mandragorasCast = castFrom("Gymnasiou Mandragoras")
let narkissos = "Narkissos"
let narkissosCast = castFrom(narkissos)
let info = {severity: Info}

let brainstorm = (direction, effect, message) =>
  bindEffect({
    id: "brainstorm-" ++ direction,
    eventKind: GainsEffect,
    match: {effectId: One(effect), source: narkissos},
    condition: isTarget,
    alert: authoredAlert(message, ~options=info),
  })

let encounter = casts(
  ~id="ew-map-the-shifting-gymnasion-agonon",
  ~zoneId="463",
  [
    bindCombatant({
      // Lampas and Lyssa can spawn together, so use a single callout for both.
      id: "lampas-or-lyssa",
      eventKind: AddedCombatant,
      scope: Territory,
      match: {npcNameId: Many(["12034", "12035"])},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("rareSpawn", ~options=info),
      resolve: ({event}: spawnContext) => dict{"name": event.name},
    }),
    bindCombatant({
      id: "gymnasiou-mandragorai",
      eventKind: AddedCombatant,
      scope: Territory,
      match: {npcNameId: Many(["12036", "12037", "12038", "12039", "12040"])},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("mandragorasSpawn", ~options=info),
    }),
    leonCast("inferno-blast", One("7DCC"), callout("global.awayFromFront")),
    leonCast("flare-star", One("8030"), aoe()),
    leonCast("roar", One("7DC9"), callout("global.getOut", ~options=info)),
    leonCast("pounce", One("7DC8"), tankBuster({})),
    bindAbility({
      id: "storm-wing",
      eventKind: StartsUsing,
      match: {abilityId: Many(["7DDB", "7DDD"]), source: satyros},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("avoidGreenNails"),
    }),
    satyrosCast("dread-dive", One("7DDA"), tankBuster({})),
    bindAbility({
      id: "wingblow",
      eventKind: StartsUsing,
      match: {abilityId: Many(["7DE0", "7DE1"]), source: satyros},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("global.getOut"),
    }),
    tritonCast("pelagic-cleaver", One("7DE6"), callout("global.awayFromFront")),
    tritonCast("aquatic-lance", One("7DE7"), callout("global.getOut")),
    tritonCast("protolithic-puncture", One("7DE4"), tankBuster({})),
    tigrisCast("absolute-zero", One("7DD0"), callout("global.awayFromFront")),
    tigrisCast("eyeshine", One("7DCF"), callout("global.lookAway")),
    tigrisCast("frumious-jaws", One("7DCE"), tankBuster({})),
    bindMarker({
      id: "thundercall",
      eventKind: HeadMarker,
      match: {markerId: One("006F")},
      condition: isTarget,
      alert: authoredAlert("placeMarkerOnWall"),
    }),
    pithekosCast("spark", One("7DD8"), callout("global.getIn")),
    pithekosCast("sweeping-gouge", One("7DD3"), tankBuster({})),
    megakanthaCast("vine-whip", One("7DDE"), tankBuster({})),
    megakanthaCast("odious-atmosphere", One("7DF1"), callout("stayBehind")),
    megakanthaCast("sludge-bomb", One("7DED"), getBehind(~options=info, ())),
    acheloiosCast("tail-swing", One("7E17"), callout("global.getOut")),
    acheloiosCast(
      "double-hammer",
      One("7E19"),
      leftThenRight({speechKey: "global.leftThenRightSpeech"}),
    ),
    // The source confirms rotation with an uncertain four-cleave sequence.
    acheloiosCast("quadruple-hammer", One("7E18"), callout("dodgeRotatingCleaves")),
    acheloiosCast("deadly-hold", One("7E13"), tankBuster({})),
    bindAbility({
      id: "wave-of-turmoil",
      eventKind: StartsUsing,
      match: {abilityId: Many(["7E01", "7E02"]), source: meganereis},
      suppressMs: Fixed(1000.0),
      response: knockback(),
    }),
    onCast(
      "falling-water",
      {abilityId: One("7E04"), source: meganereis},
      spread(),
      ~options={condition: isTarget},
    ),
    meganereisCast("ceras", One("7DFF"), tankBuster({})),
    meganereisCast("hydrocannon", One("7E00"), callout("global.awayFromFront")),
    bindAbility({
      id: "plume-explosion",
      eventKind: StartsUsing,
      match: {abilityId: One("7E11"), source: "Verdant Plume"},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("getUnderVerdantPlume"),
    }),
    sphinxCast("fervid-pulse", One("7E10"), callout("global.intercards")),
    sphinxCast("frigid-pulse", One("7E0E"), callout("global.getIn")),
    onCast(
      "feather-rain",
      {abilityId: One("7E0F"), source: sphinx},
      spread(),
      ~options={condition: isTarget},
    ),
    sphinxCast("scratch", One("7E09"), tankBuster({})),
    styphnolobionCast("rake", One("7DF5"), tankBuster({})),
    styphnolobionCast("tiiimbeeer", One("7DF6"), aoe()),
    onCast(
      "earth-shaker",
      {abilityId: One("7DFB"), source: styphnolobion},
      callout("earthShakerOnYou"),
      ~options={condition: isTarget},
    ),
    styphnolobionCast(
      "earth-quaker",
      One("7DF9"),
      callout("outThenIn", ~options={...info, speechKey: "global.outThenInSpeech"}),
    ),
    lyssaCast("heavy-smash", One("7E3A"), stack()),
    lyssaCast(
      "frigid-needle",
      One("7E36"),
      callout("outThenIn", ~options={...info, speechKey: "global.outThenInSpeech"}),
    ),
    lyssaCast(
      "circle-of-ice",
      One("7E38"),
      callout("inThenOut", ~options={...info, speechKey: "global.inThenOutSpeech"}),
    ),
    lyssaCast("howl", One("7E28"), callout("addsSoon", ~options=info)),
    lyssaCast("skull-dasher", One("7E32"), tankBuster({})),
    lampasCast("lightburst", One("7E22"), tankBuster({})),
    lampasCast("summon", One("7E20"), callout("addsSoon", ~options=info)),
    mandragorasCast("ram", One("7E29"), tankBuster({})),
    mandragorasCast("saibai-mandragora", One("7E2C"), callout("addsSoon", ~options=info)),
    narkissosCast("fetching-fulgence", One("7E4C"), callout("global.lookAway")),
    narkissosCast("lash", One("7E4A"), tankBuster({})),
    narkissosCast("extensible-tendrils", One("7E53"), callout("global.cardinals")),
    brainstorm("forward", march.forward, "marchForward"),
    brainstorm("backward", march.backward, "marchBackward"),
    brainstorm("left", march.left, "marchLeft"),
    brainstorm("right", march.right, "marchRight"),
  ],
)
