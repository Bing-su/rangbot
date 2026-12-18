module Check = LogTest.Check
let equal = LogTest.equal
let normalize = ActorIdentity.normalizeActorId
let sameActor = ActorIdentity.sameActor

@module("fast-check") @variadic
external oneOf: array<Check.generator<'value>> => Check.generator<'value> = "oneof"
@module("fast-check") external text: 'limits => Check.generator<string> = "string"
@module("fast-check")
external pair: (Check.generator<'a>, Check.generator<'b>) => Check.generator<('a, 'b)> = "tuple"
type zodError
@module("zod") external zodError: zodError = "ZodError"
@send external throwsZodError: (Vitest.matcher, zodError) => unit = "toThrow"

// Exclude protocol sentinels so generated spellings always identify a real actor.
let actorNumber = oneOf([
  Check.integer({"min": 1.0, "max": 3758096383.0}),
  Check.integer({"min": 3758096385.0, "max": 4294967295.0}),
])
let canonical = value => Check.hex(value)->String.toUpperCase->String.padStart(8, "0")

Vitest.verify(
  "actor identity preserves identity across case and leading-zero spellings and repeated normalization",
  () => {
    let widths = Check.integer({"min": 1.0, "max": 16.0})
    Check.verify(
      Check.twoArguments(actorNumber, widths, (value, width) => {
        let id = canonical(value)
        let spelling = Check.hex(value)->String.padStart(Int.fromFloat(width), "0")
        equal(normalize(spelling), Some(id))
        equal(normalize(id), Some(id))
        equal(sameActor(Some(spelling), Some(id)), true)
        equal(sameActor(Some(id), Some(spelling)), true)
      }),
      {"numRuns": 200},
    )
  },
)

[
  None,
  Some(""),
  Some("0"),
  Some("00000000"),
  Some("e0000000"),
  Some("00e0000000"),
]->Array.forEach(id =>
  Vitest.verify(
    "actor identity does not identify a missing actor " ++ EncounterDriver.text(id),
    () => {
      equal(sameActor(id, id), false)
      equal(sameActor(id, Some("AB")), false)
    },
  )
)

Vitest.verify("actor identity compares numeric identities rather than their spelling", () => {
  Check.verify(
    Check.twoArguments(actorNumber, actorNumber, (left, right) => {
      equal(sameActor(Some(Check.hex(left)), Some(canonical(right))), left == right)
    }),
    {"numRuns": 200, "examples": [(171.0, 172.0), (171.0, 171.0)]},
  )
})

Vitest.verify("actor identity rejects oversized IDs and non-hexadecimal characters", () => {
  let oversized =
    Check.array(
      Check.constants(["0", "a", "F"]),
      {"minLength": 8, "maxLength": 20},
    )->Check.map(parts => "a" ++ parts->Array.join(""))
  let nonHex =
    pair(text({"maxLength": 7}), Check.constants(["g", "-", " ", "한"]))->Check.map(((
      initial,
      invalid,
    )) => initial ++ invalid)
  Check.verify(
    Check.property(oneOf([oversized, nonHex]), id => {
      Vitest.expect(() => normalize(id))->throwsZodError(zodError)
    }),
    {"numRuns": 100},
  )
})
