// Wire fields use unsigned arithmetic. For example, bits 4–7 of 0xA0 are 10.

let unsignedBits = (word, offset, width) => {
  let power = exponent => Math.pow(2.0, ~exp=exponent)
  Float.mod(Math.floor(word /. power(offset)), power(width))
}
