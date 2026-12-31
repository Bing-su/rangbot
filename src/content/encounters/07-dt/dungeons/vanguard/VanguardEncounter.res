open EncounterDefinition

type state = {seenFirstRush: bool}
type rushContext = {state: state}

let commanderCast = castFrom("Vanguard Commander R8")
let protectorCast = castFrom("Protector")
let zander = "Zander the Snakeskinner"
let zanderCast = castFrom(zander)

let initialState = () => {seenFirstRush: false}

let encounter = define({
  id: "dt-dungeon-vanguard",
  zoneId: Zone("4AE"),
  initialState,
  triggers: [
    DungeonArena.opening(Many(["1333", "1334", "1335"]), initialState),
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
    bindAbility({
      id: "rush",
      eventKind: StartsUsing,
      match: {abilityId: One("8ED9"), source: "Vanguard Sentry R8"},
      suppressMs: Fixed(1000.0),
      postRun: ({state}: rushContext) => {
        let message = state.seenFirstRush ? "spreadAndDodgeGrid" : "dodgeNorthSouth"
        {
          state: {seenFirstRush: true},
          alerts: [authoredAlert(message, ~options={durationMs: 6000.0})],
        }
      },
    }),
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
