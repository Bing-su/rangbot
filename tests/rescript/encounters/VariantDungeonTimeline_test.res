open TimelineFixture

@module("#src/content/encounters/06-ew/dungeons/aloalo-island/timeline.kdl?raw")
external aloalo: string = "default"
@module("#src/content/encounters/06-ew/dungeons/another-aloalo-island/timeline.kdl?raw")
external criterionAloalo: string = "default"
@module("#src/content/encounters/06-ew/dungeons/another-aloalo-island-savage/timeline.kdl?raw")
external savageAloalo: string = "default"
@module("#src/content/encounters/06-ew/dungeons/mount-rokkon/timeline.kdl?raw")
external rokkon: string = "default"
@module("#src/content/encounters/06-ew/dungeons/another-mount-rokkon/timeline.kdl?raw")
external criterionRokkon: string = "default"
@module("#src/content/encounters/06-ew/dungeons/another-mount-rokkon-savage/timeline.kdl?raw")
external savageRokkon: string = "default"
@module("#src/content/encounters/06-ew/dungeons/the-sildihn-subterrane/timeline.kdl?raw")
external subterrane: string = "default"
@module("#src/content/encounters/06-ew/dungeons/another-sildihn-subterrane/timeline.kdl?raw")
external criterionSubterrane: string = "default"
@module("#src/content/encounters/06-ew/dungeons/another-sildihn-subterrane-savage/timeline.kdl?raw")
external savageSubterrane: string = "default"
@module("$project/tests/fixtures/cactbot/another_sildihn_subterrane.txt?raw")
external criterionSource: string = "default"
@module("$project/tests/fixtures/cactbot/another_sildihn_subterrane-savage.txt?raw")
external savageSource: string = "default"

let unstarted = authored =>
  TimelineRuntime.create(TimelineDocument.read(Text(authored)), None, None)
let next = (frame, horizon, budget) => forecastRows(frame, horizon, budget)->Array.get(0)
let nextMatches = (frame, horizon, budget, expected) =>
  next(frame, horizon, budget)->Vitest.expect->Vitest.matches(expected)
let atPosition = (frame, index, expected) =>
  forecastRows(frame, 20000.0, 20.0)->Array.get(index)->Vitest.expect->Vitest.matches(expected)
let expected = (id, remainingMs) => {"eventId": id, "remainingMs": remainingMs}

module Aloalo = {
  [
    ("1146", "ketuduke/opening/tidal-roar-enrage-13418", 341800.0),
    ("1147", "lala/opening/inferno-theorem-enrage-23299", 329900.0),
    ("1148", "statice/opening/aero-iv-enrage-33488", 348800.0),
  ]->Array.forEach(((arena, id, delay)) =>
    Vitest.verify("forecasts Savage enrage without an unverified sync for " ++ arena, () => {
      let frame = seal(unstarted(savageAloalo), 1000.0, arena)
      forecastRows(frame, 360000.0, 200.0)
      ->Array.last
      ->Vitest.expect
      ->Vitest.matches(expected(id, delay))
    })
  )

