@module("./en.toml?raw") external english: string = "default"
@module("./ko.toml?raw") external korean: string = "default"

let catalogs = ref(None)
let readGlobalCatalogs = () =>
  switch catalogs.contents {
  | Some(catalogs) => catalogs
  | None =>
    let result = ContentCatalog.readCatalogs({en: english, ko: korean})
    catalogs := Some(result)
    result
  }
