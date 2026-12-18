module Kdl = TimelineKdl
module Definition = TimelineScopes

let documentProperties = node => {
  let name = Kdl.name(node)
  Kdl.require(Kdl.uniqueProperties(node), "Duplicate property in " ++ name)
  Kdl.require(Kdl.plain(node), "Annotations are unsupported in " ++ name)
  node->Kdl.propertyPairs->Kdl.objectFromEntries
}

let readNode = (node, args, props) => {
  let args = Kdl.parse(args, Kdl.arguments(node))
  let props = Kdl.parse(props, documentProperties(node))
  (args, props)
}

let only = (node, allowed) =>
  node
  ->Kdl.children
  ->Array.forEach(child => {
    let name = Kdl.name(child)
    Kdl.require(allowed->Array.includes(name), "Unknown " ++ Kdl.name(node) ++ " child: " ++ name)
  })

let firstArgument = args => args->Array.getUnsafe(0)
let optionalText = Kdl.text->Kdl.optional
let optionalMs = Kdl.milliseconds->Kdl.optional
let nonnegativeOffset = Kdl.numberSchema()->Kdl.int->Kdl.nonnegative
let fromSources = Kdl.array(Kdl.text)->Kdl.nonempty
let sourceOffset = node =>
  Kdl.parse(
    nonnegativeOffset,
    TimelineExpansion.location(node)->Option.map(span => span.start.offset),
  )

type signalOptionsSchema = {@as("ignore-case") ignoreCase: Kdl.schema<option<bool>>}
type signalOptions = {@as("ignore-case") ignoreCase: option<bool>}
let regexOptions: Kdl.schema<signalOptions> = Kdl.strictObject(
  (
    {
      ignoreCase: Kdl.booleanSchema()->Kdl.optional,
    }: signalOptionsSchema
  ),
)

type literalSchema = {kind: Kdl.schema<string>, values: Kdl.schema<array<string>>}
type regexSchema = {
  kind: Kdl.schema<string>,
  values: Kdl.schema<array<string>>,
  ignoreCase: Kdl.schema<option<bool>>,
}
let values = Kdl.array(Kdl.textSchema())->Kdl.nonempty
let condition: Kdl.schema<Definition.condition> = Kdl.discriminatedUnion(
  "kind",
  [
    Kdl.strictObject(({kind: Kdl.literal("literal"), values}: literalSchema)),
    Kdl.strictObject(
      (
        {
          kind: Kdl.literal("regex"),
          values,
          ignoreCase: Kdl.booleanSchema()->Kdl.optional,
        }: regexSchema
      ),
    ),
  ],
)

type signalSchemaFields = {
  joinedChoiceId: Kdl.schema<option<string>>,
  afterMs: Kdl.schema<option<float>>,
  atMs: Kdl.schema<option<float>>,
  beforeMs: Kdl.schema<float>,
  fields: Kdl.schema<Definition.signalFields>,
  from: Kdl.schema<option<string>>,
  kind: Kdl.schema<string>,
  resumeAtMs: Kdl.schema<option<float>>,
}
let signalSchema: Kdl.schema<Definition.signal> = Kdl.strictObject(
  (
    {
      joinedChoiceId: optionalText,
      afterMs: optionalMs,
      atMs: optionalMs,
      beforeMs: Kdl.milliseconds,
      // Working in a map preserves keys such as __proto__ until validation finishes.
      fields: Kdl.map(Kdl.text, condition)->Kdl.transform(fields =>
        fields->Map.entries->Kdl.objectFromMap
      ),
      from: optionalText,
      kind: Kdl.text,
      resumeAtMs: optionalMs,
    }: signalSchemaFields
  ),
)

let reservedFields = Map.fromArray([
  ("boss-complete", ["from"]),
  ("enter", ["at", "before", "after", "from", "resume-at"]),
  ("merge-when", ["at", "before", "after"]),
  ("sync", ["before", "after"]),
  ("until", ["at", "before", "after"]),
  ("when", ["at", "before", "after", "resume-at"]),
])
let fieldArgs = Kdl.tuplePair((Kdl.text, Kdl.textSchema()))->Kdl.rest(Kdl.textSchema())
let syncArgs = Kdl.tuplePair((Kdl.authoredTime, Kdl.text))

