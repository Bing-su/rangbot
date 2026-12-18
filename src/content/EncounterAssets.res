type compiledContent = ContentCompiler.compiled
type catalogs = ContentCatalog.catalogs
type contract = ContentCompiler.contract
type timeline = TimelineTranslations.compiled

type getter<'value> = {get: unit => 'value, enumerable: bool, configurable: bool}
type fields = {catalogs: catalogs}
type accessors = {messageContract: getter<contract>, timeline: getter<option<timeline>>}
@val @scope("Object")
external lazyFields: (fields, accessors) => compiledContent = "defineProperties"
let getter = get => {get, enumerable: true, configurable: true}

let files: dict<string> = %raw(`import.meta.glob("./encounters/**/{en.toml,ko.toml,timeline.kdl}", {
  eager: true,
  import: "default",
  query: "?raw"
})`)

let loadEncounterAssets = directory => {
  let readCatalog = locale => {
    let path = directory ++ "/" ++ locale ++ ".toml"
    switch files->Dict.get(path) {
    | Some(source) => source
    | None => JsError.throwWithMessage("Missing encounter catalog: " ++ path)
    }
  }
  let catalogs = ContentCompiler.mergeCatalogs(
    ContentCatalog.readCatalogs({en: readCatalog("en"), ko: readCatalog("ko")}),
    GlobalCatalogs.readGlobalCatalogs(),
  )
  let source = files->Dict.get(directory ++ "/timeline.kdl")
  let compiled = ref(None)
  let compile = () =>
    switch compiled.contents {
    | Some(result) => result
    | None =>
      let result = ContentCompiler.compileMergedContent(catalogs, source)
      compiled.contents = Some(result)
      result
    }
  lazyFields(
    {catalogs: catalogs},
    {
      messageContract: getter(() => compile().messageContract),
      timeline: getter(() => compile().timeline),
    },
  )
}
