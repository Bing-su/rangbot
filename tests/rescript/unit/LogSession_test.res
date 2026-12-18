open LogTest

@tag("kind")
type sessionInput =
  | @as("log") Log({elapsedMs: float, sequence: float, line: string})
  | @as("zoneSnapshot") Zone({elapsedMs: float, sequence: float, zoneId: string})
  | @as("reset") Reset({elapsedMs: float, sequence: float})
  | @as("sourceLost") SourceLost({elapsedMs: float, sequence: float})

let step = (session, input: sessionInput) => CombatSession.step(session, raw(input))
let log = (session, elapsedMs, sequence, line) => step(session, Log({elapsedMs, sequence, line}))
let zone = (session, elapsedMs, sequence, zoneId) =>
  step(session, Zone({elapsedMs, sequence, zoneId}))

module Party = {
  type example = {line: string, time: string}
  open Check

  let lines = (members, partyCount): array<example> => {
    let body = [Int.toString(partyCount)]->Array.concat(members)
    [
      {
        line: "11|2026-10-30T12:00:00+09:00|" ++ body->Array.join("|") ++ "|0123456789abcdef",
        time: "2026-10-30T12:00:00+09:00",
      },
      {line: "[12:00:00.000] PartyList 0B:" ++ body->Array.join(":"), time: "[12:00:00.000]"},
    ]
  }
  let actorNumbers = integer({"min": 1.0, "max": 4294967295.0})
  let members = length => Array.fromInitializer(~length, index => 0x10000001 + index)
  let actor = number => hex(Int.toFloat(number))
  let start = () => CombatSession.create(raw({"zoneId": "86"}), None)

  Vitest.verify("retains alliance IDs separately from party count in the session", () => {
    let names = members(24)->Array.map(number => actor(number)->String.toUpperCase)
    let others = names->Array.slice(~start=1)
    let source = lines(["ab"]->Array.concat(others), 8)->Array.getUnsafe(0)
    let entered = zone(start(), 0.0, 1.0, "86")
    let observed = log(entered, 1.0, 2.0, source.line)
    WorldState.queries(observed.world, 1.0, None).partyMembership()
    ->Vitest.expect
    ->Vitest.matches({"partyCount": 8, "members": ["000000AB"]->Array.concat(others)})
  })
  Vitest.verify("normalizes all distinct party members in both wire forms", () => {
    let cases = twoArguments(
      unique(actorNumbers, {"maxLength": 24}),
      integer({"min": 0.0, "max": 24.0}),
      (numbers, reported) => {
        let names = numbers->Array.map(hex)
        let partyCount = min(reported->Float.toInt, names->Array.length)
        lines(names, partyCount)->Array.forEach(
          ({line, time}) =>
            parse(line)
            ->Vitest.expect
            ->strictlyEqual(
              Events.Event({
                event: Party({
                  partyCount: Int.toFloat(partyCount),
                  members: names->Array.map(String.toUpperCase),
                  time,
                }),
              }),
            ),
        )
      },
    )
    verify(
      cases,
      {
        "numRuns": 100,
        "examples": [([], 0), ([0x10ff0001, 0x10ff0002], 2), (members(24), 8)],
      },
    )
  })
  Vitest.verify("rejects truncated member lists and case-insensitive duplicates", () => {
    let cases = property(unique(actorNumbers, {"minLength": 1, "maxLength": 24}), numbers => {
      let names = numbers->Array.map(hex)
      let count = names->Array.length
      let truncated = names->Array.slice(~start=0, ~end=-1)
      let duplicate =
        names->Array.concat(names->Array.slice(~start=0, ~end=1)->Array.map(String.toUpperCase))
      lines(truncated, count)->Array.forEach(source => invalid(source.line))
      lines(duplicate, count)->Array.forEach(source => invalid(source.line))
    })
    verify(cases, {"numRuns": 100, "examples": [[[0x10ff0001]]]})
  })
  examples(
    "rejects duplicate actor IDs with different padding",
    lines(["ab", "000000AB"], 2),
    source => invalid(source.line),
  )
  Vitest.verify("rejects over 24 alliance members and an invalid network checksum", () => {
    lines(members(25)->Array.map(actor), 8)->Array.forEach(source => invalid(source.line))
    invalid("11|2026-10-30T12:00:00+09:00|1|10FF0001|bad")
  })
  Vitest.verify("keeps party membership only while its source and territory are known", () => {
    let beforeZone = log(start(), 0.0, 1.0, "[12:00:00.000] PartyList 0B:1:10000001")
    let territory = "[12:00:00.000] Territory 01:86:Example"
    let entered = log(beforeZone, 1.0, 2.0, territory)
    let party = log(entered, 2.0, 3.0, "[12:00:00.000] PartyList 0B:1:10000001")
    let reentered = log(party, 3.0, 4.0, territory)
    let reset = step(party, Reset({elapsedMs: 3.0, sequence: 4.0}))
    let empty = log(reset, 4.0, 5.0, "[12:00:00.000] PartyList 0B:0")
    let identified = log(party, 3.0, 4.0, "[12:00:00.000] ChangePrimaryPlayer 02:10000001:Player")
    let loss = step(reset, SourceLost({elapsedMs: 4.0, sequence: 5.0}))
    equal(WorldState.queries(beforeZone.world, 0.0, None).partyMembership(), None)
    let expected: WorldState.partyList = {
      elapsedMs: 2.0,
      members: ["10000001"],
      partyCount: 1.0,
      sequence: 3.0,
    }
    equal(party.world.partyList, Some(expected))
    equal(frozen(party.world.partyList->Option.map(item => item.members)), true)
    equal(reentered.world.partyList->Option.map(item => item.members), None)
    equal(reset.world.partyList === party.world.partyList, true)
    equal(identified.world.partyList === party.world.partyList, true)
    let emptyMembership: WorldState.partyList = {
      elapsedMs: 4.0,
      members: [],
      partyCount: 0.0,
      sequence: 5.0,
    }
    equal(WorldState.queries(empty.world, 4.0, None).partyMembership(), Some(emptyMembership))
    equal(loss.world.partyList->Option.map(item => item.members), None)
  })
}

