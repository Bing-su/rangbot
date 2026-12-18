module Fields = MemoryFields
let equal = LogTest.equal
let invalidNumbers = ["", "NaN", "Infinity", "0x10", " 1", "1e999"]
let memory = (entries): Fields.event => {entries: entries}
let number = entries => Fields.memoryNumber(memory(entries), "PosX")
let coordinate = entries => Fields.memoryPosition(memory(entries))
let field = entries => Fields.readMemoryField(memory(entries), "PosX")
let npc = entries => Fields.memoryNpcId(memory(entries))

Vitest.verify(
  "reads one finite memory number without inventing values from missing or duplicate fields",
  () => {
    equal(number([("PosX", "0")]), Some(0.0))
    equal(number([("PosX", "-1.8E-09")]), Some(-1.8e-9))
    equal(number([]), None)
    equal(number([("PosX", "1"), ("PosX", "1")]), None)
    invalidNumbers->Array.forEach(value => equal(number([("PosX", value)]), None))
  },
)

Vitest.verify("distinguishes missing, duplicate and empty memory fields", () => {
  equal(field([]), Fields.Missing({}))
  equal(field([("PosX", "")]), Fields.Value({value: ""}))
  equal(field([("PosX", ""), ("PosX", "1")]), Fields.Duplicate({}))
})

Vitest.verify(
  "decodes complete finite positions without inventing zero or overwriting duplicates",
  () => {
    equal(coordinate([("PosX", "-1.8E-09"), ("PosY", "0")]), Some({Fields.x: -1.8e-9, y: 0.0}))
    invalidNumbers->Array.forEach(value =>
      equal(coordinate([("PosX", value), ("PosY", "0")]), None)
    )
    equal(coordinate([("PosX", "1")]), None)
    equal(coordinate([("PosX", "1"), ("PosX", "2"), ("PosY", "0")]), None)
    equal(npc([("BNpcID", "43ee")]), Some("43EE"))
    equal(npc([("BNpcID", "43EE"), ("BNpcID", "43EF")]), None)
  },
)
