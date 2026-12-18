type file
type node
type expression
type objectLiteral
type source = {path: string, source: string}
type location = {path: string, line: int}
type property = {name: string, value: expression}
@unboxed
type rec data =
  | Text(string)
  | Numeric(float)
  | Flag(bool)
  | List(array<data>)
  | Table(dict<data>)
@tag("kind")
type inspected =
  | @as("literal") Literal({value: data})
  | @as("code") Code({reason: string})

type namedSource = {sourcePath: string, fileName: string, source: string}
type compiler
type snapshot
type program
type diagnostics
type fileSystem
type sourcePaths
type compilerOptions = {
  target: int,
  @as("module") moduleKind: int,
  noLib: bool,
  noResolve: bool,
  noEmit: bool,
  types: array<string>,
}
type programSpec = {rootFiles: array<string>, compilerOptions: compilerOptions}
type creation = {fileSystem: fileSystem, createPrograms: array<programSpec>}
type operation = {createdPrograms: array<program>}
type position = {line: int}
type syntax = dict<string>
type disposable
type hook

@module("node:path") external absolutePath: string => string = "resolve"
@new @module("typescript/sync") external compiler: unit => compiler = "API"
@module("typescript/fs") external files: array<(string, string)> => fileSystem = "createFileSystem"
@module("typescript/ast") @scope("ScriptTarget") external es2022: int = "ES2022"
@module("typescript/sync") @scope("ModuleKind") external esNext: int = "ESNext"
@module("typescript/ast") @scope("SyntaxKind") external trueKind: int = "TrueKeyword"
@module("typescript/ast") @scope("SyntaxKind") external falseKind: int = "FalseKeyword"
@module("typescript/ast") @scope("SyntaxKind") external minusKind: int = "MinusToken"
@module("typescript/ast") external syntax: syntax = "SyntaxKind"
@module("typescript/sync")
external flattenDiagnostic: (diagnostics, string) => string = "flattenDiagnosticMessage"
@send external snapshot: (compiler, creation) => snapshot = "createSnapshot"
@get external operation: snapshot => operation = "operation"
@send
external syntaxDiagnostics: (program, string) => array<diagnostics> = "getSyntacticDiagnostics"
@send external sourceFile: (program, string) => option<file> = "getSourceFile"
@new external sourcePaths: unit => sourcePaths = "WeakMap"
@send external registerPath: (sourcePaths, file, string) => unit = "set"
@send external registeredPath: (sourcePaths, file) => option<string> = "get"
@val @scope("Symbol") external disposal: Symbol.t = "dispose"
@get_index external disposalHook: (disposable, Symbol.t) => hook = ""
@send external invoke: (hook, disposable) => unit = "call"
@new external suppressed: (unknown, unknown, string) => JsError.t = "SuppressedError"
@val external string: 'value => string = "String"
@val external number: string => float = "Number"
external disposable: 'resource => disposable = "%identity"
external unknown: 'value => unknown = "%identity"
external node: expression => node = "%identity"
external fileNode: file => node = "%identity"
external objectNode: objectLiteral => node = "%identity"
external asObject: node => objectLiteral = "%identity"
external expression: node => expression = "%identity"

