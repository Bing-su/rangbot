type scene =
  | @as("automatic") Automatic
  | @as("unselected") Unselected
  | @as("loop") Loop
  | @as("overlap") Overlap
  | @as("diagrams") Diagrams
  | @as("speech") Speech

let scenes = [Automatic, Unselected, Loop, Overlap, Diagrams, Speech]

let durationMs = 30_000.0

let checkpoint = scene =>
  switch scene {
  | Automatic => 0.0
  | Unselected => 9500.0
  | Loop => 3000.0
  | Overlap => 5000.0
  | Diagrams => 18_000.0
  | Speech => 2500.0
  }

type command = {at: float, text: string}

let commandsFor = scene => {
  let spokenPractice = switch scene {
  | Speech => [{at: 3000.0, text: "rangbot speech"}, {at: 3500.0, text: "rangbot audio"}]
  | _ => []
  }
  let route = switch scene {
  | Unselected => []
  | _ => [{at: 4500.0, text: "rangbot left"}, {at: 7000.0, text: "rangbot merge"}]
  }
  let diagrams = switch scene {
  | Diagrams => [
      {at: 18_000.0, text: "rangbot grid"},
      {at: 22_000.0, text: "rangbot sector"},
      {at: 26_000.0, text: "rangbot path"},
    ]
  | _ => []
  }
  [
    {at: 0.0, text: "rangbot start"},
    {at: 0.0, text: "rangbot overlay"},
    {at: 500.0, text: "rangbot audio"},
    {at: 2000.0, text: "rangbot sync"},
    ...spokenPractice,
    {at: 4500.0, text: "rangbot reaction"},
    ...route,
    {at: 10_000.0, text: "rangbot cycle"},
    {at: 14_000.0, text: "rangbot exit"},
    {at: 17_000.0, text: "rangbot complete"},
    ...diagrams,
    {at: durationMs, text: "rangbot finish"},
  ]
}

let createCursor = scene => {
  let commands = commandsFor(scene)
  let cursor = ref(0)
  elapsedMs => {
    let first = cursor.contents
    let rec consume = index =>
      switch commands->Array.get(index) {
      | Some(command) if command.at <= elapsedMs => consume(index + 1)
      | _ => index
      }
    let next = consume(first)
    cursor := next
    commands->Array.slice(~start=first, ~end=next)
  }
}
