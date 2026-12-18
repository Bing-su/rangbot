module Kdl = TimelineKdl

type source = {id: string, offsetMs: float}
type optionName = {id: string, name: option<string>}
type choiceTopology = {
  id: string,
  stepId: string,
  atMs: float,
  options: array<optionName>,
  closeMs: float,
}
type authoring = {
  joinedChoiceId?: string,
  relativeMs?: float,
  shared: bool,
  selected?: bool,
  selectionEndMs?: float,
}

type weakMap<'key, 'value>
@new external weakMap: unit => weakMap<'key, 'value> = "WeakMap"
@send external get: (weakMap<'key, 'value>, 'key) => option<'value> = "get"
@send external set: (weakMap<'key, 'value>, 'key, 'value) => unit = "set"

let choiceIndex: weakMap<Kdl.node, array<choiceTopology>> = weakMap()
let locations = weakMap()
let metadata: weakMap<Kdl.node, authoring> = weakMap()

let location = node =>
  switch locations->get(node) {
  | Some(location) => Some(location)
  | None => Kdl.originalLocation(node)
  }

let rec transferLocation = (original, target) => {
  metadata->get(original)->Option.forEach(authoring => metadata->set(target, authoring))
  location(original)->Option.forEach(span => locations->set(target, span))
  let originals = Kdl.children(original)
  target
  ->Kdl.children
  ->Array.forEachWithIndex((child, index) =>
    originals->Array.get(index)->Option.forEach(source => transferLocation(source, child))
  )
}

let cloneNode = node => {
  let copy = Kdl.clone(node)
  transferLocation(node, copy)
  copy
}

let phaseNode = (id, body) => {
  let node = Kdl.node("phase")
  node->Kdl.addArgument(Kdl.string(id))
  node->Kdl.setChildren(body)
  node
}

let seconds = milliseconds => milliseconds /. TimelineTime.millisecondsPerSecond

let shiftTime = (node, key, offsetMs) => {
  if key == "argument" {
    let index = node->Kdl.name == "event" ? 1 : 0
    switch node->Kdl.argumentEntries->Array.get(index) {
    | None => JsError.throwWithMessage("Missing time argument")
    | Some(entry) =>
      let shifted = Kdl.parse(Kdl.authoredTime, Kdl.entryValue(entry)) +. offsetMs
      entry->Kdl.setEntryValue(Kdl.number(seconds(shifted)))
    }
  } else {
    let value = node->Kdl.property(key)
    if key != "at" || Option.isSome(value) {
      let shifted = Kdl.parse(Kdl.authoredTime, value) +. offsetMs
      node->Kdl.setProperty(key, Kdl.number(seconds(shifted)))
    }
  }
}

let joinRecoveryEntries = (join, sourceId, atSeconds) =>
  join
  ->Kdl.named("when")
  ->Array.map(whenNode => {
    Kdl.require(
      !(["from", "at", "resume-at"]->Array.some(key => whenNode->Kdl.hasProperty(key))),
      "join when inherits from and at",
    )
    let enter = cloneNode(whenNode)
    enter->Kdl.rename("enter")
    enter->Kdl.setProperty("from", Kdl.string(sourceId))
    enter->Kdl.setProperty("at", Kdl.number(atSeconds))
    enter
  })

type joinSchemaFields = {
  after: Kdl.schema<float>,
  @as("recover-nominal") recoverNominal: Kdl.schema<bool>,
}
type joinProperties = {after: float, @as("recover-nominal") recoverNominal: bool}
let joinSchema: Kdl.schema<joinProperties> = Kdl.strictObject(
  (
    {
      after: Kdl.authoredTime->Kdl.refine(value => value > 0.0),
      recoverNominal: Kdl.booleanSchema()->Kdl.default(false),
    }: joinSchemaFields
  ),
)

type nameSchemaFields = {name: Kdl.schema<option<string>>}
type nameProperties = {name: option<string>}
let optionalName = Kdl.text->Kdl.optional
let nameSchema: Kdl.schema<nameProperties> = Kdl.strictObject(
  ({name: optionalName}: nameSchemaFields),
)

type timeSchemaFields = {at: Kdl.schema<float>}
type timeProperties = {at: float}
let atSchema: Kdl.schema<timeProperties> = Kdl.strictObject(
  ({at: Kdl.authoredTime}: timeSchemaFields),
)
let optionalTime = Kdl.authoredTime->Kdl.optional

let addJoins = (node, sources: array<source>, joins) => {
  node
  ->Kdl.named("join")
  ->Array.forEach(join => {
    let target = Kdl.identifier(join)
    let {after, recoverNominal} = Kdl.parse(joinSchema, Kdl.properties(join))
    Kdl.require(
      join->Kdl.children->Array.every(child => Kdl.name(child) == "when"),
      "join permits only when",
    )
    let controls = joins->Map.get(target)->Option.getOr([])
    sources->Array.forEachWithIndex((source, index) => {
      let atSeconds = seconds(after +. source.offsetMs)
      let deadline = Kdl.node("after")
      deadline->Kdl.addArgument(Kdl.number(atSeconds))
      deadline->Kdl.setProperty("from", Kdl.string(source.id))
      let authoring = {shared: false, joinedChoiceId: Kdl.identifier(node)}
      metadata->set(deadline, authoring)
      controls->Array.push(deadline)
      if index != 0 || recoverNominal {
        joinRecoveryEntries(join, source.id, atSeconds)->Array.forEach(
          entry => {
            metadata->set(entry, authoring)
            controls->Array.push(entry)
          },
        )
      }
    })
    joins->Map.set(target, controls)
  })
}

let sharedEvents = branch => {
  let groups = Kdl.named(branch, "shared")
  Kdl.require(groups->Array.length <= 1, "Branch permits one shared body")
  groups->Array.flatMap(group => {
    Kdl.parse(Kdl.noArguments, Kdl.arguments(group))->ignore
    Kdl.parse(Kdl.noProperties, Kdl.properties(group))->ignore
    let body = Kdl.children(group)
    Kdl.require(body->Array.length > 0, "shared requires events")
    body->Array.map(event => {
      Kdl.require(Kdl.name(event) == "event", "shared permits only events")
      cloneNode(event)
    })
  })
}

type branchExpansion = {phases: array<Kdl.node>, predictions: array<Kdl.node>}

let flowBranch = (node, from, aliases, joins) => {
  let id = Kdl.identifier(node)
  let atMs = Kdl.parse(atSchema, Kdl.properties(node)).at
  let options = Kdl.named(node, "option")
  Kdl.require(options->Array.length >= 2, "Choice needs at least two options")
  Kdl.require(
    node
    ->Kdl.children
    ->Array.every(child => ["option", "join", "shared"]->Array.includes(Kdl.name(child))),
    "Unsupported flow branch child",
  )
  let sources = [({id: from, offsetMs: atMs}: source)]
  let phases = options->Array.map(option => {
    let optionId = Kdl.identifier(option)
    Kdl.parse(nameSchema, Kdl.properties(option))->ignore
    let whens = Kdl.named(option, "when")
    Kdl.require(whens->Array.length > 0, "Flow option requires when")
    let enter = whens->Array.map(whenNode => {
      let copy = cloneNode(whenNode)
      Kdl.require(
        !Kdl.hasProperty(copy, "from") && !Kdl.hasProperty(copy, "resume-at"),
        "Flow option when cannot specify from or resume-at",
      )
      copy->Kdl.rename("enter")
      copy->Kdl.setProperty("from", Kdl.string(from))
      if !Kdl.hasProperty(copy, "at") {
        copy->Kdl.setProperty("at", Kdl.number(seconds(atMs)))
      }
      copy
    })
    sources->Array.push({id: optionId, offsetMs: 0.0})
    let parts =
      option->Kdl.children->Array.filter(part => Kdl.name(part) != "when")->Array.map(cloneNode)
    phaseNode(optionId, Array.flat([enter, sharedEvents(node), parts]))
  })
  Kdl.require(!(aliases->Map.has(id)), "Duplicate flow reference: " ++ id)
  aliases->Map.set(id, sources)
  addJoins(node, sources, joins)
  let predictions = sharedEvents(node)->Array.map(event => {
    Kdl.setChildren(event, [])
    shiftTime(event, "argument", atMs)
    event
  })
  {phases, predictions}
}

let flowPhase = (node, aliases, joins) => {
  let id = Kdl.identifier(node)
  let name = Kdl.parse(nameSchema, Kdl.properties(node)).name
  let sequences = Kdl.children(node)
  Kdl.require(
    sequences->Array.every(child => Kdl.name(child) == "sequence"),
    "A flow phase contains only flow sequences",
  )
  let phases = []
  sequences->Array.forEach(sequence => {
    let sequenceId = Kdl.identifier(sequence)
    Kdl.parse(Kdl.noProperties, Kdl.properties(sequence))->ignore
    let body = []
    let phase = phaseNode(sequenceId, body)
    phases->Array.push(phase)
    sequence
    ->Kdl.children
    ->Array.forEach(part => {
      if Kdl.name(part) == "branch" && Kdl.hasProperty(part, "at") {
        let expanded = flowBranch(part, sequenceId, aliases, joins)
        expanded.phases->Array.forEach(node => phases->Array.push(node))
        expanded.predictions->Array.forEach(node => body->Array.push(node))
      } else {
        body->Array.push(cloneNode(part))
      }
    })
    phase->Kdl.setChildren(body)
  })
  Kdl.require(!(aliases->Map.has(id)), "Duplicate flow reference: " ++ id)
  aliases->Map.set(
    id,
    phases->Array.map((phase): source => {id: Kdl.identifier(phase), offsetMs: 0.0}),
  )
  name->Option.forEach(name =>
    phases->Array.forEach(phase => phase->Kdl.setProperty("name", Kdl.string(name)))
  )
  phases
}

let phaseNames = Kdl.array(Kdl.text)->Kdl.nonempty

let rec resolveSources = (node, aliases) => {
  let role = Kdl.name(node)
  if !(["enter", "after", "boss-complete"]->Array.includes(role)) {
    node
    ->Kdl.childDocument
    ->Null.toOption
    ->Option.forEach(_ =>
      node->Kdl.setChildren(
        node->Kdl.children->Array.flatMap(child => resolveSources(child, aliases)),
      )
    )
    [node]
  } else {
    let lists = node->Kdl.named("from")
    let list = lists->Array.get(0)
    Kdl.require(
      lists->Array.length <= 1 && !(Option.isSome(list) && Kdl.hasProperty(node, "from")),
      "Specify one from property or list",
    )
    let names = switch list {
    | Some(list) =>
      let names = Kdl.parse(phaseNames, Kdl.arguments(list))
      Kdl.require(
        role == "enter" && list->Kdl.children->Array.length == 0,
        "Only enter supports a from list",
      )
      Kdl.parse(Kdl.noProperties, Kdl.properties(list))->ignore
      names
    | None if Kdl.hasProperty(node, "from") => [Kdl.parse(Kdl.text, Kdl.property(node, "from"))]
    | None => []
    }
    Kdl.require(
      names->Set.fromArray->Set.size == names->Array.length,
      "Duplicate phase in from list",
    )
    if names->Array.length == 0 {
      [node]
    } else {
      names->Array.flatMap(name =>
        aliases
        ->Map.get(name)
        ->Option.getOr([({id: name, offsetMs: 0.0}: source)])
        ->Array.map(source => {
          Kdl.require(
            !String.includes(name, "/") || !(aliases->Map.has(name)),
            "from must name a step or option, not a choice",
          )
          let copy = cloneNode(node)
          copy->Kdl.setProperty("from", Kdl.string(source.id))
          if Option.isSome(list) {
            copy->Kdl.setChildren(
              copy->Kdl.children->Array.filter(child => Kdl.name(child) != "from"),
            )
          }
          if source.offsetMs != 0.0 {
            shiftTime(copy, role == "after" ? "argument" : "at", source.offsetMs)
          }
          copy
        })
      )
    }
  }
}

let shiftSectionPart = (part, offsetMs) => {
  switch Kdl.name(part) {
  | "event" | "sync" =>
    shiftTime(part, "argument", offsetMs)
    part->Kdl.named("sync")->Array.forEach(sync => shiftTime(sync, "argument", offsetMs))
  | "loop" =>
    shiftTime(part, "start", offsetMs)
    part->Kdl.named("until")->Array.forEach(control => shiftTime(control, "at", offsetMs))
  | _ =>
    shiftTime(part, "open", offsetMs)
    shiftTime(part, "close", offsetMs)
    part
    ->Kdl.children
    ->Array.flatMap(option => option->Kdl.named("when"))
    ->Array.forEach(control => shiftTime(control, "at", offsetMs))
  }
  part
}

let rec expandEventSyncs = node => {
  let role = Kdl.name(node)
  Kdl.require(
    role != "sequence" || !Kdl.hasProperty(node, "at"),
    "Use section for scheduled groups",
  )
  let changed = ref(false)
  if role == "section" {
    Kdl.identifier(node)->ignore
    Kdl.parse(atSchema, Kdl.properties(node))->ignore
    Kdl.require(node->Kdl.children->Array.length > 0, "section requires a body")
    changed := true
  }
  if role == "event" {
    node
    ->Kdl.named("sync")
    ->Array.forEach(sync => {
      if sync->Kdl.arguments->Array.length == 1 {
        let atMs = Kdl.parse(Kdl.authoredTime, Kdl.argumentAt(node, 1))
        Kdl.entries(sync)->Array.unshift(Kdl.argument(Kdl.number(seconds(atMs))))
        changed := true
      }
    })
  }
  node
  ->Kdl.children
  ->Array.forEach(child => {
    if expandEventSyncs(child) {
      changed := true
    }
  })
  node
  ->Kdl.childDocument
  ->Null.toOption
  ->Option.forEach(_ => {
    let body =
      node
      ->Kdl.children
      ->Array.flatMap(child => {
        if Kdl.name(child) == "section" {
          let offsetMs = Kdl.parse(Kdl.authoredTime, Kdl.property(child, "at"))
          child->Kdl.children->Array.map(part => shiftSectionPart(part, offsetMs))
        } else {
          [child]
        }
      })
    node->Kdl.setChildren(body)
  })
  changed.contents
}

let applyJoins = (root, joins) =>
  joins
  ->Map.entries
  ->Array.fromIterator
  ->Array.forEach(((target, controls)) =>
    switch root->Kdl.named("phase")->Array.find(node => Kdl.identifier(node) == target) {
    | None => JsError.throwWithMessage("Unknown join target: " ++ target)
    | Some(phase) => phase->Kdl.setChildren(controls->Array.concat(Kdl.children(phase)))
    }
  )

let localId = node => {
  let id = Kdl.parse(Kdl.text, Kdl.argumentAt(node, 0))
  Kdl.require(!String.includes(id, "/"), "Local ID cannot contain '/': " ++ id)
  Kdl.require(
    ["event", "reaction", "loop"]->Array.includes(Kdl.name(node)) ||
      !(["shared", "reaction", "loop"]->Array.includes(id)),
    "Reserved local ID: " ++ id,
  )
  id
}

let qualify = (node, owner) => {
  let id = localId(node)
  let qualified = owner == "" ? id : owner ++ "/" ++ id
  node
  ->Kdl.argumentEntries
  ->Array.get(0)
  ->Option.forEach(entry => entry->Kdl.setEntryValue(Kdl.string(qualified)))
  qualified
}

let rec markSelected = node => {
  metadata
  ->get(node)
  ->Option.forEach(authoring => metadata->set(node, {...authoring, selected: true}))
  node->Kdl.children->Array.forEach(markSelected)
}

let optionSelectionEndMs = (option, nominalAtMs) => {
  let optionAtMs = ref(None)
  option
  ->Kdl.named("when")
  ->Array.reduce(0.0, (closeMs, whenNode) => {
    let specified = Kdl.property(whenNode, "at")->Kdl.nonNullValue->Nullable.toOption
    let atMs = Kdl.parse(optionalTime, specified)->Option.getOr(nominalAtMs)
    Kdl.require(
      Option.isNone(optionAtMs.contents) || optionAtMs.contents == Some(atMs),
      "Option when times must agree",
    )
    optionAtMs := Some(atMs)
    let afterMs = Kdl.parse(optionalTime, Kdl.property(whenNode, "after"))
    let {beforeMs, afterMs} = TimelineTime.windowOffsets("when", None, afterMs)
    let bounds = TimelineTime.windowBounds({atMs: Some(atMs), beforeMs, ?afterMs})
    max(closeMs, bounds.endMs)
  })
}

let rec normalizeBody = (node, owner, allowed) => {
  node
  ->Kdl.children
  ->Array.forEach(child => {
    let role = Kdl.name(child)
    Kdl.require(
      allowed->Array.includes(role),
      "Unsupported " ++ Kdl.name(node) ++ " child: " ++ role,
    )
    switch role {
    | "event" => qualify(child, owner)->ignore
    | "section" =>
      localId(child)->ignore
      normalizeBody(child, owner, ["event", "sync", "branch", "loop"])
    | "reaction" =>
      let id = qualify(child, owner ++ "/reaction")
      normalizeBody(child, id, ["on", "event", "sync", "section"])
      child->Kdl.rename("sequence")
    | "loop" =>
      normalizeBody(child, qualify(child, owner ++ "/loop"), ["until", "event", "sync", "branch"])
    | "branch" =>
      Kdl.require(!Kdl.hasProperty(child, "at"), "Use choice for progression selection")
      let id = qualify(child, owner)
      child
      ->Kdl.children
      ->Array.forEach(option =>
        switch Kdl.name(option) {
        | "option" =>
          let optionId = localId(option)
          normalizeBody(
            option,
            id ++ "/" ++ optionId,
            ["when", "requires", "event", "sync", "loop", "section"],
          )
          markSelected(option)
        | "merge" => normalizeBody(option, id ++ "/merge", ["when", "event", "sync"])
        | _ => ()
        }
      )
    | "choice" => normalizeChoice(child, owner)
    | _ => ()
    }
  })
}
and normalizeChoice = (node, owner) => {
  let id = qualify(node, owner)
  let nominalAtMs = Kdl.parse(Kdl.authoredTime, Kdl.property(node, "at"))
  let selectionEndMs =
    node
    ->Kdl.named("option")
    ->Array.reduce(0.0, (closeMs, option) => {
      let optionId = qualify(option, id)
      normalizeBody(option, optionId, ["when", "event", "sync", "section"])
      markSelected(option)
      max(closeMs, optionSelectionEndMs(option, nominalAtMs) -. nominalAtMs)
    })
  node
  ->Kdl.named("join")
  ->Array.forEach(join =>
    Kdl.require(
      Kdl.parse(Kdl.authoredTime, Kdl.property(join, "after")) >= selectionEndMs,
      "Nominal join precedes choice selection close",
    )
  )
  node
  ->Kdl.named("shared")
  ->Array.forEach(group => {
    normalizeBody(group, id ++ "/shared", ["event"])
    group
    ->Kdl.named("event")
    ->Array.forEach(event => {
      switch metadata->get(event) {
      | None => JsError.throwWithMessage("Missing authoring metadata")
      | Some(authoring) => metadata->set(event, {...authoring, shared: true, selectionEndMs})
      }
      Kdl.require(
        Kdl.parse(Kdl.authoredTime, Kdl.argumentAt(event, 1)) >= selectionEndMs,
        "Shared event precedes selection close: " ++ Kdl.displayValue(Kdl.argumentAt(event, 0)),
      )
    })
  })
  node->Kdl.rename("branch")
}

let rec recordAuthoring = node => {
  let authoring = if Kdl.name(node) == "event" {
    switch Kdl.safeParse(Kdl.authoredTime, Kdl.argumentAt(node, 1)).data {
    | Some(relativeMs) => {shared: false, relativeMs}
    | None => {shared: false}
    }
  } else {
    {shared: false}
  }
  metadata->set(node, authoring)
  node->Kdl.children->Array.forEach(recordAuthoring)
}

let rec qualifyReferences = (node, groups) => {
  switch Kdl.property(node, "from-phase") {
  | Some(group) =>
    Kdl.properties(node)->ignore
    Kdl.require(
      !Kdl.hasProperty(node, "from") && node->Kdl.named("from")->Array.length == 0,
      "from-phase and from are mutually exclusive",
    )
    let id = Kdl.safeParse(Kdl.text, group).data
    Kdl.require(
      id->Option.mapOr(false, id => groups->Set.has(id)),
      "Unknown from-phase: " ++ Kdl.displayValue(Some(group)),
    )
    node->Kdl.deleteProperty("from-phase")
    node->Kdl.setProperty("from", group)
  | None =>
    let refs =
      node
      ->Kdl.named("from")
      ->Array.flatMap(child => child->Kdl.arguments->Array.map(value => Some(value)))
    refs->Array.unshift(Kdl.property(node, "from"))
    Kdl.require(
      refs->Array.every(value =>
        Option.isNone(value) ||
        Kdl.safeParse(Kdl.text, value).data->Option.mapOr(false, id => String.includes(id, "/"))
      ),
      "from requires a canonical progression reference; use from-phase for groups",
    )
  }
  node->Kdl.children->Array.forEach(child => qualifyReferences(child, groups))
}

let normalize = root => {
  Kdl.require(Kdl.argumentAt(root, 0) == Some(Kdl.number(2.0)), "Expected timeline version 2")
  recordAuthoring(root)
  let groups = Set.make()
  root
  ->Kdl.named("phase")
  ->Array.forEach(phase => {
    let id = localId(phase)
    Kdl.require(!(groups->Set.has(id)), "Duplicate phase: " ++ id)
    groups->Set.add(id)
    let steps = Kdl.children(phase)
    Kdl.require(
      steps->Array.length > 0 && steps->Array.every(child => Kdl.name(child) == "step"),
      "phase contains only steps",
    )
    steps->Array.forEach(step => {
      let stepId = qualify(step, id)
      Kdl.require(step->Kdl.named("choice")->Array.length <= 1, "step permits at most one choice")
      normalizeBody(
        step,
        stepId,
        ["enter", "after", "event", "sync", "section", "reaction", "loop", "branch", "choice"],
      )
      step->Kdl.rename("sequence")
    })
  })
  root->Kdl.named("event")->Array.forEach(event => localId(event)->ignore)
  qualifyReferences(root, groups)
}

let isFlow = node => Kdl.name(node) == "phase"

let choiceTopology = root => {
  let topology: array<choiceTopology> = []
  root
  ->Kdl.named("phase")
  ->Array.forEach(phase =>
    phase
    ->Kdl.children
    ->Array.forEach(step =>
      step
      ->Kdl.named("branch")
      ->Array.forEach(
        branch => {
          if Kdl.hasProperty(branch, "at") {
            let atMs = Kdl.parse(Kdl.authoredTime, Kdl.property(branch, "at"))
            let options = Kdl.named(branch, "option")
            topology->Array.push({
              id: Kdl.identifier(branch),
              stepId: Kdl.identifier(step),
              atMs,
              options: options->Array.map(
                option => {
                  {
                    id: Kdl.identifier(option),
                    name: Kdl.parse(optionalName, Kdl.property(option, "name")),
                  }
                },
              ),
              closeMs: options->Array.reduce(
                0.0,
                (closeMs, option) => max(closeMs, optionSelectionEndMs(option, atMs)),
              ),
            })
          }
        },
      )
    )
  )
  topology
}

let read = (source, transform) => {
  let document = Kdl.read(source, ~options={"storeLocations": true})
  switch document.nodes {
  | [root] if Kdl.name(root) == "timeline" =>
    normalize(root)
    let implicitSyncs = expandEventSyncs(root)
    transform->Option.forEach(transform => transform(root))
    choiceIndex->set(root, choiceTopology(root))
    if root->Kdl.children->Array.some(isFlow) || implicitSyncs {
      let aliases = Map.make()
      let joins = Map.make()
      root->Kdl.setChildren(
        root
        ->Kdl.children
        ->Array.flatMap(node => isFlow(node) ? flowPhase(node, aliases, joins) : [node]),
      )
      let phaseIds = root->Kdl.named("phase")->Array.map(Kdl.identifier)->Set.fromArray
      applyJoins(root, joins)
      aliases
      ->Map.keys
      ->Array.fromIterator
      ->Array.forEach(alias =>
        Kdl.require(!(phaseIds->Set.has(alias)), "Flow reference conflicts with phase: " ++ alias)
      )
      root->Kdl.setChildren(
        root->Kdl.children->Array.flatMap(node => resolveSources(node, aliases)),
      )
    }
  | _ => ()
  }
  document
}

let expand = source => {
  read(source, None)->ignore
  let document = Kdl.read(source)
  document.nodes->Array.forEach(node => expandEventSyncs(node)->ignore)
  Kdl.format(document)
}

let authoring = node => metadata->get(node)

let choices = node => choiceIndex->get(node)->Option.getOr([])
