open EncounterDefinition

type state = {dike: Null.t<TankCleaveMarkers.batch>}
type dikeContext = {event: targetEvent, world: targetWorld, nowMs: float, state: state}
type warningContext = {state: state}
type discordEffect = {effectId: string, targetId: string}
type discordContext = {event: discordEffect, world: targetWorld}
type recipient = {targetId: string, target: string}
type castContext = {event: recipient, world: targetWorld}

let source = "Themis"
let cast = castFrom(source)
let dikeTiming: TankCleaveMarkers.timing = {collectMs: 500.0, suppressMs: 10000.0}

let info = (id, ability, message) =>
  cast(id, One(ability), callout(message, ~options={severity: Info}))

let encounter = define({
  id: "ew-raid-p11n",
  zoneId: Zone("47F"),
  initialState: () => {dike: Null.null},
  triggers: [
    info("eunomia", "81E2", "global.bleedAoe"),
    info("divisive-in", "81B4", "lineThenIn"),
    info("divisive-out", "81B3", "lineThenOut"),
    cast("dineis", One("8725"), callout("baitPuddles", ~options={severity: Alert})),
    info("dismissal-in", "81FB", "knockbackThenIn"),
    info("dismissal-out", "81FA", "knockbackStayOut"),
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
    bindMarker({
      id: "dike-collect",
      eventKind: HeadMarker,
      match: {markerId: One("00DA")},
      updateState: ({event, world, nowMs, state}: dikeContext) => {
        dike: Null.make(
          TankCleaveMarkers.collect(state.dike, nowMs, isTarget({event, world}), dikeTiming),
        ),
      },
    }),
    bindMarker({
      id: "dike",
      eventKind: HeadMarker,
      match: {markerId: One("00DA")},
      delayMs: Fixed(dikeTiming.collectMs),
      suppressMs: Fixed(dikeTiming.suppressMs),
      postRun: ({state}: warningContext) => {
        let onSelf = state.dike->Null.mapOr(false, batch => batch.onSelf)
        let key = onSelf ? "global.tankBusterOnYou" : "tankBusters"
        {alerts: [authoredAlert(key, ~options={severity: Info})]}
      },
    }),
    bindMarker({
      id: "upheld-dynamo",
      eventKind: HeadMarker,
      match: {markerId: One("01CF")},
      postRun: ({event, world}: castContext) => {
        let alert = if isTarget({event: {targetId: event.targetId}, world}) {
          authoredAlert("cleaveStayIn", ~options={severity: Info})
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
    bindMarker({
      id: "styx",
      eventKind: HeadMarker,
      match: {markerId: One("0131")},
      response: stack(),
    }),
    bindMarker({
      id: "blinding-light",
      eventKind: HeadMarker,
      match: {markerId: One("01D2")},
      condition: isTarget,
      response: spread(),
    }),
    onCast(
      "divisive-double",
      {abilityId: One("81D7"), source: "Illusory Themis"},
      callout("lineThenInOnDark", ~options={severity: Info}),
    ),
  ],
})
