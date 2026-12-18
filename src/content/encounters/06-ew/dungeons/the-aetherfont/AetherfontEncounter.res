open EncounterDefinition

let lyngbakr = castFrom("Lyngbakr")
let arkas = "Arkas"
let arkasCast = castFrom(arkas)
let octomammoth = "Octomammoth"
let octomammothCast = castFrom(octomammoth)

let encounter = casts(
  ~id="ew-dungeon-the-aetherfont",
  ~zoneId="466",
  [
    lyngbakr("lyngbakr-raidwide", Many(["823A", "8237"]), aoe()),
    lyngbakr("lyngbakr-tidal-breath", One("8240"), getBehind()),
    lyngbakr("floodstide", One("823D"), spread(~options={durationMs: 8000.0}, ())),
    lyngbakr("tidalspout", One("823F"), stack()),
    lyngbakr("sonic-bloop", One("8241"), tankBuster({})),
    arkasCast("initial-battle-cry", One("872D"), aoe()),
    arkasCast("battle-cry", One("8254"), callout("aoeGetMiddle")),
    arkasCast("ripper-claw", One("8258"), tankBuster({})),
    arkasCast("lightning-claw", One("8798"), stack()),
    // The stack's damage is followed by a centered AoE.
    onActionEffect(
      "electrify",
      {abilityId: One("8256"), source: arkas},
      callout("global.getOut"),
      ~suppressMs=5000.0,
    ),
    octomammothCast("tidal-roar", One("824C"), aoe()),
    octomammothCast("saline-spit", One("8248"), callout("betweenPlatforms")),
    onCast(
      "water-drop",
      {abilityId: One("8684"), source: octomammoth},
      spread(),
      ~options={condition: isTarget},
    ),
    octomammothCast("octomammoth-tidal-breath", One("824A"), getBehind()),
    octomammothCast("breathstroke", One("86F7"), callout("behindAvoidTentacles")),
  ],
)
