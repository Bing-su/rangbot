let query = BrowserFixture.query()
let alternatives = switch BrowserFixture.get(query, "branches") {
| Some("three") =>
  ["Ice", "Fire", "Thunder"]->Array.map((label): TimelineLayout.alternative => {
    label,
    entries: [{label, remaining: "+4.0"}],
  })
| _ => []
}
let entries: array<TimelineLayout.entry> = [
  {label: "Repeated attack", remaining: "10"},
  {label: "Repeated attack", remaining: "20"},
]
BrowserFixture.mount(
  <TimelineList alternatives entries label="Timeline" selectionLabel="After choice" />,
)
