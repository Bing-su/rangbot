module Match = EncounterMatchers

type schema<'value>
type factorySet

@unboxed type strings = One(string) | Many(array<string>)
type alert = {messageKey: string, speechKey?: string}
type cue = {eventId: strings, beforeMs?: float, suppressMs?: float}
type round = {startOn: strings, endOn?: strings}
type cancellation
type task = {cancelOn?: unknown}
type binding = {
  match?: TriggerMatch.t,
  response?: unknown,
  alert?: alert,
  task?: task,
  suppressMs?: unknown,
}
type handlers
type trigger = {
  ...binding,
  id: string,
  on?: cue,
  eventKind?: string,
  events?: dict<handlers>,
  scope?: string,
  condition?: unknown,
  round?: round,
}
type reset = {eventKind: string, match: TriggerMatch.t}
type resetMatcher
type definition = {
  id: string,
  zoneId: strings,
  settings?: unknown,
  triggers?: array<trigger>,
  resetOn?: array<reset>,
  initialState?: unknown,
  rootActor?: unknown,
}
type metadata = {id: string, zoneIds: array<string>, settings?: ContentOptions.settings}
type ruleDraft = {
  task: option<task>,
  order: int,
  phases: option<array<unknown>>,
  resolveParameters: option<array<string>>,
  on: Match.result,
}
type boundRule = {on: Match.result}
type ruleIdentity = {id: string, groupId: option<string>, scope: option<string>}
type groupFields = {
  groupCondition: option<unknown>,
  suppressMs: option<unknown>,
}
type output
type suppression = {group: string, durationMs: float}
type cueFields = {
  condition: option<unknown>,
  order: int,
  beforeMs: float,
  suppression: option<suppression>,
  entryId: string,
  resolveParameters: array<string>,
}
type mechanicRound = {groupId: string, startOn: array<string>, endOn: array<string>}

type encounter = {
  id: string,
  zoneId: string,
  timeline: option<TimelineTranslations.compiled>,
  contentSettings: option<ContentOptions.settings>,
  messageContract: ContentCompiler.contract,
  initialState: option<unknown>,
  rootActor: option<unknown>,
  resetOn: option<array<resetMatcher>>,
  mechanicRounds: array<mechanicRound>,
  encounterLogRules: array<boundRule>,
  timelineTriggers: array<output>,
}
type registration = {
  id: string,
  zoneIds: array<string>,
  encounter: encounter,
  catalogs: ContentCatalog.catalogs,
  settings?: ContentOptions.settings,
}
type factory
type factoryMeta = {metadata: metadata}