@module("typescript/ast/is") external parenthesized: node => bool = "isParenthesizedExpression"
@module("typescript/ast/is") external casts: node => bool = "isAsExpression"
@module("typescript/ast/is") external satisfies: node => bool = "isSatisfiesExpression"
@module("typescript/ast/is") external identifier: node => bool = "isIdentifier"
@module("typescript/ast/is") external stringLiteral: node => bool = "isStringLiteral"
@module("typescript/ast/is")
external templateLiteral: node => bool = "isNoSubstitutionTemplateLiteral"
@module("typescript/ast/is") external numericLiteral: node => bool = "isNumericLiteral"
@module("typescript/ast/is") external assignedProperty: node => bool = "isPropertyAssignment"
@module("typescript/ast/is") external unary: node => bool = "isPrefixUnaryExpression"
@module("typescript/ast/is") external arrayLiteral: node => bool = "isArrayLiteralExpression"
@module("typescript/ast/is") external objectLiteral: node => bool = "isObjectLiteralExpression"
@module("typescript/ast/is") external variableStatement: node => bool = "isVariableStatement"
@get external wrapped: node => expression = "expression"
@get external kind: node => int = "kind"
@get external text: node => string = "text"
@get external fields: objectLiteral => array<node> = "properties"
@get external name: node => node = "name"
@get external initializer: node => option<expression> = "initializer"
@get external operator: node => int = "operator"
@get external operand: node => node = "operand"
@get external elements: node => array<node> = "elements"
@get external statements: file => array<node> = "statements"
type declarationList = {declarations: array<node>}
@get external declarations: node => declarationList = "declarationList"
@send external source: node => file = "getSourceFile"
@get external fileName: file => string = "fileName"
@send external excerpt: node => string = "getText"
@send external start: node => int = "getStart"
@send external lineOf: (file, int) => position = "getLineAndCharacterOfPosition"
@send external visitChildren: (node, node => unit) => unit = "forEachChild"

let errorValue = error =>
  switch error {
  | JsExn(error) => unknown(error)
  | _ => unknown(error)
  }
let rethrow = error =>
  switch error {
  | JsExn(error) => JsExn.throw(error)
  | _ => throw(error)
  }
let errorText = error =>
  switch error {
  | JsExn(error) => error->JsExn.message->Option.getOr(string(error))
  | _ => string(error)
  }

let useResource = (owner, consume) => {
  let result = try Ok(consume(owner)) catch {
  | error => Error(error)
  }
  let cleanup = try {
    let resource = disposable(owner)
    invoke(disposalHook(resource, disposal), resource)
    Ok()
  } catch {
  | error => Error(error)
  }
  switch (result, cleanup) {
  | (Ok(value), Ok()) => value
  | (Error(error), Ok()) | (Ok(_), Error(error)) => rethrow(error)
  | (Error(cause), Error(cleanup)) =>
    JsError.throw(
      suppressed(
        errorValue(cleanup),
        errorValue(cause),
        "An error was suppressed during disposal.",
      ),
    )
  }
}

let paths = sourcePaths()

let parseSources = (sources: Map.t<string, string>): Map.t<string, result<file, JsError.t>> => {
  if sources->Map.size == 0 {
    Map.make()
  } else {
    let inputs =
      sources
      ->Map.entries
      ->Array.fromIterator
      ->Array.mapWithIndex(((sourcePath, source), index) => {
        {
          sourcePath,
          source,
          fileName: absolutePath("cactbot-source-" ++ Int.toString(index) ++ ".ts"),
        }
      })
    // Parse only the supplied text. Imports and callbacks are never executed.
    useResource(compiler(), compiler =>
      useResource(
        snapshot(
          compiler,
          {
            fileSystem: files(inputs->Array.map(file => (file.fileName, file.source))),
            createPrograms: [
              {
                rootFiles: inputs->Array.map(file => file.fileName),
                compilerOptions: {
                  target: es2022,
                  moduleKind: esNext,
                  noLib: true,
                  noResolve: true,
                  noEmit: true,
                  types: [],
                },
              },
            ],
          },
        ),
        snapshot => {
          let program = operation(snapshot).createdPrograms->Array.get(0)->Option.getOrThrow
          useResource(
            program,
            program =>
              inputs
              ->Array.map(
                input => {
                  let result = switch syntaxDiagnostics(program, input.fileName)->Array.get(0) {
                  | Some(error) => Error(JsError.make(flattenDiagnostic(error, "\n")))
                  | None =>
                    switch sourceFile(program, input.fileName) {
                    | Some(file) =>
                      registerPath(paths, file, input.sourcePath)
                      Ok(file)
                    | None =>
                      JsError.throwWithMessage(
                        "TypeScript did not return the source for " ++ input.sourcePath,
                      )
                    }
                  }
                  (input.sourcePath, result)
                },
              )
              ->Map.fromArray,
          )
        },
      )
    )
  }
}

