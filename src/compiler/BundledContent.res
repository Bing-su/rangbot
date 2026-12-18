// Only the build plugin produces these records. Keep the plan opaque until the
// encounter is selected, including when settings read the localized catalogs.
type timeline = {sha256: string, compressedPlan: string}
type entry = {
  catalogs: ContentCatalog.catalogs,
  messageContract: ContentCompiler.contract,
  timeline: option<timeline>,
}

@val @scope("JSON") external readEntry: string => entry = "parse"
@val @scope("JSON") external readPlan: string => TimelineCompiler.plan = "parse"
@val external atob: string => string = "atob"
@module("fflate") external binary: (string, @as(json`true`) _) => Uint8Array.t = "strToU8"
@module("fflate") external inflate: Uint8Array.t => Uint8Array.t = "inflateSync"
@module("fflate") external utf8: Uint8Array.t => string = "strFromU8"

let decodeTimeline = ({sha256, compressedPlan}: timeline) => {
  let plan = compressedPlan->atob->binary->inflate->utf8->readPlan
  TimelineDocument.createCompiled(SavedHash({sha256: sha256}), plan)
}

let load = (globals, entries, directory) => {
  let entry =
    entries
    ->Dict.get(directory)
    ->Option.getOrThrow(~message="Missing encounter: " ++ directory)
    ->readEntry
  let catalogs = ContentCompiler.mergeCatalogs(entry.catalogs, globals)
  ContentCompiler.lazyContent(
    catalogs,
    ~messageContract=() => entry.messageContract,
    ~timeline=() => entry.timeline->Option.map(decodeTimeline),
  )
}
