open TimelineScenario

let source = `timeline 2 "Repeated mechanic" {
    start Ability id=START
    phase fight {
        step cycle {
            enter Ability id=START
            enter Ability id=NEXT from="fight/cycle" at=10 before=3 after=3
            after 10 from="fight/cycle"
            event opening 0 name=Opening
            event ending 9 name=Ending
        }
    }
}`

let document = read(source)
let start = () => begin(document)
let verify = Vitest.verify
verify("closes the old execution on an early entry and ignores duplicate observations", () => {
  let early = start()->hit(8000.0, "NEXT")
  equal(clockOrigin(early), Some(8000.0))
  equal(cues(early), ["fight/cycle/opening"])
  let duplicate = hit(early, 8100.0, "NEXT")
  equal(duplicate.serial, early.serial)
  equal(duplicate.cues, [])
  let repeated = hit(duplicate, 8200.0, "START")
  equal(repeated.serial, early.serial)
  equal(repeated->tick(9000.0)->cues, [])
})
verify("corrects the scheduled execution once without repeating its opening cue", () => {
  let timed = start()->tick(10000.0)
  let delayed = hit(timed, 11000.0, "NEXT")
  equal(clockOrigin(delayed), Some(11000.0))
  equal(delayed.serial, timed.serial)
  equal(delayed.cues, [])
  let duplicate = hit(delayed, 11100.0, "NEXT")
  equal(clockOrigin(duplicate), Some(11000.0))
  equal(duplicate.serial, timed.serial)
})
verify("projects and executes positive-time repeats with distinct occurrences", () => {
  let opening = start()
  let projected = project(opening, 35000.0, 100)
  equal(projected.truncated, false)
  equal(
    projected.rows
    ->Array.filter(row => row.eventId->String.endsWith("/opening"))
    ->Array.map(row => row.remainingMs),
    [0.0, 10000.0, 20000.0, 30000.0],
  )
  equal(
    projected.rows->Array.map(row => row.occurrenceId)->Set.fromArray->Set.size,
    projected.rows->Array.length,
  )
  equal(opening.serial, 1)
  equal(tick(opening, 35000.0).serial, 4)
  equal(project(reset(opening, 1000.0), 35000.0, 100).rows, [])
})
verify("rejects self entry windows that include the new origin or overlap late correction", () => {
  rejects(() => source->String.replace("before=3", "before=10")->read, Message("strictly after"))
  rejects(() => source->String.replace("after=3", "after=8")->read, Message("overlaps"))
  rejects(
    () => source->String.replace(" at=10 before=3 after=3", "")->read,
    Message("strictly after"),
  )
})

let readWithCheckpoint = (offset, entry) =>
  source
  ->String.replace(
    "at=10 before=3 after=3",
    "at=10 before=1 after=1 resume-at=" ++ Int.toString(offset),
  )
  ->String.replace("after 10 from=", entry ++ "\n            after 10 from=")
  ->read
let paddedReentry = (selector, ~checkpointId="A123") =>
  `timeline 2 "Recovery" {
    phase fight {
      step cycle {
        enter Ability id="${checkpointId}" resume-at=10
        enter Ability from="fight/cycle" at=10 before=1 after=1 ${selector}
        event checkpoint 10 name=Checkpoint
      }
    }
  }`