let parseSource = (source: source) =>
  switch parseSources(Map.fromArray([(source.path, source.source)]))->Map.get(source.path) {
  | Some(Ok(file)) => file
  | Some(Error(error)) => JsError.throw(error)
  | None => JsError.throwWithMessage("TypeScript did not parse " ++ source.path)
  }

let isWrapped = node => parenthesized(node) || casts(node) || satisfies(node)

let rec unwrap = value => isWrapped(node(value)) ? unwrap(wrapped(node(value))) : value

let member = (object, wanted) =>
  fields(object)->Array.find(property => {
    if !assignedProperty(property) {
      false
    } else {
      let name = name(property)
      (identifier(name) || stringLiteral(name)) && text(name) == wanted
    }
  })

let propertyName = name =>
  if identifier(name) || stringLiteral(name) || numericLiteral(name) {
    text(name)
  } else {
    JsError.throwWithMessage("Computed property names require an explicit implementation")
  }

let properties = object => {
  let entries = fields(object)->Array.map(property => {
    if !assignedProperty(property) {
      JsError.throwWithMessage("Object member requires review: " ++ excerpt(property))
    }
    {name: propertyName(name(property)), value: initializer(property)->Option.getOrThrow}
  })
  let names = entries->Array.map(property => property.name)->Set.fromArray
  if names->Set.size != entries->Array.length {
    JsError.throwWithMessage(
      "Duplicate object properties cannot be extracted without losing meaning",
    )
  }
  entries
}

let unsupported = literal =>
  JsError.throwWithMessage(
    "Static extraction cannot evaluate " ++
    syntax->Dict.get(Int.toString(kind(literal)))->Option.getOr("undefined"),
  )

let rec literal = value => {
  if isWrapped(value) {
    literal(node(wrapped(value)))
  } else if stringLiteral(value) || templateLiteral(value) {
    Text(text(value))
  } else if numericLiteral(value) {
    Numeric(number(text(value)))
  } else if kind(value) == trueKind || kind(value) == falseKind {
    Flag(kind(value) == trueKind)
  } else if unary(value) && operator(value) == minusKind {
    switch literal(operand(value)) {
    | Numeric(value) if Float.isFinite(value) => Numeric(-.value)
    | _ => unsupported(value)
    }
  } else if arrayLiteral(value) {
    List(elements(value)->Array.map(literal))
  } else if objectLiteral(value) {
    Table(
      properties(asObject(value))
      ->Array.map(property => (property.name, literal(node(property.value))))
      ->Dict.fromArray,
    )
  } else {
    unsupported(value)
  }
}

let literalFromFile = file =>
  switch statements(file)->Array.get(0) {
  | Some(statement) if variableStatement(statement) =>
    switch declarations(statement).declarations->Array.get(0)->Option.flatMap(initializer) {
    | Some(value) => literal(node(value))
    | None => JsError.throwWithMessage("Expected a static timeline literal")
    }
  | _ => JsError.throwWithMessage("Expected a static timeline literal")
  }

let objects = file => {
  let found = []
  let rec visit = node => {
    if objectLiteral(node) {
      found->Array.push(asObject(node))
    }
    visitChildren(node, visit)
  }
  visit(fileNode(file))
  found
}

let location = node => {
  let file = source(node)
  {
    path: registeredPath(paths, file)->Option.getOr(fileName(file)),
    line: lineOf(file, start(node)).line + 1,
  }
}

let inspectValue = value =>
  try Literal({value: literal(value)}) catch {
  | error => Code({reason: errorText(error)})
  }