  type route = {id: string, name: string, first: string, deadline: float}
  let routes: array<route> = [
    {id: "8B8C", name: "sunny", first: "arcane-armaments-12576", deadline: 235300.0},
    {id: "8B90", name: "rainy", first: "arcane-armaments-16576", deadline: 233100.0},
  ]
  routes->Array.forEach(({id, name, first, deadline}) =>
    Vitest.verify(
      "Aloalo Island selects Quaqua's " ++ name ++ " route and repeats without Made Magic",
      () => {
        let initial = seal(unstarted(aloalo), 0.0, "1128")
        equal(project(advance(initial, 45000.0), 20000.0, 20.0).alternatives->Array.length, 2)
        let chosen = cast(initial, 52600.0, "Quaqua", id)
        let prefix = "quaqua-left/opening/route/" ++ name
        equal(chosen.phaseId, Some(prefix))
        atPosition(chosen, 0, expected(prefix ++ "/" ++ first, 5000.0))
        let continued = advance(chosen, deadline)
        equal(continued.phaseId, Some("quaqua-left/quaqua-left-" ++ name ++ "-loop"))
        atPosition(continued, 1, {"remainingMs": 10100})
      },
    )
  )
  Vitest.verify(
    "Aloalo Island uses Ketuduke's branch clock and converges on the common rotation",
    () => {
      let chosen = cast(seal(unstarted(aloalo), 0.0, "112B"), 137000.0, "Ketuduke", "8D11")
      equal(chosen.phaseId, Some("ketuduke/opening/route/path-two"))
      atPosition(
        chosen,
        0,
        expected("ketuduke/opening/route/path-two/tidal-wave-cast-23392", 2200.0),
      )
      let continued = advance(chosen, 208200.0)
      equal(continued.phaseId, Some("ketuduke/ketuduke-loop"))
      atPosition(continued, 1, expected("ketuduke/ketuduke-loop/bubble-net-28100", 10000.0))
      equal(forecastRows(wipeArena(continued, 208201.0), 20000.0, 20.0), [])
    },
  )
  [("normal", criterionAloalo), ("savage", savageAloalo)]->Array.forEach(((name, authored)) =>
    Vitest.verify(
      "Another Aloalo Island " ++ name ++ " forecasts each boss from its own seal",
      () => {
        let first = seal(unstarted(authored), 1000.0, "1146")
        nextMatches(first, 20000.0, 10.0, expected("ketuduke/opening/tidal-roar-10152", 15200.0))
        let lala = seal(first, 30000.0, "1147")
        nextMatches(lala, 20000.0, 10.0, expected("lala/opening/inferno-theorem-20111", 11100.0))
        let statice = seal(lala, 60000.0, "1148")
        nextMatches(statice, 20000.0, 10.0, expected("statice/opening/aero-iv-30138", 13800.0))
        equal(next(wipeArena(statice, 61000.0), 20000.0, 10.0), None)
      },
    )
  )
}

module Rokkon = {
  type mode = {name: string, authored: string, enkyo: string, kenki: string}
  let modes: array<mode> = [
    {name: "normal", authored: criterionRokkon, enkyo: "841A", kenki: "85E0"},
    {name: "savage", authored: savageRokkon, enkyo: "8441", kenki: "860C"},
  ]
  modes->Array.forEach(({name, authored, enkyo, kenki}) => {
    let checkNext = (frame, id, delay) => nextMatches(frame, 20000.0, 10.0, expected(id, delay))
    let enkyoId = "shishio/opening/enkyo-10120"
    let unenlightenmentId = "gorai/opening/unenlightenment-20143"
    let kenkiId = "moko/opening/kenki-release-30164"
    Vitest.verify(
      "Another Mount Rokkon " ++ name ++ " anchors each boss at its own seal and resets on 7DE",
      () => {
        let first = seal(unstarted(authored), 1000.0, "10F8")
        checkNext(first, enkyoId, 12000.0)
        let shishio = cast(first, 7000.0, "Shishio", enkyo)
        checkNext(shishio, enkyoId, 5000.0)
        let gorai = seal(shishio, 50000.0, "10F9")
        checkNext(gorai, unenlightenmentId, 14300.0)
        let moko = seal(gorai, 100000.0, "10FA")
        checkNext(moko, kenkiId, 16400.0)
        equal(next(wipeArena(moko, 110000.0), 20000.0, 10.0), None)
      },
    )
    Vitest.verify(
      "Another Mount Rokkon " ++ name ++ " recovers each opening cast without a seal",
      () => {
        let shishio = cast(unstarted(authored), 8000.0, "Shishio", enkyo)
        let gorai = cast(shishio, 409300.0, "Gorai the Uncaged", "8534")
        let moko = cast(gorai, 811400.0, "Moko the Restless", kenki)
        checkNext(shishio, enkyoId, 5000.0)
        checkNext(gorai, unenlightenmentId, 5000.0)
        checkNext(moko, kenkiId, 5000.0)
      },
    )
  })
  Vitest.verify(
    "Mount Rokkon selects Gorai's oni branch and converges with or without the effect",
    () => {
      let boss = "Gorai the Uncaged"
      let oni = cast(seal(unstarted(rokkon), 0.0, "10E0"), 114300.0, boss, "84ED")
      equal(oni.phaseId, Some("gorai/opening/route/oni"))
      atPosition(oni, 0, expected("gorai/opening/route/oni/pure-shock-52168", 2500.0))
      equal(advance(oni, 167699.0).phaseId, Some("gorai/opening/route/oni"))
      [advance(oni, 167700.0), ability(oni, 165000.0, boss, "84DF")]->Array.forEach(frame => {
        equal(frame.phaseId, Some("gorai/reincarnation"))
        atPosition(frame, 1, expected("gorai/reincarnation/malformed-prayer-55740", 6300.0))
      })
    },
  )
  Vitest.verify("Mount Rokkon waits for Silent Whistle to repeat the middle shafts", () => {
    let boss = "Yozakura the Fleeting"
    let shafts = cast(seal(unstarted(rokkon), 0.0, "10DD"), 15700.0, boss, "8369")
    equal(shafts.phaseId, Some("yozakura-middle/opening/route/shafts"))
    atPosition(shafts, 0, {"remainingMs": 5000})
    equal(forecastRows(advance(shafts, 190901.0), 20000.0, 20.0), [])
    let repeated = ability(shafts, 190900.0, boss, "839B")
    equal(repeated.phaseId, Some("yozakura-middle/repeat-shafts"))
    atPosition(repeated, 1, expected("yozakura-middle/repeat-shafts/donden-gaeshi-43732", 10100.0))
    equal(forecastRows(wipeArena(repeated, 191000.0), 20000.0, 20.0), [])
  })
  Vitest.verify(
    "Mount Rokkon corrects the Feral Thrall cast before choosing from its effect",
    () => {
      let boss = "Feral Thrall"
      let tell = cast(seal(unstarted(rokkon), 0.0, "10E1"), 106000.0, boss, "83EE")
      equal(tell.phaseId, Some("shishio/opening"))
      let chosen = ability(tell, 112000.0, boss, "83EE")
      equal(chosen.phaseId, Some("shishio/opening/route/feral"))
      atPosition(chosen, 1, expected("shishio/opening/route/feral/vasoconstrictor-1-72120", 2000.0))
    },
  )
}

