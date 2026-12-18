open TimelineFixture

@module("$project/tests/fixtures/cactbot/the_final_verse_quantum.txt?raw")
external upstream: string = "default"
@module("#src/content/encounters/07-dt/deepdungeons/the-final-verse-quantum/timeline.kdl?raw")
external authored: string = "default"

type chapter = {
  name: string,
  origin: float,
  end: float,
  choice: string,
  routes: array<(string, float)>,
}
let document = load("the_final_verse_quantum", authored, upstream)
let rows = Source.parse({path: "the_final_verse_quantum.txt", source: upstream}).rows
let findPhase = phase(document, _)
let blade = first =>
  ["ball-first", "chains-first", "ball-second", "chains-second"]->Array.mapWithIndex((
    name,
    index,
  ) => (name, first +. Int.toFloat(index) *. 50000.0))
let drain = first => [("drain-dark", first), ("drain-light", first +. 50000.0)]
let chapters: array<chapter> = [
  {name: "opening", origin: 0.0, end: 56300.0, choice: "blade", routes: blade(100000.0)},
  {
    name: "spinelash-one",
    origin: 302200.0,
    end: 472800.0,
    choice: "blade",
    routes: blade(500000.0),
  },
  {
    name: "spinelash-two",
    origin: 702100.0,
    end: 768400.0,
    choice: "drain",
    routes: drain(800000.0),
  },
  {name: "drain-one", origin: 901100.0, end: 972000.0, choice: "blade", routes: blade(1050000.0)},
  {
    name: "spinelash-three",
    origin: 1252200.0,
    end: 1323700.0,
    choice: "drain",
    routes: drain(1350000.0),
  },
  {name: "drain-two", origin: 1451100.0, end: 1477200.0, choice: "blade", routes: blade(1550000.0)},
]

let ids = (signal: TimelineScopes.signal) =>
  signal.fields
  ->Dict.get("id")
  ->Option.map(condition =>
    switch condition {
    | Literal({values}) | Regex({values}) => values
    }
  )
let first = values => values->Option.flatMap(values => values->Array.get(0))
let authoredAnchor = (anchor: TimelineScopes.signal) => (
  first(ids(anchor)),
  anchor.atMs,
  Some(anchor.beforeMs),
  anchor.afterMs,
)
let sourceIds = (row: Source.sourceRow) =>
  row.signal->Option.flatMap(signal => signal.fields->Dict.get("id"))
let path = (chapter, choice, route) => chapter ++ "/main/" ++ choice ++ "/" ++ route

chapters->Array.forEach(({name, origin, end, choice, routes}) =>
  Vitest.verify("Quantum preserves the source timeline and branch selectors in " ++ name, () => {
    requireSource(document)
    let main = findPhase(name ++ "/main")
    let (_, firstRoute) = routes->Array.getUnsafe(0)
    let openingRows =
      document.rows->Array.filter(
        row => row.atMs > origin && row.atMs < firstRoute && row.atMs != end,
      )
    let body: Source.body = {
      events: main.events->Array.filter(event => event.visible),
      syncs: main.syncs,
    }
    Source.scheduleMatches(openingRows, body, origin)
    let actual = routes->Array.map(
      ((route, _)) =>
        switch findPhase(path(name, choice, route)).enter->Array.get(0) {
        | Some(anchor) => authoredAnchor(anchor)
        | None => (None, None, None, None)
        },
    )
    let expected =
      document.rows
      ->Array.filter(row => row.atMs == end)
      ->Array.map(
        row => (
          first(sourceIds(row)),
          Some(row.atMs -. origin),
          Some(row.beforeMs),
          Some(row.afterMs),
        ),
      )
    equal(actual, expected)
  })
)

let destinations = [
  ("spinelash-1", "spinelash-one"),
  ("spinelash-2", "spinelash-two"),
  ("spinelash-3", "spinelash-three"),
  ("after-drain-1", "drain-one"),
  ("after-drain-2", "drain-two"),
  ("enrage", "enrage"),
]
let handoff = (id, origin) => {
  let nextLabel = switch rows->Array.find(row => row.kind == "label" && row.atMs > origin) {
  | Some(label) => label
  | None => JsError.throwWithMessage("Missing route boundary " ++ id)
  }
  let route = document.rows->Array.filter(row => row.atMs > origin && row.atMs < nextLabel.atMs)
  switch route->Array.pop {
  | Some(last) =>
    switch last.jump {
    | Some({kind: "forcejump", target}) =>
      switch ZodSchema.safeParse(ZodSchema.text(), target).data {
      | Some(anchor) => (route, last, anchor)
      | None => JsError.throwWithMessage("Missing route handoff " ++ id)
      }
    | _ => JsError.throwWithMessage("Missing route handoff " ++ id)
    }
  | None => JsError.throwWithMessage("Missing route handoff " ++ id)
  }
}
let expectAfter = (phase: TimelineScopes.phase, from, at) =>
  equal(
    phase.after->Array.some(exit =>
      exit.from == from && exit.atMs == at && exit.joinedChoiceId->Option.isNone
    ),
    true,
  )

chapters->Array.forEach(({name, choice, routes}) =>
  routes->Array.forEach(((route, origin)) => {
    let id = path(name, choice, route)
    Vitest.verify(
      "Quantum preserves source rows and handoff timing for " ++ id,
      () => {
        let (rows, last, anchor) = handoff(id, origin)
        schedule(document, id, origin, rows->Array.concat([{...last, signal: None}]))
        let (_, chapter) = switch destinations->Array.find(
          ((label, _)) => anchor == label || anchor == label ++ "-late",
        ) {
        | Some(destination) => destination
        | None => JsError.throwWithMessage("Unknown destination " ++ anchor)
        }
        let suffix = anchor->String.endsWith("-late") ? "/main" : "/early"
        let landing = findPhase(chapter ++ suffix)
        expectAfter(landing, id, last.atMs -. origin)
        let jump = landing.enter->Array.find(signal => signal.from == Some(id))
        let actual = (
          jump->Option.flatMap(signal => signal.atMs),
          jump->Option.map(signal => signal.beforeMs),
          jump->Option.flatMap(signal => signal.afterMs),
          jump->Option.map(signal => signal.kind),
          jump->Option.flatMap(ids),
        )
        let expected = (
          Some(last.atMs -. origin),
          Some(last.beforeMs),
          Some(last.afterMs),
          last.signal->Option.map(signal => signal.kind),
          sourceIds(last),
        )
        equal(actual, expected)
      },
    )
  })
)

let label = name => rows->Array.find(row => row.kind == "label" && row.name == name)
destinations->Array.forEach(((name, chapter)) =>
  Vitest.verify("Quantum retains early and late offsets at " ++ name, () =>
    switch (label(name), label(name ++ "-late")) {
    | (Some(early), Some(late)) =>
      expectAfter(findPhase(chapter ++ "/main"), chapter ++ "/early", late.atMs -. early.atMs)
    | _ => JsError.throwWithMessage("Missing source variant " ++ name)
    }
  )
)

Vitest.verify("Quantum retains both enrage rows", () => {
  equal(findPhase("enrage/main").events->Array.length, 2)
  schedule(
    document,
    "enrage/main",
    1752200.0,
    document.rows->Array.filter(row => row.atMs > 1752200.0),
  )
})
