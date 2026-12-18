type t

@send external label: (t, Nullable.t<unit>, string) => string = "call"
@send external formatLabel: (t, Nullable.t<unit>, string, 'values) => string = "call"

let text = (translate, key) => label(translate, Nullable.null, key)
let format = (translate, key, values) => formatLabel(translate, Nullable.null, key, values)
