type t
type files
@get external files: {..} => Nullable.t<files> = "files"
@send external item: (files, int) => Nullable.t<t> = "item"
@set external reset: ({..}, string) => unit = "value"
@get external name: t => string = "name"
@get external size: t => float = "size"
@send external readText: t => promise<string> = "text"

let tooLarge = file => size(file) > 20_000_000.0

let take = target => {
  let selected =
    target->files->Nullable.toOption->Option.flatMap(list => list->item(0)->Nullable.toOption)
  // Authors often edit and select the same file again.
  reset(target, "")
  selected
}
