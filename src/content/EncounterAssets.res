type catalogs = ContentCatalog.catalogs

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
  ContentCompiler.lazyContent(
    catalogs,
    ~messageContract=() => ContentMessages.messageContract(catalogs),
    ~timeline=() => ContentCompiler.compileTimeline(catalogs, source),
  )
}
