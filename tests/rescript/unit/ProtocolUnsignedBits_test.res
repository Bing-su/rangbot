module Check = LogTest.Check

@module("fast-check")
external three: (
  Check.generator<'a>,
  Check.generator<'b>,
  Check.generator<'c>,
  ('a, 'b, 'c) => unit,
) => Check.property = "property"
@send external binary: (float, @as(2) _) => string = "toString"
@val @scope("Number") external parseBinary: (string, @as(2) _) => float = "parseInt"

Vitest.verify(
  "extracts unsigned protocol bit ranges including the high bit and the whole word",
  () => {
    let words = Check.integer({"min": 0.0, "max": 4294967295.0})
    let offsets = Check.integer({"min": 0.0, "max": 31.0})
    let widths = Check.integer({"min": 1.0, "max": 32.0})
    let property = three(words, offsets, widths, (word, offset, requestedWidth) => {
      let end = 32 - Int.fromFloat(offset)
      let width = min(Int.fromFloat(requestedWidth), end)
      // Extract from text to keep the expected result independent of unsigned arithmetic.
      let bits = binary(word)->String.padStart(32, "0")
      let expected = bits->String.slice(~start=end - width, ~end)->parseBinary
      LogTest.equal(UnsignedBits.unsignedBits(word, offset, Int.toFloat(width)), expected)
    })
    Check.verify(
      property,
      {
        "numRuns": 200,
        "examples": [
          (0.0, 0.0, 32.0),
          (4294967295.0, 0.0, 32.0),
          (2147483648.0, 31.0, 1.0),
          (160.0, 4.0, 4.0),
        ],
      },
    )
  },
)
