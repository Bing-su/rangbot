module Catalog = ContentCatalog
let equal = LogTest.equal
@send external errorMatches: (Vitest.matcher, string) => unit = "toThrow"

Vitest.verify(
  "reads numeric keys, dotted declarations, multiline values and array priority",
  () => {
    let source = `timeline.'20' = 'twenty'
timeline.'3' = 'three'
[messages]
description = '''
[names]
Fake = "not a declaration"
'''
[names]
'Boss=One' = [
  'Boss #1', # not a comment inside a string
  'Boss #2',
]
'12' = 'twelve'
'2' = 'two'
`
    let catalog = Catalog.read(source)
    equal(catalog.timeline, {"20": "twenty", "3": "three"})
    equal(catalog.names->Dict.get("Boss=One"), Some(Catalog.Alternatives(["Boss #1", "Boss #2"])))
    let description = catalog.messages->Dict.get("description")
    equal(
      switch description {
      | Some(Text(text)) => text->String.includes("Fake = \"not a declaration\"")
      | _ => false
      },
      true,
    )
  },
)

Vitest.verify(
  "resolves file-local and explicit global terms and rejects missing or circular unused terms",
  () => {
    let catalog = Catalog.read(`[terms]
meteor = '메테오'
label = '$t(terms.meteor) $t(global.cast)'
'global.cast' = '(시전)'
`)
    equal(Catalog.resolveTerms(catalog).resolve("$t(terms.label)"), "메테오 (시전)")
    Vitest.expect(() =>
      Catalog.resolveTerms(Catalog.read("[terms]\na=\"$t(terms.b)\""))
    )->errorMatches("Missing term reference: b")
    Vitest.expect(() =>
      Catalog.resolveTerms(Catalog.read("[terms]\na=\"$t(terms.b)\"\nb=\"$t(terms.a)\""))
    )->errorMatches("Circular term reference: a -> b -> a")
  },
)

Vitest.verify("accepts inline rule tables and rejects unsupported term references", () => {
  equal(Catalog.read("timeline = { '20' = 'a', '3' = 'b' }").timeline, {"20": "a", "3": "b"})
  Vitest.expect(() =>
    Catalog.resolveTerms(Catalog.read("[terms]\na = '$t(other.key)'"))
  )->errorMatches("Invalid term reference: other.key")
})
