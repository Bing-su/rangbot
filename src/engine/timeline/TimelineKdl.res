type node
type document = {mutable nodes: array<node>}
type value

type entry
type tag
type position = {offset: int, line: int, column: int}
type location = {start: position, end: position}

@module("@bgotink/kdl") @new external document: unit => document = "Document"
@module("@bgotink/kdl") @scope("Node") external node: string => node = "create"
@module("@bgotink/kdl") @scope("Entry") external argument: value => entry = "createArgument"
@module("@bgotink/kdl") external read: (string, ~options: {..}=?) => document = "parse"
@module("@bgotink/kdl") external format: document => string = "format"
@module("@bgotink/kdl") external originalLocation: node => option<location> = "getLocation"
@send external name: node => string = "getName"
@send external rename: (node, string) => unit = "setName"
@send external clone: node => node = "clone"
@get external childDocument: node => Null.t<document> = "children"
@set external setChildDocument: (node, document) => unit = "children"
@get external entries: node => array<entry> = "entries"
@send external tag: node => Null.t<tag> = "getTag"
@send external entryTag: entry => Null.t<tag> = "getTag"
@send external entryName: entry => Null.t<string> = "getName"
@send external entryValue: entry => value = "getValue"
@send external setEntryValue: (entry, value) => unit = "setValue"
@send external propertyEntries: node => array<entry> = "getPropertyEntries"
@send external propertyPairs: node => array<(string, value)> = "getProperties"
@send external arguments: node => array<value> = "getArguments"
@send external argumentEntries: node => array<entry> = "getArgumentEntries"
@send external argumentAt: (node, int) => option<value> = "getArgument"
@send external addArgument: (node, value) => unit = "addArgument"
@send external property: (node, string) => option<value> = "getProperty"
@send external hasProperty: (node, string) => bool = "hasProperty"
@send external setProperty: (node, string, value) => unit = "setProperty"
@send external deleteProperty: (node, string) => unit = "deleteProperty"
external number: float => value = "%identity"
external string: string => value = "%identity"
external nonNullValue: option<value> => Nullable.t<value> = "%identity"
@val external displayValue: option<value> => string = "String"
@val @scope("Object")
external objectFromEntries: array<(string, value)> => dict<value> = "fromEntries"

let children = node =>
  node->childDocument->Null.toOption->Option.mapOr([], document => document.nodes)
let named = (node, nameOfChild) => children(node)->Array.filter(child => name(child) == nameOfChild)

let setChildren = (node, nodes) => {
  let body = document()
  body.nodes = nodes
  setChildDocument(node, body)
}

let require = (valid, message) => {
  if !valid {
    JsError.throwWithMessage(message)
  }
}

let plain = node =>
  node->tag->Null.toOption->Option.isNone &&
    node->entries->Array.every(entry => entry->entryTag->Null.toOption->Option.isNone)

let uniqueProperties = node => {
  let entries = propertyEntries(node)
  let names = entries->Array.map(entryName)->Set.fromArray
  names->Set.size == entries->Array.length
}

let properties = node => {
  require(plain(node), "Annotations are unsupported")
  require(uniqueProperties(node), "Duplicate property")
  node->propertyPairs->objectFromEntries
}

type schema<'a> = ZodSchema.t<'a>
type parsed<'a> = {data: option<'a>}
@module("zod") @scope("z") external textSchema: unit => schema<string> = "string"
@module("zod") @scope("z") external booleanSchema: unit => schema<bool> = "boolean"
@module("zod") @scope("z") external tuple: array<schema<'a>> => schema<array<'a>> = "tuple"
@module("zod") @scope("z") external array: schema<'a> => schema<array<'a>> = "array"
@module("zod") @scope("z") external strictObject: 'shape => schema<'a> = "strictObject"
external sharedSchema: ZodSchema.t<'value> => schema<'value> = "%identity"
let authoredTime = sharedSchema(TimelineTime.authoredMilliseconds)
@send external nonempty: schema<'a> => schema<'a> = "nonempty"
@send external optional: schema<'a> => schema<option<'a>> = "optional"
@send external default: (schema<'a>, 'a) => schema<'a> = "default"
@send external refine: (schema<'a>, 'a => bool) => schema<'a> = "refine"
@send external parse: (schema<'a>, 'source) => 'a = "parse"
@send external safeParse: (schema<'a>, 'source) => parsed<'a> = "safeParse"

let text = textSchema()->nonempty
let identifierSchema = tuple([text])
let noArguments: schema<array<value>> = tuple([])
let noProperties: schema<dict<value>> = strictObject(dict{})
let identifier = node =>
  // The one-element tuple schema guarantees an argument.
  node->arguments->parse(identifierSchema, _)->Array.getUnsafe(0)

@module("zod") @scope("z")
external tuplePair: ((schema<'a>, schema<'b>)) => schema<('a, 'b)> = "tuple"
@module("zod") @scope("z") external literal: 'a => schema<'a> = "literal"
@module("zod") @scope("z") external enumeration: array<'a> => schema<'a> = "enum"
@module("zod") @scope("z") external numberSchema: unit => schema<int> = "number"
@module("zod") @scope("z") external integerSchema: unit => schema<int> = "int"
@module("zod") @scope("z")
external discriminatedUnion: (string, array<schema<'a>>) => schema<'a> = "discriminatedUnion"
@module("zod") @scope("z")
external map: (schema<'key>, schema<'value>) => schema<Map.t<'key, 'value>> = "map"
let milliseconds = sharedSchema(TimelineTime.milliseconds)
@send external int: schema<int> => schema<int> = "int"
@send external nonnegative: schema<int> => schema<int> = "nonnegative"
@send external positive: schema<int> => schema<int> = "positive"
@send external or: (schema<'a>, schema<'a>) => schema<'a> = "or"
@send external refineMessage: (schema<'a>, 'a => bool, string) => schema<'a> = "refine"
@send external rest: (schema<('a, 'a)>, schema<'a>) => schema<array<'a>> = "rest"
@send external transform: (schema<'a>, 'a => 'b) => schema<'b> = "transform"
@val @scope("Object") external objectFromMap: Iterator.t<(string, 'a)> => dict<'a> = "fromEntries"