module HeadMarkers = {
  type world = {player: {id: option<string>}}
  type event = {target: string, targetId: string}
  type context = {event: event, world: world}
  type markerKind = | @as("headMarker") HeadMarker
  type scope = | @as("encounter") Encounter
  type markerMatch = {markerId: string}
  type alert = {messageKey: string, durationMs?: float}
  type resolution = {target: string}
  type rule = {
    id: string,
    scope: scope,
    eventKind: markerKind,
    match: markerMatch,
    condition: context => bool,
    alert: alert,
    resolve?: context => resolution,
  }
  external trigger: rule => EncounterCompiler.trigger = "%identity"

  let time = "2026-10-30T12:00:00.0000000+09:00"
  let checksum = "0123456789abcdef"
  let zoneLine = "01|" ++ time ++ "|353|Example|" ++ checksum
  let player = "02|" ++ time ++ "|100000A1|Player|" ++ checksum
  let marker = target =>
    "27|" ++ time ++ "|" ++ target ++ "|Player|0000|0000|00a9|0000|0000|0000|" ++ checksum
  let self = ({event, world}: context) =>
    ActorIdentity.sameActor(Some(event.targetId), world.player.id)
  let encounter = triggers => {
    let catalog = "[messages]\nspread=\"Spread\"\nself=\"Self\"\nother=\"Other\""
    let registration = EncounterCompiler.compileEncounter(
      {id: "markers", zoneId: One("353"), triggers},
      Some("timeline 2 \"Markers\" { start \"StartsUsing\" id=\"ABCD\";}"),
      {en: catalog, ko: catalog},
    )
    raw(registration.encounter)
  }
  let spread = encounter([
    trigger({
      id: "spread",
      scope: Encounter,
      eventKind: HeadMarker,
      match: {markerId: "00a9"},
      condition: self,
      alert: {durationMs: 1500.0, messageKey: "spread"},
    }),
  ])
  let enter = () => log(CombatSession.create(spread, None), 0.0, 1.0, zoneLine)

  Vitest.verify(
    "distinguishes an unknown marker target from self and retains a supplied ID",
    () => {
      let rules = ["self", "other"]->Array.map(messageKey =>
        trigger({
          id: messageKey,
          scope: Encounter,
          eventKind: HeadMarker,
          match: {markerId: "00A9"},
          condition: context => self(context) == (messageKey == "self"),
          alert: {messageKey: messageKey},
          resolve: ({event}) => {target: event.target == "" ? event.targetId : event.target},
        })
      )
      let initial = zone(CombatSession.create(encounter(rules), None), 0.0, 1.0, "353")
      let marked = log(
        initial,
        1.0,
        2.0,
        "27|" ++ time ++ "|10000002||0000|0000|00A9|0000|0000|0000|" ++ checksum,
      )
      marked.alerts
      ->Vitest.expect
      ->Vitest.matches([
        {"dueMs": 1, "instruction": None, "messageKey": "other", "values": {"target": "10000002"}},
      ])
    },
  )
  Vitest.verify("treats a null marker target as missing identity", () => {
    let identified = log(enter(), 1.0, 2.0, player)
    let missing = log(identified, 2.0, 3.0, "02|" ++ time ++ "|E0000000||" ++ checksum)
    let target = log(missing, 3.0, 4.0, marker("E0000000"))
    equal(missing.playerId, None)
    equal(missing.cleared, true)
    equal(target.alerts, [])
  })
  Vitest.verify("requires a known player and matches markers by actor identity", () => {
    let unknown = log(enter(), 1.0, 2.0, marker("100000a1"))
    let identified = log(unknown, 2.0, 3.0, player)
    let other = log(identified, 3.0, 4.0, marker("10000002"))
    let own = log(other, 4.0, 5.0, marker("100000a1"))
    let shown = log(
      own,
      5.0,
      6.0,
      "[12:00:00.000] TargetIcon 1B:100000a1:Player:0000:0000:00a9:0000:0000:0000",
    )
    equal(unknown.alerts, [])
    equal(other.alerts, [])
    own.alerts
    ->Vitest.expect
    ->Vitest.matches([{"dueMs": 4, "durationMs": 1500, "messageKey": "spread"}])
    shown.alerts
    ->Vitest.expect
    ->Vitest.matches([{"dueMs": 5, "durationMs": 1500, "messageKey": "spread"}])
  })
  Vitest.verify("forgets local marker identity on source loss and zone change", () => {
    let identified = log(enter(), 1.0, 2.0, player)
    let lost = step(identified, SourceLost({elapsedMs: 2.0, sequence: 3.0}))
    let reentered = log(lost, 3.0, 4.0, zoneLine)
    let unknown = log(reentered, 4.0, 5.0, marker("100000a1"))
    equal(lost.playerId, None)
    equal(unknown.alerts, [])
    equal(log(identified, 2.0, 3.0, "01|" ++ time ++ "|123|Other|" ++ checksum).playerId, None)
  })
}
