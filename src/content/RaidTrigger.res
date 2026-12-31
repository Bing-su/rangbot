// Use only the fields needed by cast callouts. The registration site checks
// the generated declarations against the full encounter authoring contract.
type role = | @as("tank") Tank | @as("healer") Healer | @as("dps") Dps

type severity = RuleTask.severity = | @as("info") Info | @as("alert") Alert | @as("alarm") Alarm

type calloutOptions = {severity: severity}

type cast = {sourceId: string, castTimeMs: float}

type context<'world> = {event: cast, world: 'world}

type eventKind = StartsUsing

type castMatch = {abilityId: string, source: string}

type diagnostic = | @as("insufficientEvidence") InsufficientEvidence

type decision<'alert> = {alerts?: array<'alert>, diagnostic?: diagnostic}

type trigger<'world, 'alert> = {
  id: string,
  eventKind: eventKind,
  match: castMatch,
  suppressMs?: float,
  delayMs: context<'world> => float,
  postRun: context<'world> => decision<'alert>,
}

type timing = After(float) | CastEnd
type guidance<'alert> = Show('alert) | Silent | MissingEvidence

let onCast = (~id, ~abilityId, ~source, ~suppressMs=?, ~timing, decide) => {
  id,
  eventKind: StartsUsing,
  match: {abilityId, source},
  ?suppressMs,
  delayMs: context =>
    switch timing {
    | After(ms) => ms
    | CastEnd => context.event.castTimeMs
    },
  postRun: context =>
    switch decide(context) {
    | Show(alert) => {alerts: [alert]}
    | Silent => {}
    | MissingEvidence => {diagnostic: InsufficientEvidence}
    },
}
