open TimelineFixture

@module("#src/content/encounters/06-ew/ultimates/dragonsongs-reprise/timeline.kdl?raw")
external authored: string = "default"
@module("$project/tests/fixtures/cactbot/dragonsongs_reprise_ultimate.txt?raw")
external source: string = "default"

let fixture = load("dragonsongs_reprise_ultimate", authored, source)
let sections = [
  section("door/main", 0.0, 500000.0),
  section("prison/main", 500000.0, 541500.0),
  section("thordan/main", 541500.0, 993100.0),
  section("nidhogg/main", 993100.0, 1500000.0),
  section("eyes/main", 1500000.0, 2000000.0),
  section("rescue/main", 2000000.0, 2055900.0),
  section("thordan-return/main", 2980800.0, 3500000.0),
  section("dragons/main", 3500000.0, 3809500.0),
  section("resentment/main", 3809500.0, 4000000.0),
  section("dragon-king/main", 4000000.0, 4251800.0),
]
Vitest.verify("retains each Dragonsong schedule on its own phase clock", () => {
  requireSource(fixture)
  let events = withoutJump(fixture.rows)
  sections->Array.forEach(section =>
    schedule(fixture, section.id, section.origin, rowsIn(events, section.origin, section.end))
  )
})

let prison = checkpoint => {
  let initial = idle(fixture)
  let door = checkpoint ? initial : cast(initial, 6000.0, "Ser Adelphel", "62D4")
  equal(door.phaseId, checkpoint ? None : Some("door/main"))
  let prison = ability(door, 100000.0, "Ser Grinnaux", "62E1")
  equal(prison.phaseId, Some("prison/main"))
  prison
}
let thordan = frame => cast(frame, 150000.0, "King Thordan", "63C8")
[false, true]->Array.forEach(checkpoint =>
  Vitest.verify(
    "enters the first Planar Prison after door or checkpoint, checkpoint=" ++
    Bool.toString(checkpoint),
    () => {
      let next = prison(checkpoint)->thordan
      equal(next.phaseId, Some("thordan/main"))
      predicted(
        forecastRows(next, 10000.0, 15.0),
        "thordan/main/ascalon-s-mercy-concealed-5530",
        3000.0,
      )
    },
  )
)
Vitest.verify("branches on a failed second rescue and clears the alternate forecast", () => {
  let eyes =
    prison(false)
    ->thordan
    ->ability(290000.0, "Nidhogg", "6708")
    ->ability(410000.0, "Right Eye", "717A")
  equal(eyes.phaseId, Some("eyes/main"))
  let rescue = ability(eyes, 510000.0, "Ser Grinnaux", "62E1")
  equal(rescue.phaseId, Some("rescue/main"))
  equal(cast(rescue, 560000.0, "King Thordan", "63C8").phaseId, Some("thordan/main"))
  equal(ability(rescue, 552000.0, "Haurchefant", "6317").phaseId, Some("thordan-return/main"))
})
Vitest.verify("repeats the final Morn Afah sequence only after its second cast", () => {
  let first =
    idle(fixture)
    ->ability(1000.0, "Nidhogg", "71E4")
    ->ability(249700.0, "Dragon-king Thordan", "6E2F")
  equal(first.phaseId, Some("dragon-king/main"))
  let enrage = ability(first, 252800.0, "Dragon-king Thordan", "6E2F")
  equal(enrage.phaseId, Some("enrage/main"))
  equal(
    forecastRows(enrage, 7000.0, 15.0)->Array.map(row => row.remainingMs),
    [800.0, 3900.0, 7000.0],
  )
})
