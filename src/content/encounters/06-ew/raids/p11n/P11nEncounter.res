open EncounterDefinition

type discordEffect = {effectId: string, targetId: string}
type discordContext = {event: discordEffect, world: targetWorld}
type recipient = {targetId: string, target: string}
type castContext = {event: recipient, world: targetWorld}

let source = "Themis"
let cast = castFrom(source)
let infoCast = (id, ability, message) => cast(id, One(ability), callout(message, ~options=info))

let encounter = define({
  id: "ew-raid-p11n",
  zoneId: Zone("47F"),
  initialState: TankCleaveMarkers.initialState,
  triggers: [
    infoCast("eunomia", "81E2", "global.bleedAoe"),
    infoCast("divisive-in", "81B4", "lineThenIn"),
    infoCast("divisive-out", "81B3", "lineThenOut"),
    cast("dineis", One("8725"), callout("baitPuddles", ~options={severity: Alert})),
    infoCast("dismissal-in", "81FB", "knockbackThenIn"),
    infoCast("dismissal-out", "81FA", "knockbackStayOut"),
    bindEffect({
      id: "discord",
      eventKind: GainsEffect,
      match: {effectId: Many(["DE3", "DE4"])},
      condition: ({event, world}: discordContext) =>
        isTarget({event: {targetId: event.targetId}, world}),
      postRun: ({event}: discordContext) => {
        alerts: [authoredAlert(event.effectId == "DE4" ? "lightPuddle" : "darkPuddle")],
      },
    }),
    ...TankCleaveMarkers.paired(
      "dike",
      "00DA",
      ~warningId="dike",
      ~timing={collectMs: 500.0, suppressMs: 10000.0},
      onSelf => announce(onSelf ? "global.tankBusterOnYou" : "tankBusters", ~options=info),
    ),
    bindMarker({
      id: "upheld-dynamo",
      eventKind: HeadMarker,
      match: {markerId: One("01CF")},
      postRun: ({event, world}: castContext) => {
        let alert = if isTarget({event: {targetId: event.targetId}, world}) {
          authoredAlert("cleaveStayIn", ~options=info)
        } else {
          authoredAlert(
            "cleaveThenIn",
            ~options={severity: Info, values: dict{"target": event.target}},
          )
        }
        {alerts: [alert]}
      },
    }),
    bindMarker({
      id: "upheld-chariot",
      eventKind: HeadMarker,
      match: {markerId: One("013E")},
      postRun: ({event}: castContext) => {
        alerts: [
          authoredAlert(
            "stackThenOut",
            ~options={severity: Info, values: dict{"target": event.target}},
          ),
        ],
      },
    }),
    onHeadMarker("styx", One("0131"), stack()),
    onHeadMarker("blinding-light", One("01D2"), spread(), ~condition=isTarget),
    onCast(
      "divisive-double",
      {abilityId: One("81D7"), source: "Illusory Themis"},
      callout("lineThenInOnDark", ~options=info),
    ),
  ],
})
