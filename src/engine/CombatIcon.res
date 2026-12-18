type id =
  | @as("ui.clock") Clock
  | @as("ui.timer") Timer
  | @as("status.info") Info
  | @as("status.warning") Warning
  | @as("mechanic.spread") Spread
  | @as("mechanic.stack") Stack
  | @as("mechanic.tankbuster") Tankbuster
  | @as("mechanic.raidwide") Raidwide
  | @as("mechanic.move") Move
  | @as("structure.choice") Choice
  | @as("structure.selected") Selected
  | @as("structure.merge") Merge
  | @as("structure.loop") Loop

let ids: array<id> = [
  Clock,
  Timer,
  Info,
  Warning,
  Spread,
  Stack,
  Tankbuster,
  Raidwide,
  Move,
  Choice,
  Selected,
  Merge,
  Loop,
]

external key: id => string = "%identity"

let iconSchema = ZodSchema.enumeration(ids)
