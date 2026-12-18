type pattern = RegExp.t

let hexDigits: pattern = /^[0-9a-f]+$/i

let hexKey = value => value->String.toUpperCase->String.replaceRegExp(/^0+(?=[0-9A-F])/, "")

let contentHex = (value, width) => value == "" ? value : hexKey(value)->String.padStart(width, "0")

let sameHex = (left, right) =>
  left == right ||
    (hexDigits->RegExp.test(left) && hexDigits->RegExp.test(right) && hexKey(left) == hexKey(right))

let observedActorId = key =>
  switch key {
  | "0" | "E0000000" => None
  | key => Some(key->String.padStart(8, "0"))
  }