let signalFields = (node, props, reserved) => {
  let fields = Map.make()
  props
  ->Dict.toArray
  ->Array.forEach(((key, value)) => {
    if !(reserved->Array.includes(key)) {
      fields->Map.set(key, Definition.Literal({values: [Kdl.parse(Kdl.textSchema(), value)]}))
    }
  })
  only(node, Kdl.name(node) == "enter" ? ["field", "regex", "from"] : ["field", "regex"])
  Kdl.children(node)->Array.forEach(child => {
    let role = Kdl.name(child)
    if role != "from" {
      let args = Kdl.parse(fieldArgs, Kdl.arguments(child))
      let props = documentProperties(child)
      let ignoreCase = if role == "regex" {
        Kdl.parse(regexOptions, props).ignoreCase == Some(true)
      } else {
        Kdl.parse(Kdl.noProperties, props)->ignore
        false
      }
      Kdl.require(child->Kdl.children->Array.length == 0, "Signal fields cannot have children")
      let key = firstArgument(args)
      Kdl.require(!(fields->Map.has(key)), "Duplicate signal field: " ++ key)
      let values = args->Array.slice(~start=1)
      if role == "regex" {
        values->Array.forEach(value => {
          // Check the original before wrapping it, so unfinished syntax cannot consume the wrapper.
          RegExp.fromString(value)->ignore
          TimelineSignal.compileSignalPattern(value, ignoreCase)->ignore
        })
        fields->Map.set(
          key,
          ignoreCase
            ? Definition.Regex({values, ignoreCase: true})
            : Definition.Regex({values: values}),
        )
      } else {
        fields->Map.set(key, Definition.Literal({values: values}))
      }
    }
  })
  fields
}

type signalInput = {
  kind: string,
  atMs: option<float>,
  afterMs: option<float>,
  beforeMs: float,
  resumeAtMs: option<float>,
  from: option<string>,
  joinedChoiceId: option<string>,
  fields: Map.t<string, Definition.condition>,
}

let authoredProperty = (props, key) =>
  props->Dict.get(key)->Option.map(value => Kdl.parse(Kdl.authoredTime, value))

let signal = (node, ~role=?, ~from=?, ()) => {
  let role = role->Option.getOr(Kdl.name(node))
  let args = Kdl.arguments(node)
  let props = documentProperties(node)
  let props = switch from {
  | Some(from) =>
    props->Dict.toArray->Array.concat([("from", Kdl.string(from))])->Kdl.objectFromEntries
  | None => props
  }
  let sync = role == "sync"
  let kind = if sync {
    let (_, kind) = Kdl.parse(syncArgs, args)
    kind
  } else {
    Kdl.parse(Kdl.identifierSchema, args)->firstArgument
  }
  let reserved = reservedFields->Map.get(role)->Option.getOr([])
  let fields = signalFields(node, props, reserved)
  let timed = ["sync", "enter", "merge-when", "until", "when"]->Array.includes(role)
  let authoredAt = sync ? args->Array.get(0) : props->Dict.get("at")
  let atMs = timed ? authoredAt->Option.map(value => Kdl.parse(Kdl.authoredTime, value)) : None
  let before = timed ? authoredProperty(props, "before") : None
  let after = timed ? authoredProperty(props, "after") : None
  let from = if reserved->Array.includes("from") {
    props->Dict.get("from")->Option.map(value => Kdl.parse(Kdl.text, value))
  } else {
    None
  }
  let resumeAtMs =
    reserved->Array.includes("resume-at") ? authoredProperty(props, "resume-at") : None
  let {beforeMs, afterMs} = TimelineTime.windowOffsets(role, before, after)
  Kdl.require(
    after->Option.mapOr(true, after => beforeMs +. after > 0.0),
    "Window must have positive width",
  )
  if role == "until" {
    Kdl.require(Option.isSome(atMs), "until requires at")
  } else {
    Kdl.require(
      Option.isNone(before) == Option.isNone(after),
      "Specify both before and after, or omit both",
    )
    Kdl.require(Option.isSome(atMs) || Option.isNone(before), "Window requires at")
  }
  Kdl.require(
    role != "enter" || Option.isNone(atMs) || Option.isSome(from),
    "enter with at requires from",
  )
  let joinedChoiceId =
    TimelineExpansion.authoring(node)->Option.flatMap(authored => authored.joinedChoiceId)
  Kdl.parse(
    signalSchema,
    ({kind, atMs, afterMs, beforeMs, fields, from, resumeAtMs, joinedChoiceId}: signalInput),
  )
}