@module("zod") @scope("z") external string: unit => schema<string> = "string"
@module("zod") @scope("z") external array: schema<'item> => schema<array<'item>> = "array"
@send external matches: (schema<string>, RegExp.t) => schema<string> = "regex"
@send external transform: (schema<'input>, 'input => 'out) => schema<'out> = "transform"
@send external required: schema<'value> => schema<'value> = "nonempty"
@send external refine: (schema<'value>, 'value => bool) => schema<'value> = "refine"
@send external parse: (schema<'value>, 'raw) => 'value = "parse"
@module("../engine/session/SessionCodecs.res.js") @scope("sessionSchemas")
external taskCancellation: schema<option<cancellation>> = "taskCancellationSchema"
@module("../engine/session/SessionCodecs.res.js") @scope("sessionSchemas")
external cueId: schema<string> = "timelineEntryId"
@module("../settings/ContentOptionSchema.res.js")
external contentSettings: schema<ContentOptions.settings> = "contentSettingsSchema"

@get external cancelledOn: cancellation => Match.result = "on"
@get external metadata: factory => metadata = "metadata"
@module("es-toolkit") external omit: ('record, array<string>) => binding = "omit"
@val @scope("Object") external hooks: (binding, ResponseCompiler.hooks) => binding = "assign"
@val @scope("Object") external bound: (binding, ruleDraft) => boundRule = "assign"
@val @scope("Object") external identify: (boundRule, ruleIdentity) => boundRule = "assign"
@val @scope("Object") external grouped: (boundRule, groupFields) => boundRule = "assign"
@val @scope("Object") external awaitCue: (dict<unit>, alert, cueFields) => output = "assign"
@val @scope("Object") external withCancellation: (dict<unit>, task, {..}) => task = "assign"
@val @scope("Object")
external replaceCancellation: (dict<unit>, cancellation, {..}) => cancellation = "assign"
@val @scope("Object")
external factory: (ContentCompiler.compiled => registration, factoryMeta) => factory = "assign"
@val @scope("Object") external entries: dict<'value> => array<(string, 'value)> = "entries"
@val @scope("Reflect") external has: ('value, string) => bool = "has"
@val @scope("JSON") external stringify: 'value => string = "stringify"
@val @scope("Array") external isArray: handlers => bool = "isArray"
@new external newFactorySet: unit => factorySet = "WeakSet"
@send external added: (factorySet, factory) => unit = "add"
@send external issued: (factorySet, unknown) => bool = "has"
external factoryValue: unknown => factory = "%identity"
external call: factory => ContentCompiler.compiled => registration = "%identity"
external responseBinding: binding => ResponseCompiler.binding = "%identity"
external handler: handlers => binding = "%identity"
external manyHandlers: handlers => array<binding> = "%identity"
external authoredReset: reset => resetMatcher = "%identity"
external logReset: Match.result => resetMatcher = "%identity"
external nullable: option<unknown> => Nullable.t<unknown> = "%identity"
external unknown: 'a => unknown = "%identity"

let alternatives = values =>
  switch values {
  | One(value) => [value]
  | Many(values) => values
  }

let zoneIds =
  string()
  ->matches(/^[0-9a-f]{1,8}$/i)
  ->transform(HexFields.hexKey)
  ->array
  ->required
  ->refine(zones =>
    zones->Set.fromArray->Set.size == zones->Array.length && !(zones->Array.includes("0"))
  )
let cueIds = array(cueId)

let metadataFor = (definition: definition): metadata => {
  let zoneIds = parse(zoneIds, alternatives(definition.zoneId))
  let id = definition.id
  switch definition.settings {
  | None => {id, zoneIds}
  | Some(input) =>
    let settings = parse(contentSettings, input)
    settings.options->Array.forEach(option =>
      ContentOptions.optionStorageKey(id, ContentOptions.fields(option).id)->ignore
    )
    {id, zoneIds, settings}
  }
}

let parametersFor = (messageContract, encounter, alert) =>
  [Some(alert.messageKey), alert.speechKey]
  ->Array.flatMap(key =>
    switch key {
    | None => []
    | Some(key) =>
      switch ContentCatalog.get(messageContract, key) {
      | Some(parameters) => parameters
      | None => JsError.throwWithMessage("Unknown alert message: " ++ encounter ++ "/" ++ key)
      }
    }
  )
  ->Set.fromArray
  ->Set.values
  ->Array.fromIterator

let taskFor = (matches: Match.resolver, task) => {
  let cancellation = parse(taskCancellation, task->Option.flatMap(task => task.cancelOn))
  switch (task, cancellation) {
  | (Some(task), Some(cancellation)) =>
    let cancellation = if has(cancellation, "on") {
      let on = cancelledOn(cancellation)
      let on = {...on, match: matches.translated(on.match)}
      replaceCancellation(Dict.make(), cancellation, {"on": on})
    } else {
      cancellation
    }
    Some(withCancellation(Dict.make(), task, {"cancelOn": cancellation}))
  | _ => task
  }
}

let bindRule = (matches: Match.resolver, parameters) =>
  (binding: binding, eventKind, order, id, common) => {
    let authored = omit(binding, ["match", "response"])
    let authored = switch binding.response {
    | None => authored
    | Some(_) => hooks(authored, ResponseCompiler.compileResponse(responseBinding(binding)))
    }
    let specific = binding.match->Option.getOr(Match.empty)
    let {on, phases} = matches.bind(eventKind, id, common, specific)
    bound(
      authored,
      {
        task: taskFor(matches, authored.task),
        order,
        phases,
        resolveParameters: authored.alert->Option.map(parameters),
        on,
      },
    )
  }

let resetRules = (matches: Match.resolver, encounter, rules: array<reset>) =>
  rules->Array.flatMap(rule => {
    if has(rule, "combatTransition") {
      [authoredReset(rule)]
    } else {
      Match.observedKinds(rule.eventKind)->Array.map(kind =>
        matches.bind(kind, encounter ++ "/reset", Match.empty, rule.match).on->logReset
      )
    }
  })

let roundsFor = triggers =>
  triggers->Array.filterMap((rule: trigger) =>
    switch rule.round {
    | Some(round) if has(rule, "events") =>
      Some(
        (
          {
            groupId: rule.id,
            startOn: alternatives(round.startOn),
            endOn: round.endOn->Option.mapOr([], alternatives),
          }: mechanicRound
        ),
      )
    | _ => None
    }
  )

let groupRules = (bind, rule: trigger, order) => {
  let common = rule.match->Option.getOr(Match.empty)
  let conditions = rule.condition
  let results = entries(rule.events->Option.getOrThrow)->Array.flatMap(((eventKind, handlers)) => {
    let list = isArray(handlers)
    let handlers = list ? manyHandlers(handlers) : [handler(handlers)]
    handlers
    ->Array.mapWithIndex((binding, index) => {
      Match.observedKinds(eventKind)->Array.map(
        kind => {
          let key =
            eventKind == "ActionEffect"
              ? [unknown(rule.id), unknown(eventKind), unknown(kind)]
              : [unknown(rule.id), unknown(kind)]
          let key = list ? key->Array.concat([unknown(index)]) : key
          let scope = rule.scope
          let suppressMs = switch binding.suppressMs->nullable->Nullable.toOption {
          | Some(value) => Some(value)
          | None => rule.suppressMs
          }
          let compiled = bind(binding, kind, order, rule.id, common)
          let compiled = identify(compiled, {id: stringify(key), groupId: Some(rule.id), scope})
          grouped(compiled, {groupCondition: conditions, suppressMs})
        },
      )
    })
    ->Array.flat
  })
  if results->Array.length == 0 {
    JsError.throwWithMessage("Event group requires at least one handler: " ++ rule.id)
  }
  results
}

let logRules = (triggers, bind) =>
  triggers
  ->Array.mapWithIndex((rule: trigger, order) => {
    if has(rule, "on") {
      []
    } else {
      switch rule.eventKind {
      | Some(eventKind) =>
        let binding = omit(rule, ["eventKind", "scope"])
        Match.observedKinds(eventKind)->Array.map(kind => {
          let action = eventKind == "ActionEffect"
          let id = action ? stringify([rule.id, kind]) : rule.id
          let compiled = bind(binding, kind, order, rule.id, Match.empty)
          identify(compiled, {id, groupId: action ? Some(rule.id) : None, scope: rule.scope})
        })
      | None => groupRules(bind, rule, order)
      }
    }
  })
  ->Array.flat

let timelineRules = (triggers, parameters) =>
  triggers
  ->Array.mapWithIndex((rule: trigger, order) =>
    switch rule.on {
    | None => []
    | Some(on) =>
      let eventIds = parse(cueIds, alternatives(on.eventId))->Set.fromArray
      if eventIds->Set.size == 0 {
        JsError.throwWithMessage("Timeline cue requires at least one event ID: " ++ rule.id)
      }
      let alert = rule.alert->Option.getOrThrow
      eventIds
      ->Set.values
      ->Array.fromIterator
      ->Array.map(entryId => {
        let suppression = switch on.suppressMs {
        | Some(durationMs) if durationMs != 0.0 => Some({group: rule.id, durationMs})
        | _ => None
        }
        awaitCue(
          Dict.make(),
          alert,
          {
            condition: rule.condition,
            order,
            beforeMs: on.beforeMs->Option.getOr(0.0),
            suppression,
            entryId,
            resolveParameters: parameters(alert),
          },
        )
      })
    }
  )
  ->Array.flat

let checkIds = (definition, triggers: array<trigger>) => {
  let ids = triggers->Array.map(rule => rule.id)
  if (
    ids->Set.fromArray->Set.size != ids->Array.length ||
      ids->Array.some(id => String.trim(id) == "")
  ) {
    JsError.throwWithMessage("Encounter trigger IDs must be nonempty and unique: " ++ definition)
  }
}
let checkSettings = (definition, catalogs: ContentCatalog.catalogs, settings) =>
  settings->Option.forEach(settings =>
    ContentOptions.optionTextKeys(settings)->Array.forEach(key => {
      if (
        !ContentCatalog.own(catalogs.en.settings, key) ||
        !ContentCatalog.own(catalogs.ko.settings, key)
      ) {
        JsError.throwWithMessage("Missing content settings text: " ++ definition ++ "/" ++ key)
      }
    })
  )

let bind = (
  definition: definition,
  compiled: ContentCompiler.compiled,
  metadata: metadata,
): registration => {
  let triggers = definition.triggers->Option.getOr([])
  let id = definition.id
  checkIds(id, triggers)
  let matches = Match.create(compiled.catalogs)
  let messageContract = compiled.messageContract
  let parameters = parametersFor(messageContract, id, _)
  checkSettings(id, compiled.catalogs, metadata.settings)
  {
    id,
    zoneIds: metadata.zoneIds,
    catalogs: compiled.catalogs,
    settings: ?metadata.settings,
    encounter: {
      id,
      contentSettings: metadata.settings,
      messageContract,
      timeline: compiled.timeline,
      initialState: definition.initialState,
      rootActor: definition.rootActor,
      resetOn: definition.resetOn->Option.map(resetRules(matches, id, _)),
      zoneId: metadata.zoneIds->Array.getUnsafe(0),
      mechanicRounds: roundsFor(triggers),
      encounterLogRules: logRules(triggers, bindRule(matches, parameters)),
      timelineTriggers: timelineRules(triggers, parameters),
    },
  }
}

let factories = newFactorySet()
let readFactory = input => issued(factories, input) ? Some(factoryValue(input)) : None

let create = definition => {
  let metadata = metadataFor(definition)
  let prepare = factory(compiled => bind(definition, compiled, metadata), {metadata: metadata})
  factories->added(prepare)
  prepare
}

type define = definition => factory
let defineEncounter: define = create

type compile = (definition, option<string>, ContentCatalog.sources) => registration
let compileEncounter: compile = (definition, timeline, sources) => {
  let catalogs = ContentCatalog.readCatalogs(sources)
  let compiled = ContentCompiler.compileContent(
    catalogs,
    GlobalCatalogs.readGlobalCatalogs(),
    timeline,
  )
  bind(definition, compiled, metadataFor(definition))
}
