// Wire fields are unsigned integers. For example, bits 4–7 of 0xA0 are 10.
const unsignedBits = (word: number, offset: number, width: number): number =>
  Math.floor(word / 2 ** offset) % 2 ** width;

export { unsignedBits };