module Subterrane = {
  type mode = {
    name: string,
    authored: string,
    source: string,
    suds: string,
    flash: string,
    show: string,
  }
  let modes: array<mode> = [
    {
      name: "normal",
      authored: criterionSubterrane,
      source: criterionSource,
      suds: "7759",
      flash: "7671",
      show: "74AF",
    },
    {
      name: "savage",
      authored: savageSubterrane,
      source: savageSource,
      suds: "777C",
      flash: "77B3",
      show: "76C5",
    },
  ]
  let sudsId = "silkie/main/fizzling-suds-149"
  let flashId = "gladiator/main/flash-of-steel-10115"
  let showId = "zeless-gah/main/show-of-strength-20115"
  modes->Array.forEach(({name, authored, source, suds, flash, show}) => {
    let fixture = load("another_sildihn_subterrane", authored, source)
    Vitest.verify(
      "Another Sil'dihn Subterrane " ++ name ++ " matches each boss schedule on its own clock",
      () => {
        requireSource(fixture)
        let phases = phases(fixture)
        equal(phases->Array.length, 3)
        phases->Array.forEachWithIndex(
          (phase, index) => {
            let origin = Int.toFloat(index) *. 1000000.0
            let rows =
              fixture.rows->Array.filter(row => row.atMs > origin && row.atMs < origin +. 1000000.0)
            Source.scheduleMatches(rows, Source.phaseBody(phase), origin)
          },
        )
      },
    )
    Vitest.verify(
      "Another Sil'dihn Subterrane " ++ name ++ " starts and resets boss clocks on system messages",
      () => {
        let checkNext = (frame, id, delay) => nextMatches(frame, 30000.0, 8.0, expected(id, delay))
        let openArena = system(idle(fixture), 1000.0, "7DD", [("param1", "1087")])
        checkNext(openArena, sudsId, 14900.0)
        let gladiator = seal(openArena, 380000.0, "1088")
        checkNext(gladiator, flashId, 11500.0)
        let zeless = seal(gladiator, 780000.0, "1089")
        checkNext(zeless, showId, 11500.0)
        let wiped = wipeArena(zeless, 800000.0)
        equal(forecastRows(wiped, 30000.0, 8.0), [])
        checkNext(seal(wiped, 830000.0, "1089"), showId, 11500.0)
      },
    )
    Vitest.verify(
      "Another Sil'dihn Subterrane " ++ name ++ " recovers each opening cast without a seal",
      () => {
        let checkNext = (frame, id, delay) => nextMatches(frame, 20000.0, 10.0, expected(id, delay))
        let silkie = cast(idle(fixture), 13200.0, "Silkie", suds)
        let gladiator = cast(silkie, 406800.0, "Gladiator of Sil'dih", flash)
        let zeless = cast(gladiator, 806800.0, "Shadowcaster Zeless Gah", show)
        checkNext(silkie, sudsId, 2700.0)
        checkNext(gladiator, flashId, 4700.0)
        checkNext(zeless, showId, 4700.0)
      },
    )
  })
}