let overlap = Message("checkpoint overlaps a matching reentry window")
[
  `id="0000A123"`,
  `{ regex id "0000A123"; }`,
  `{ regex id "B123|0000A123"; }`,
  `{ regex id "(?:B123|0000A12[3-5])"; }`,
  `{ regex id "0{4}A[0-9]{3}"; }`,
]->Array.forEach(selector =>
  verify("rejects a checkpoint overlapping a padded ability reentry " ++ selector, () =>
    rejects(() => read(paddedReentry(selector)), overlap)
  )
)
let regex = pattern => `{ regex id "${pattern}"; }`
[("a123", "a123"), ("ABCD", "0000aBcD")]->Array.forEach(((checkpointId, pattern)) =>
  verify("rejects a reentry regex that overlaps a portable spelling of " ++ checkpointId, () =>
    rejects(() => read(paddedReentry(regex(pattern), ~checkpointId)), overlap)
  )
)
[
  "(?:B123|0000C123)",
  "B123|0000C123",
  "B[0-9]{3}",
  "^(?:B[0-9]{3}|C123)$",
]->Array.forEach(pattern =>
  verify(
    "accepts a checkpoint when the reentry pattern " ++ pattern ++ " cannot match its padded ID",
    () => compiles(() => read(paddedReentry(regex(pattern)))),
  )
)
[`from="fight/opening"`, ""]->Array.forEach(guard =>
  verify(
    "rejects a checkpoint reached with " ++ guard ++ " when it arms a matching self entry",
    () => {
      let recovery = `timeline 2 "Recovery" {
      start Ability id=START
      phase fight {
        step opening { enter Ability id=START; }
        step cycle {
          enter Ability id=NEXT ${guard} resume-at=10
          enter Ability id=NEXT from="fight/cycle" at=10 before=1 after=1
          event checkpoint 10 name=Checkpoint
        }
      }
    }`
      rejects(() => read(recovery), overlap)
    },
  )
)
[(10, ""), (5, `enter Ability id=NEXT from="fight/cycle" at=5 before=0 after=1`)]->Array.forEach(((
  offset,
  entry,
)) =>
  verify(
    "rejects a self entry at checkpoint " ++
    Int.toString(offset) ++
    " inside a matching window (" ++
    entry ++ ")",
    () => rejects(() => readWithCheckpoint(offset, entry), overlap),
  )
)
["", `enter Ability id=OTHER from="fight/cycle" at=5 before=0 after=1`]->Array.forEach(entry =>
  verify("accepts a self entry checkpoint outside matching windows (" ++ entry ++ ")", () =>
    compiles(() => readWithCheckpoint(5, entry))
  )
)
let withEarlyEntry = (model, entry) =>
  model->String.replace("after 10 from=", entry ++ "\n            after 10 from=")
let readWithEarlyEntry = signal => {
  let index = signal->String.indexOf(" {")
  let (head, body) =
    index == -1
      ? (signal, "")
      : (signal->String.slice(~start=0, ~end=index), signal->String.slice(~start=index))
  let entry = `enter ${head} from="fight/cycle" at=1 before=0.5 after=0.5${body}`
  source->withEarlyEntry(entry)->read
}
[
  `Ability id="OTHER"`,
  `StartsUsing id="NEXT"`,
  `Ability { field id "OTHER" "ELSE"; }`,
  `Ability { regex id "OTHER.*"; }`,
]->Array.forEach(signal =>
  verify("allows overlapping repeat windows for disjoint signals: " ++ signal, () =>
    compiles(() => readWithEarlyEntry(signal))
  )
)
[
  `Ability id="NEXT"`,
  `Ability { field id "OTHER" "NEXT"; }`,
  `Ability { regex id "next" ignore-case=#true; }`,
  "Ability",
]->Array.forEach(signal =>
  verify("rejects overlapping repeat windows for compatible signals: " ++ signal, () =>
    rejects(() => readWithEarlyEntry(signal), Message("overlaps"))
  )
)
verify("separates an early repeat from a different signal's late correction", () => {
  let distinct =
    source
    ->withEarlyEntry(`enter Ability id=OTHER from="fight/cycle" at=1 before=0.5 after=0.5`)
    ->read
  let initial = begin(distinct)
  let early = hit(initial, 1000.0, "OTHER")
  equal(clockOrigin(early), Some(1000.0))
  equal(early.serial, initial.serial + 1)
  equal(hit(early, 1100.0, "OTHER").serial, early.serial)
  let timed = tick(initial, 10000.0)
  let late = hit(timed, 11000.0, "NEXT")
  equal(clockOrigin(late), Some(11000.0))
  equal(late.serial, timed.serial)
  equal(late.cues, [])
})
verify("keeps regex intersections conservative while using disjoint literal fields", () => {
  let regexSource =
    source
    ->String.replace("id=NEXT from=", "from=")
    ->String.replace("at=10 before=3 after=3", `at=10 before=3 after=3 { regex id "NEXT.*"; }`)
  let overlapping = `enter Ability from="fight/cycle" at=1 before=0.5 after=0.5 { regex id "NEXT[0-9]"; }`
  rejects(() => regexSource->withEarlyEntry(overlapping)->read, Message("overlaps"))
  let distinct =
    regexSource->String.replace(`regex id "NEXT.*";`, `regex id "NEXT.*"; field source "Boss";`)
  let clone = overlapping->String.replace("Ability from=", `Ability source="Clone" from=`)
  compiles(() => distinct->withEarlyEntry(clone)->read)
})
