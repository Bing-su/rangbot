open ZodSchema

type isoOptions = {offset: bool}
@module("zod") @scope(("z", "iso")) external datetime: isoOptions => t<string> = "datetime"
@val external toNumber: string => float = "Number"

let parsedTime = text()->matchText(/^\[(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d\.\d{3}\]$/)
let networkTime = datetime({offset: true})
let time = union([parsedTime, networkTime])
let count =
  text()->matchText(/^\d+$/)->transform(toNumber)->pipe(finiteNumber()->integral->nonnegativeFloat)
let decimal =
  text()->matchText(/^-?\d+(?:\.\d+)?$/)->transform(toNumber)->pipe(finiteNumber()->finite)
// ACT also writes small coordinates in exponent notation.
let actDecimal =
  text()
  ->matchText(/^-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?$/)
  ->transform(toNumber)
  ->pipe(finiteNumber()->finite)