module Geryon = {
  type route = {at: float, id: string, name: string, next: string}
  type fallback = {at: float, id: string, name: string, next: string, remainingMs: float}
  let boss = "Geryon the Steer"
  let left = "geryon-left/opening/route/"
  let leftRoutes: array<route> = [
    {at: 19700.0, id: "74C7", name: "pump", next: "exploding-catapult-12247"},
    {at: 14700.0, id: "74D2", name: "no-pump", next: "subterranean-shudder-20197"},
  ]
  let leftSeal = () => seal(unstarted(subterrane), 0.0, "1068")
  leftRoutes->Array.forEach(({at, id, name, next}) =>
    Vitest.verify(
      "Sil'dihn Subterrane selects the left-door " ++ name ++ " route on the observed cast",
      () => {
        let pending = leftSeal()
        equal(project(pending, 20000.0, 20.0).alternatives->Array.length, 2)
        let chosen = cast(pending, at, boss, id)
        equal(chosen.phaseId, Some(left ++ name))
        atPosition(chosen, 0, expected(left ++ name ++ "/" ++ next, 5000.0))
        equal(project(chosen, 20000.0, 20.0).alternatives->Array.length, 0)
      },
    )
  )
  let middle: array<fallback> = [
    {at: 76200.0, id: "74D9", name: "intake", next: "explosion-32806", remainingMs: 4400.0},
    {at: 78200.0, id: "74DA", name: "boulder", next: "explosion-40817", remainingMs: 3500.0},
  ]
  middle->Array.forEach(({at, id, name, next, remainingMs}) =>
    Vitest.verify(
      "Sil'dihn Subterrane recovers a missing middle-door MapEffect with " ++ name,
      () => {
        let chosen = ability(seal(unstarted(subterrane), 0.0, "1070"), at, boss, id)
        let phase = "geryon-middle/fallback-" ++ name
        equal(chosen.phaseId, Some(phase))
        atPosition(chosen, 1, expected(phase ++ "/" ++ next, remainingMs))
      },
    )
  )
  Vitest.verify("Sil'dihn Subterrane repeats only on the observed pump-route raidwide", () => {
    let chosen = cast(leftSeal(), 19700.0, boss, "74C7")
    let tail = advance(chosen, 330001.0)
    equal(tail.phaseId, Some(left ++ "pump"))
    atPosition(tail, 0, {"eventId": left ++ "pump/runaway-runoff-15411"})
    let repeated = ability(chosen, 330000.0, boss, "74D2")
    equal(repeated.phaseId, Some("geryon-left/repeat-pump"))
    atPosition(repeated, 1, expected("geryon-left/repeat-pump/runaway-runoff-14009", 11100.0))
  })
  let shadowcaster: array<route> = [
    {at: 19700.0, id: "74A2", name: "gale", next: "infern-gale-100237"},
    {at: 23800.0, id: "7491", name: "brand", next: "infern-brand-110278"},
    {at: 19700.0, id: "74A7", name: "well", next: "infern-well-120237"},
  ]
  shadowcaster->Array.forEach(({at, id, name, next}) =>
    Vitest.verify("Sil'dihn Subterrane selects Shadowcaster's " ++ name ++ " route", () => {
      let chosen = cast(seal(unstarted(subterrane), 0.0, "106E"), at, "Shadowcaster Zeless Gah", id)
      let phase = "zeless-gah/opening/route/" ++ name
      equal(chosen.phaseId, Some(phase))
      atPosition(chosen, 0, expected(phase ++ "/" ++ next, 4000.0))
      equal(forecastRows(wipeArena(chosen, 50000.0), 20000.0, 20.0), [])
    })
  )
}