let enterSignals = node => {
  let lists = Kdl.named(node, "from")
  Kdl.require(lists->Array.length <= 1, "enter permits one from list")
  switch lists->Array.get(0) {
  | None => [signal(node, ())]
  | Some(list) =>
    Kdl.require(!Kdl.hasProperty(node, "from"), "Specify from as a property or a list, not both")
    let (sources, _) = readNode(list, fromSources, Kdl.noProperties)
    only(list, [])
    Kdl.require(
      sources->Set.fromArray->Set.size == sources->Array.length,
      "Duplicate phase in from list",
    )
    // Expand the list here so runtime entry and late-sync rules share one form.
    sources->Array.map(from => signal(node, ~role="enter", ~from, ()))
  }
}

@module("../../resources/ffxiv/CombatRoles.res.js")
external combatRole: Kdl.schema<Definition.recipient> = "combatRoleSchema"
@module("../CombatIcon.res.js") external icon: Kdl.schema<Definition.icon> = "iconSchema"
external recipientLiteral: string => Definition.recipient = "%identity"

type eventSchemaFields = {
  duration: Kdl.schema<float>,
  audience: Kdl.schema<Definition.audience>,
  displayGroup: Kdl.schema<option<string>>,
  importance: Kdl.schema<option<Definition.importance>>,
  timing: Kdl.schema<option<Definition.timing>>,
  icon: Kdl.schema<option<Definition.icon>>,
  name: Kdl.schema<string>,
  visible: Kdl.schema<bool>,
}
type eventProperties = {
  duration: float,
  audience: Definition.audience,
  displayGroup: option<string>,
  importance: option<Definition.importance>,
  timing: option<Definition.timing>,
  icon: option<Definition.icon>,
  name: string,
  visible: bool,
}
let eventSchema: Kdl.schema<eventProperties> = Kdl.strictObject(
  (
    {
      duration: Kdl.authoredTime->Kdl.default(0.0),
      audience: combatRole->Kdl.or(Kdl.literal(recipientLiteral("personal")))->Kdl.optional,
      displayGroup: optionalText,
      importance: Kdl.enumeration([Definition.Low, Definition.High])->Kdl.optional,
      timing: Kdl.enumeration([Definition.Cast, Definition.Impact])->Kdl.optional,
      icon: icon->Kdl.optional,
      name: Kdl.text,
      visible: Kdl.booleanSchema()->Kdl.default(true),
    }: eventSchemaFields
  ),
)
let eventArgs = Kdl.tuplePair((Kdl.text, Kdl.authoredTime))

let event = (node): Definition.event => {
  let ((id, atMs), props) = readNode(node, eventArgs, eventSchema)
  let authored = TimelineExpansion.authoring(node)
  only(node, ["sync"])
  let definition: Definition.event = {
    atMs,
    authoredAtMs: authored->Option.flatMap(authored => authored.relativeMs)->Option.getOr(atMs),
    durationMs: props.duration,
    audience: props.audience,
    displayGroup: props.displayGroup,
    importance: props.importance,
    timing: props.timing,
    id,
    name: props.name,
    sourceOffset: sourceOffset(node),
    sourceLine: TimelineExpansion.location(node)->Option.mapOr(1, span => span.start.line),
    shared: authored->Option.mapOr(false, authored => authored.shared),
    selected: authored->Option.flatMap(authored => authored.selected)->Option.getOr(false),
    selectionEndMs: authored->Option.flatMap(authored => authored.selectionEndMs),
    syncs: node->Kdl.named("sync")->Array.map(child => signal(child, ())),
    visible: props.visible,
  }
  props.icon->Option.forEach(icon => definition.icon = Some(icon))
  definition
}

let events = node => node->Kdl.named("event")->Array.map(event)
let scheduleSyncs = node =>
  node
  ->Kdl.named("sync")
  ->Array.map((child): Definition.timedSignal => {
    sourceOffset: sourceOffset(child),
    signal: signal(child, ()),
  })

