open ZodSchema

type motion = | @as("none") Off | @as("reduced") Reduced | @as("brief") Brief | @as("smooth") Smooth
type decimals = | @as("always") Always | @as("imminent") Imminent

type options = {
  fps: int,
  motion: motion,
  history: int,
  progressSeconds: int,
  structure: bool,
  decimals: decimals,
}

type choices = {
  fps: array<int>,
  motion: array<motion>,
  history: array<int>,
  progressSeconds: array<int>,
  decimals: array<decimals>,
}
let choices = {
  fps: [30, 60],
  motion: [Off, Reduced, Brief, Smooth],
  history: [0, 1, 2],
  progressSeconds: [10, 15, 20],
  decimals: [Always, Imminent],
}
let defaults = {
  fps: 60,
  motion: Smooth,
  history: 1,
  progressSeconds: 15,
  structure: true,
  decimals: Imminent,
}
let schema = strict({
  "fps": literals(choices.fps)->default(defaults.fps),
  "motion": enumeration(choices.motion)->default(defaults.motion),
  "history": literals(choices.history)->default(defaults.history),
  "progressSeconds": literals(choices.progressSeconds)->default(defaults.progressSeconds),
  "structure": boolean()->default(defaults.structure),
  "decimals": enumeration(choices.decimals)->default(defaults.decimals),
})

type policy = {schema: t<options>, defaults: options, choices: choices, historyMs: float}
let timelineOptions: policy = {schema, defaults, choices, historyMs: TimelineCompletions.historyMs}
