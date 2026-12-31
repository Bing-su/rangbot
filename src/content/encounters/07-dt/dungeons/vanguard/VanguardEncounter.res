open EncounterDefinition

type state = {seenFirstRush: bool}

let commanderCast = castFrom("Vanguard Commander R8")
let protectorCast = castFrom("Protector")
let zander = "Zander the Snakeskinner"
let zanderCast = castFrom(zander)

let initialState = () => {seenFirstRush: false}

let encounter = define({
  id: "dt-dungeon-vanguard",
  zoneId: Zone("4AE"),
  triggers: [
    commanderCast("commander-electrowave", One("8EDB"), aoe()),
    commanderCast(
      "enhanced-mobility-corners",
      Many(["8ECF", "98E5"]),
      callout("outsideCorners", ~options={severity: Info, durationMs: 11000.0}),
    ),
    commanderCast(
      "enhanced-mobility-inside",
      Many(["8ED0", "98E4"]),
      callout("goInside", ~options={severity: Info, durationMs: 11000.0}),
    ),
    Mechanic.make(
      ~id="rush",
      ~initial=initialState,
      [
        Mechanic.system({
          id: DungeonArena.openingId,
          match: DungeonArena.openingMatch(Many(["1333", "1334", "1335"])),
          preRun: _ => initialState(),
        }),
        Mechanic.cast({
          match: {abilityId: One("8ED9"), source: "Vanguard Sentry R8"},
          suppressMs: 1000.0,
          postRun: ({localState}) => {
            let message = localState.seenFirstRush ? "spreadAndDodgeGrid" : "dodgeNorthSouth"
            {
              localState: {seenFirstRush: true},
              alerts: [authoredAlert(message, ~options={durationMs: 6000.0})],
            }
          },
        }),
      ],
    ),
    protectorCast("protector-electrowave", One("9129"), aoe()),
    protectorCast("rapid-thunder", One("912A"), tankBuster()),
    EffectReminder.personal(
      "acceleration-bomb",
      {effectId: One("EDA")},
      stopMoving(~options={countdownMs: 5000.0, durationMs: 5000.0}, ()),
      ~at=BeforeExpiry(5000.0),
      ~cancelOn=DungeonArena.cancelOnOpening,
    ),
    protectorCast("tracking-bolt", One("91E4"), spread()),
    protectorCast("heavy-blast-cannon", One("91E1"), stack()),
    zanderCast("zander-raidwide", Many(["8EF2", "8EF4"]), aoe()),
    zanderCast("zander-buster", Many(["8EF3", "8EF5"]), tankBuster()),
    onCast(
      "soulbane-shock",
      {abilityId: One("9422"), source: zander},
      spread(),
      ~condition=isTarget,
    ),
    zanderCast("foreguard", One("8EED"), getBehind()),
    zanderCast("rearguard", One("8EEE"), callout("goFront")),
  ],
})