let merge = (node, inLoop): Definition.merge => {
  readNode(node, Kdl.noArguments, Kdl.noProperties)->ignore
  only(node, ["when", "event", "sync"])
  let conditions =
    node
    ->Kdl.named("when")
    ->Array.map(child => {
      if inLoop {
        Kdl.require(
          ["at", "before", "after"]->Array.every(key => Option.isSome(Kdl.property(child, key))),
          "Loop merge requires explicit at, before and after",
        )
      }
      signal(child, ~role="merge-when", ())
    })
  Kdl.require(conditions->Array.length > 0, "merge requires a when signal")
  {events: events(node), syncs: scheduleSyncs(node), conditions}
}

type optionSchemaFields = {name: Kdl.schema<option<string>>, fallback: Kdl.schema<bool>}
type optionProperties = {name: option<string>, fallback: bool}
let optionSchema: Kdl.schema<optionProperties> = Kdl.strictObject(
  (
    {
      name: optionalText,
      fallback: Kdl.booleanSchema()->Kdl.default(false),
    }: optionSchemaFields
  ),
)

type branchSchemaFields = {close: Kdl.schema<float>, @as("open") opening: Kdl.schema<float>}
type branchProperties = {close: float, @as("open") opening: float}
let branchSchema: Kdl.schema<branchProperties> = Kdl.strictObject(
  (
    {
      close: Kdl.authoredTime,
      opening: Kdl.authoredTime,
    }: branchSchemaFields
  ),
)

type loopSchemaFields = {
  count: Kdl.schema<option<int>>,
  every: Kdl.schema<float>,
  start: Kdl.schema<float>,
}
type loopProperties = {count: option<int>, every: float, start: float}
let loopSchema: Kdl.schema<loopProperties> = Kdl.strictObject(
  (
    {
      count: Kdl.integerSchema()->Kdl.positive->Kdl.optional,
      every: Kdl.authoredTime->Kdl.refine(value => value > 0.0),
      start: Kdl.authoredTime,
    }: loopSchemaFields
  ),
)
let requirements = Kdl.tuplePair((Kdl.text, Kdl.text))

let rec option = (node): Definition.branchOption => {
  let (args, props) = readNode(node, Kdl.identifierSchema, optionSchema)
  let conditions = node->Kdl.named("when")->Array.map(child => signal(child, ()))
  let loops = node->Kdl.named("loop")->Array.map(loop)
  only(node, ["when", "requires", "event", "sync", "loop"])
  Kdl.require(conditions->Array.length > 0, "option requires a when signal")
  Kdl.require(
    loops->Array.length == 0 || conditions->Array.every(item => Option.isNone(item.resumeAtMs)),
    "resume-at is unsupported for an option owning a loop",
  )
  {
    events: events(node),
    fallback: props.fallback,
    name: props.name,
    syncs: scheduleSyncs(node),
    id: firstArgument(args),
    loops,
    requires: node
    ->Kdl.named("requires")
    ->Array.map(child => {
      let (args, _) = readNode(child, requirements, Kdl.noProperties)
      Kdl.require(child->Kdl.children->Array.length == 0, "requires cannot have children")
      args
    }),
    conditions,
  }
}
and branch = (node, inLoop): Definition.branch => {
  let (args, props) = readNode(node, Kdl.identifierSchema, branchSchema)
  let merges = Kdl.named(node, "merge")
  let options = node->Kdl.named("option")->Array.map(option)
  only(node, ["option", "merge"])
  Kdl.require(props.opening < props.close, "branch requires open < close")
  Kdl.require(options->Array.length >= 2, "branch requires at least two options")
  Kdl.require(
    options->Array.map(item => item.id)->Set.fromArray->Set.size == options->Array.length,
    "Duplicate option ID",
  )
  Kdl.require(merges->Array.length <= 1, "branch permits at most one merge")
  {
    closeMs: props.close,
    branchKey: firstArgument(args),
    merge: merges->Array.get(0)->Option.map(node => merge(node, inLoop)),
    openMs: props.opening,
    options,
  }
}
and loop = (node): Definition.loop => {
  let (args, props) = readNode(node, Kdl.identifierSchema, loopSchema)
  let until = node->Kdl.named("until")->Array.map(child => signal(child, ()))
  only(node, ["until", "event", "sync", "branch"])
  {
    branches: node->Kdl.named("branch")->Array.map(child => branch(child, true)),
    count: props.count,
    loopSyncs: scheduleSyncs(node),
    loopEvents: events(node),
    everyMs: props.every,
    loopId: firstArgument(args),
    sourceOffset: sourceOffset(node),
    startMs: props.start,
    until,
  }
}

