// Wire fields use unsigned arithmetic. For example, bits 4–7 of 0xA0 are 10.
@val @scope("Math") external pow: (float, float) => float = "pow"

@val @scope("Math") external floor: float => float = "floor"

let unsignedBits = (word, offset, width) => {
  let power = exponent => pow(2.0, exponent)
  Float.mod(floor(word /. power(offset)), power(width))
}
