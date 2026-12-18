module Ast = StaticSource

type fieldOrigin = {name: string, path: string, line: int, source: string}
type fieldInfo = {...fieldOrigin, implementation: string}
@tag("kind")
type field =
  | @as("literal") Literal({...fieldInfo, value: Ast.data})
  | @as("code") Code({...fieldInfo, reason: string})
type trigger = {...Ast.location, fields: array<field>, unresolved: string}
type triggerSet = {fields: array<field>, triggers: array<trigger>}
type status = | @as("requires-conversion") RequiresConversion
type timelineLine = {...Ast.location, source: string, status: status}
type implementation = {implementation: string}

@module("typescript/ast/is") external isCall: Ast.node => bool = "isCallExpression"
@module("typescript/ast/is")
external isPropertyAccess: Ast.node => bool = "isPropertyAccessExpression"
@module("typescript/ast/is") external isExport: Ast.node => bool = "isExportAssignment"
@get external optionalChain: Ast.node => option<Ast.node> = "questionDotToken"
@get external arguments: Ast.node => array<Ast.node> = "arguments"
@val @scope("Object")
external field: (fieldOrigin, Ast.inspected, implementation) => field = "assign"
external info: field => fieldInfo = "%identity"

let fieldGuidance = name =>
  switch name {
  | "id" => "Assign a stable encounter or trigger ID and preserve its source mapping; reject duplicate IDs."
  | "zoneId" => "Resolve the source ZoneId constant against the source zone table; convert its numeric value to hexadecimal and verify territory routing."
  | "type" => "Map the exact upstream event kind through the public authoring and parser contracts; verify producer field availability independently."
  | "timelineFile" => "Resolve this path relative to the trigger module and account for every active timeline line in the KDL conversion."
  | "delaySeconds"
  | "durationSeconds"
  | "suppressSeconds" => "Convert seconds to milliseconds without rounding away behavior; preserve default timing and test boundary instants and cancellation."
  | "condition" => "Implement a pure condition with canonical event fields and explicit player identity; test self, other and unavailable identity."
  | "run"
  | "preRun"
  | "initData" => "Keep mechanic state in the encounter; translate mutation to initialState/updateState/postRun and test reset, input order and incomplete evidence."
  | "promise" => "Replace host calls with the public request/continuation contract; document required producer fields, timeout and missing-data behavior."
  | "netRegex" => "Resolve referenced constants and expand finite ID alternatives; preserve source predicates and reject unavailable fields instead of dropping them."
  | "timelineReplace" => "Apply ordered display replacements to catalog labels; keep log-name aliases separate and test regex semantics and language independence."
  | "outputStrings" => "Extract literal locale entries and resolve shared Outputs/Directions references; convert interpolation and verify bilingual parameter parity."
  | _ => "Translate this callback using the public authoring contract; record its inputs, timing and output branches and add an independent behavior test."
  }

let factories = Map.fromArray([
  ("aoe", "aoe"),
  ("knockback", "knockback"),
  ("goLeftThenRight", "leftThenRight"),
  ("goRightThenLeft", "rightThenLeft"),
  ("tankBuster", "tankBuster"),
  ("stackMarkerOn", "stack"),
])

let factoryName = expression => {
  if !isCall(expression) || Option.isSome(optionalChain(expression)) {
    None
  } else {
    let accessor = Ast.node(Ast.wrapped(expression))
    if !isPropertyAccess(accessor) || Option.isSome(optionalChain(accessor)) {
      None
    } else {
      let base = Ast.node(Ast.wrapped(accessor))
      if Ast.identifier(base) && Ast.text(base) == "Responses" {
        Some(Ast.text(Ast.name(accessor)))
      } else {
        None
      }
    }
  }
}

// The spelling identifies a candidate factory. The source binding still requires review.
let responseGuidance = value => {
  let expression = Ast.node(Ast.unwrap(value))
  switch factoryName(expression) {
  | None => "Unsupported response expression. Review its inputs and output branches, then author a local ResponseDefinition or extend src/content/Responses.res. Do not execute upstream callbacks during conversion."
  | Some(name) =>
    switch factories->Map.get(name) {
    | None =>
      "Unsupported Responses." ++
      name ++ " factory. Implement and test its observed evidence, severity and speech policy in src/content/Responses.res before adoption."
    | Some(factory) if arguments(expression)->Array.length > 0 =>
      "Recognized Responses." ++
      name ++
      " family; arguments require reviewed adaptation before using responses." ++
      factory ++ ". Preserve branch-specific overrides (tankBuster accepts separate target/other severities upstream); do not treat one argument as a blanket severity override."
    | Some(factory) =>
      "Recognized response factory: response: responses." ++
      factory ++ "(). Verify the imported Responses binding against the selected source, then use src/content/Responses.res. Preserve trigger filters, timing, audio policy and source defaults; this is guidance, not automatic callback conversion."
    }
  }
}

let inspectField = (property: Ast.property) => {
  let value = Ast.node(property.value)
  let name = property.name
  let location = Ast.location(value)
  let implementation = name == "response" ? responseGuidance(property.value) : fieldGuidance(name)
  field(
    {name, path: location.path, line: location.line, source: Ast.excerpt(value)},
    Ast.inspectValue(value),
    {implementation: implementation},
  )
}
let inspectTrigger = node => {
  let location = Ast.location(node)
  if Ast.objectLiteral(node) {
    {
      path: location.path,
      line: location.line,
      fields: Ast.properties(Ast.asObject(node))->Array.map(inspectField),
      unresolved: "",
    }
  } else {
    {path: location.path, line: location.line, fields: [], unresolved: Ast.excerpt(node)}
  }
}

let inspectTriggers = file => {
  let candidates =
    Ast.objects(file)->Array.filter(node => Option.isSome(Ast.member(node, "triggers")))
  let candidate = switch candidates {
  | [candidate] => candidate
  | _ =>
    let path = Ast.location(Ast.fileNode(file)).path
    JsError.throwWithMessage(
      "Expected one literal trigger set in " ++
      path ++
      "; found " ++
      Int.toString(candidates->Array.length),
    )
  }
  let fields = Ast.properties(candidate)
  let triggers =
    fields
    ->Array.find(property => property.Ast.name == "triggers")
    ->Option.map(property => Ast.node(property.Ast.value))
  switch triggers {
  | Some(triggers) if Ast.arrayLiteral(triggers) => {
      fields: fields
      ->Array.filter(property => property.Ast.name != "triggers")
      ->Array.map(inspectField),
      triggers: Ast.elements(triggers)->Array.map(inspectTrigger),
    }
  | _ =>
    JsError.throwWithMessage(
      "The trigger list must be a literal array; computed lists require a new extractor",
    )
  }
}

let inspectTimeline = ({path, source}: Ast.source): array<timelineLine> =>
  source
  ->String.splitByRegExp(/\r?\n/)
  ->Array.keepSome
  ->Array.mapWithIndex((source, index) => {
    let active = source->String.trim
    // Account for every active source line, including syntax the converter cannot lower.
    active == "" || active->String.startsWith("#")
      ? None
      : Some({path, line: index + 1, source, status: RequiresConversion})
  })
  ->Array.keepSome

let extractResources = source => {
  let file = Ast.parseSource(source)
  let object =
    Ast.statements(file)
    ->Array.find(isExport)
    ->Option.map(export => Ast.wrapped(export)->Ast.unwrap->Ast.node)
  switch object {
  | Some(object) if Ast.objectLiteral(object) =>
    Ast.properties(Ast.asObject(object))->TriggerMessages.extractMessages
  | _ => JsError.throwWithMessage("Global outputs must have a default object export")
  }
}