let sequence = (node): Definition.sequence => {
  let (args, _) = readNode(node, Kdl.identifierSchema, Kdl.noProperties)
  only(node, ["on", "event", "sync"])
  let on =
    node
    ->Kdl.named("on")
    ->Array.map(child => {
      ["at", "before", "after", "from", "resume-at"]->Array.forEach(field =>
        Kdl.require(!Kdl.hasProperty(child, field), "sequence on does not support " ++ field)
      )
      signal(child, ())
    })
  let body = events(node)
  Kdl.require(on->Array.length > 0 && body->Array.length > 0, "sequence requires on and event")
  {events: body, id: firstArgument(args), on, syncs: scheduleSyncs(node)}
}

type afterSchemaFields = {from: Kdl.schema<string>}
type afterProperties = {from: string}
let afterSchema: Kdl.schema<afterProperties> = Kdl.strictObject(
  ({from: Kdl.text}: afterSchemaFields),
)
let afterArgs = Kdl.tuple([
  Kdl.authoredTime->Kdl.refineMessage(value => value > 0.0, "Phase delay must be positive"),
])

let phaseAfter = (node): Definition.phaseExit => {
  let atMs = Kdl.parse(afterArgs, Kdl.arguments(node))->firstArgument
  let {from} = Kdl.parse(afterSchema, documentProperties(node))
  only(node, [])
  {
    atMs,
    from,
    joinedChoiceId: TimelineExpansion.authoring(node)->Option.flatMap(authored =>
      authored.joinedChoiceId
    ),
  }
}

type phaseSchemaFields = {name: Kdl.schema<option<string>>}
type phaseProperties = {name: option<string>}
let phaseSchema: Kdl.schema<phaseProperties> = Kdl.strictObject(
  ({name: optionalText}: phaseSchemaFields),
)

let phase = (node): Definition.phase => {
  let (args, props) = readNode(node, Kdl.identifierSchema, phaseSchema)
  let id = firstArgument(args)
  only(node, ["enter", "after", "sync", "event", "branch", "loop", "sequence"])
  let enter = node->Kdl.named("enter")->Array.flatMap(enterSignals)
  let after = node->Kdl.named("after")->Array.map(phaseAfter)
  let sequences = node->Kdl.named("sequence")->Array.map(sequence)
  Kdl.require(
    enter->Array.length > 0 || after->Array.length > 0,
    "phase requires an enter signal or after transition",
  )
  Kdl.require(
    sequences->Array.map(sequence => sequence.id)->Set.fromArray->Set.size ==
      sequences->Array.length,
    "Duplicate sequence ID in phase " ++ id,
  )
  {
    after,
    branches: node->Kdl.named("branch")->Array.map(child => branch(child, false)),
    enter,
    events: events(node),
    id,
    loops: node->Kdl.named("loop")->Array.map(loop),
    name: props.name,
    sequences,
    syncs: scheduleSyncs(node),
  }
}

type plan = {
  choices: array<TimelineExpansion.choiceTopology>,
  events: array<Definition.event>,
  syncs: array<Definition.timedSignal>,
  lifecycle: dict<array<Definition.signal>>,
  name: string,
  phases: array<Definition.phase>,
  version: int,
  scheduledPhases: dict<TimelineState.timedEntry>,
}

let lifecycleRoles = ["start", "wipe", "boss-complete", "finish", "zone-exit"]
let rootArgs = Kdl.tuplePair((Kdl.literal(2), Kdl.text))

let compile = (source, transform): plan => {
  let root = switch TimelineExpansion.read(source, transform).nodes {
  | [root] if Kdl.name(root) == "timeline" => root
  | _ => JsError.throwWithMessage("Expected one timeline root")
  }
  let ((version, name), _) = readNode(root, rootArgs, Kdl.noProperties)
  only(root, lifecycleRoles->Array.concat(["event", "sync", "phase"]))
  let choices = TimelineExpansion.choices(root)
  let events = events(root)
  let syncs = scheduleSyncs(root)
  let lifecycle =
    lifecycleRoles
    ->Array.map(role => (role, root->Kdl.named(role)->Array.map(child => signal(child, ()))))
    ->Dict.fromArray
  let phases = root->Kdl.named("phase")->Array.map(phase)
  let scheduledPhases = TimelineValidation.validate({events, phases, lifecycle})
  {choices, events, syncs, lifecycle, name, phases, version, scheduledPhases}
}
