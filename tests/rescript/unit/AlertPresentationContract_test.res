module Alert = AlertPresentation
module Check = LogTest.Check
type fixture = {
  dueMs: float,
  instruction: option<Instruction.scene>,
  messageKey: string,
  display?: bool,
  speechKey?: string,
  sound?: string,
  outputId?: string,
  durationMs?: float,
  values?: dict<string>,
}
external publish: fixture => Alert.alert = "%identity"
external inspect: Alert.alert => fixture = "%identity"
@get external owner: Alert.change => string = "id"
@module("fast-check") external constant: 'value => Check.generator<'value> = "constant"
@module("fast-check") external boolean: unit => Check.generator<bool> = "boolean"
@module("fast-check") external record: 'fields => Check.generator<'value> = "record"
@module("fast-check") @variadic
external oneOf: array<Check.generator<'value>> => Check.generator<'value> = "oneof"
@module("fast-check")
external optional: (
  Check.generator<'value>,
  {"nil": option<'value>},
) => Check.generator<option<'value>> = "option"
@val external copy: 'value => 'value = "structuredClone"
@val @scope("JSON") external encode: 'value => string = "stringify"

let equal = LogTest.equal
let partial = EncounterScenario.partial
let strict = (actual, expected) => Vitest.expect(actual)->LogTest.strictlyEqual(expected)
let alert = (dueMs, messageKey): fixture => {dueMs, instruction: None, messageKey}
let withOwner = (alert: fixture, id) => publish({...alert, outputId: id})
let upsert = (operation, id, alert): Alert.change => Upsert({id, alert: publish(alert), operation})
let retract = (id: string): Alert.change => Retract({id: id})
let empty: Alert.presentation = {visible: [], announce: []}
let tracked = Check.constants(["left", "right", "boss"])
let changes = {
  let generated: Check.generator<Alert.alert> = record({
    "dueMs": Check.integer({"min": 0.0, "max": 10000.0}),
    "instruction": constant(None),
    "messageKey": Check.constants(["left", "right", "warning"]),
    "display": optional(boolean(), {"nil": None}),
    "speechKey": optional(Check.constants(["warning", "custom"]), {"nil": None}),
    "sound": optional(constant("powerUp"), {"nil": None}),
  })
  let retract: Check.generator<Alert.change> = record({"kind": constant("retract"), "id": tracked})
  let upsert: Check.generator<Alert.change> = record({
    "kind": constant("upsert"),
    "id": tracked,
    "operation": Check.constants([Alert.Emitted, Updated, Restored]),
    "alert": generated,
  })
  Check.array(oneOf([retract, upsert]), {"maxLength": 32})
}
let active = [publish(alert(0.0, "unowned")), withOwner(alert(0.0, "previous"), "left")]

Vitest.verify(
  "keeps only each owner's final visible write and drops retracted announcements without mutating inputs",
  () => {
    Check.verify(
      Check.property(changes, batch => {
        let before = copy({"active": active, "batch": batch})
        let result = Alert.presentAlerts(active, batch)
        let untouched =
          active->Array.filter(
            alert =>
              !(batch->Array.some(change => Some(owner(change)) == alert.SessionFrame.outputId)),
          )
        // Find final writes by looking ahead. The production reducer instead applies writes in order.
        let finalWrites = batch->Array.filterWithIndex(
          (change, index) =>
            !(
              batch
              ->Array.slice(~start=index + 1)
              ->Array.some(later => owner(later) == owner(change))
            ),
        )
        let expected = finalWrites->Array.filterMap(
          change =>
            switch change {
            | Alert.Upsert({id, alert}) if alert.SessionFrame.display != Some(false) =>
              Some(withOwner(inspect(alert), id))
            | _ => None
            },
        )
        let announced = finalWrites->Array.filterMap(
          change =>
            switch change {
            | Alert.Retract(_) => None
            | Upsert({id}) =>
              let history = batch->Array.filter(candidate => owner(candidate) == id)
              let latestRetraction = history->Array.findLastIndex(
                candidate =>
                  switch candidate {
                  | Alert.Retract(_) => true
                  | _ => false
                  },
              )
              let voiced =
                history
                ->Array.slice(~start=latestRetraction + 1)
                ->Array.some(
                  candidate =>
                    switch candidate {
                    | Alert.Retract(_) => false
                    | Upsert({alert, operation}) =>
                      Alert.speechKey(alert)->Option.isSome ||
                      alert.SessionFrame.sound->Option.isSome ||
                      (operation == Emitted && alert.SessionFrame.display != Some(false))
                    },
                )
              voiced ? Some(id) : None
            },
        )
        equal(result.visible, untouched->Array.concat(expected))
        equal(
          result.announce->Array.map(alert => alert.outputId)->Set.fromArray,
          announced->Array.map(id => Some(id))->Set.fromArray,
        )
        equal(result.announce->Array.length, announced->Array.length)
        equal({"active": active, "batch": batch}, before)
      }),
      {"numRuns": 100, "examples": [[[]]]},
    )
  },
)

Vitest.verify("preserves final visible rows across batch splits", () => {
  Check.verify(
    Check.twoArguments(changes, Check.integer({"min": 0.0, "max": 32.0}), (batch, split) => {
      let split = Float.toInt(split)
      let whole = Alert.presentAlerts(active, batch)
      let first = Alert.presentAlerts(active, batch->Array.slice(~end=split))
      let second = Alert.presentAlerts(first.visible, batch->Array.slice(~start=split))
      // Only the visible rows are partition-invariant. Audio is scoped to each batch.
      equal(second.visible, whole.visible)
    }),
    {"numRuns": 100, "examples": [([], 0.0)]},
  )
})

[
  (Some("warning"), None),
  (None, Some("powerUp")),
  (Some("warning"), Some("powerUp")),
]->Array.forEach(((speechKey, sound)) => {
  let audio = encode({"speechKey": speechKey, "sound": sound})
  Vitest.verify("keeps owned audio-only alerts out of visible rows with " ++ audio, () => {
    let visible = alert(1.0, "warning")
    let first = Alert.presentAlerts([], [upsert(Emitted, "warning", visible)])
    let hidden = {...visible, display: false, ?speechKey, ?sound}
    let hiddenFirst = Alert.presentAlerts([], [upsert(Emitted, "warning", hidden)])
    let updated = Alert.presentAlerts(first.visible, [upsert(Updated, "warning", hidden)])
    let retracted = Alert.presentAlerts(
      updated.visible,
      [upsert(Updated, "warning", hidden), retract("warning")],
    )
    equal(first.visible->Array.length, 1)
    equal(hiddenFirst.visible, [])
    equal(hiddenFirst.announce, [withOwner(hidden, "warning")])
    equal(updated.visible, [])
    equal(updated.announce, [withOwner(hidden, "warning")])
    equal(retracted, empty)
  })
})

Vitest.verify(
  "updates owned alerts silently and drops retracted announcements before presentation",
  () => {
    let initial = {...alert(1.0, "first"), speechKey: "first"}
    let first = Alert.presentAlerts([], [upsert(Emitted, "owned-alert", initial)])
    let update = Alert.presentAlerts(
      first.visible,
      [upsert(Updated, "owned-alert", {...initial, messageKey: "updated", speechKey: ?None})],
    )
    let removed = Alert.presentAlerts(update.visible, [retract("owned-alert")])
    let cancelled = Alert.presentAlerts(
      [],
      [upsert(Emitted, "owned-alert", initial), retract("owned-alert")],
    )
    equal(first.announce, [withOwner(initial, "owned-alert")])
    partial(update.visible, [{"messageKey": "updated", "outputId": "owned-alert"}])
    equal(update.announce, [])
    equal(removed.visible, [])
    equal(cancelled, empty)
  },
)

Vitest.verify("announces the latest text once when an alert changes before presentation", () => {
  let first = {...alert(100.0, "left"), speechKey: "left"}
  let correction = {
    ...first,
    dueMs: 200.0,
    messageKey: "right",
    speechKey: ?None,
    durationMs: 1500.0,
    values: dict{"player": "Alisaie"},
  }
  let result = Alert.presentAlerts(
    [],
    [upsert(Emitted, "direction", first), upsert(Updated, "direction", correction)],
  )
  strict(result.visible, [withOwner(correction, "direction")])
  strict(
    result.announce,
    [
      {
        "dueMs": 100.0,
        "instruction": None,
        "messageKey": "right",
        "speechKey": "right",
        "durationMs": 1600.0,
        "values": dict{"player": "Alisaie"},
        "outputId": "direction",
        "sound": None,
      },
    ],
  )
})

Vitest.verify(
  "closes encounter audio and retractions together while preserving other content",
  () => {
    let scoped = (contentId, scope) => {...publish(alert(0.0, "old")), contentId, scope}
    let phase = scoped("fight", "phase")
    let territory = scoped("fight", "territory")
    let unrelated = scoped("other", "encounter")
    let keyed = {...scoped("fight", "encounter"), outputId: "old-key"}
    let changes = [
      retract("audio-only"),
      retract("old-key"),
      upsert(Emitted, "fresh", alert(1.0, "new")),
    ]
    let (retained, owners) = Alert.closeContent(
      [phase, territory, unrelated, keyed],
      ["fight"],
      changes,
    )
    equal(retained, [territory, unrelated])
    equal(owners->Set.size, 4)
    [
      "audio-only",
      "old-key",
      `["content","fight","encounter"]`,
      `["content","fight","phase"]`,
    ]->Array.forEach(id => equal(owners->Set.has(id), true))
    equal(Alert.audioOwner(phase), Some(`["content","fight","phase"]`))
    equal(Alert.audioOwner(keyed), Some("old-key"))
    let presented = Alert.presentAlerts(retained, changes)
    equal(presented.visible->Array.map(Alert.messageKey), ["old", "old", "new"])
    equal(presented.announce->Array.map(Alert.messageKey), ["new"])
  },
)

Vitest.verify(
  "a silent correction cannot extend a queued announcement beyond its original expiry",
  () => {
    let first = {...alert(100.0, "left"), durationMs: 200.0, speechKey: "left"}
    let correction = {...alert(250.0, "right"), durationMs: 3000.0}
    let result = Alert.presentAlerts(
      [],
      [upsert(Emitted, "direction", first), upsert(Updated, "direction", correction)],
    )
    partial(
      result.announce,
      [{"messageKey": "right", "speechKey": "right", "dueMs": 100, "durationMs": 200}],
    )
    equal(result.announce->Array.filter(Alert.activeAt(300.0, _)), [])
    equal(result.visible->Array.filter(Alert.activeAt(300.0, _))->Array.length, 1)
    strict(result.visible, [withOwner(correction, "direction")])
  },
)
