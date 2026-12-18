open ZodSchema

type provider = {
  edition: string,
  api: string,
  languages: array<string>,
  schema?: string,
}
type version = {key: string, names: array<string>}
type versions = {versions: array<version>}
type jobFields = {@as("Name") name: string, @as("Role") role: float}
type placeName = {@as("Name") name: string}
type linkedPlace = {fields: placeName}
type zoneFields = {@as("PlaceName") place: linkedPlace}
type row<'fields> = {@as("row_id") id: float, fields: 'fields}
type page<'fields> = {schema: string, version: string, rows: array<row<'fields>>}
type request = {
  api: string,
  language: string,
  version: string,
  schema?: string,
}
type resource<'row> = {schema: string, rows: array<'row>}
type job = {id: float, name: string, role: float}
type zone = {id: float, name: string}
type locale = {language: string, jobs: resource<job>, zones: resource<zone>}
type snapshot = {edition: string, api: string, version: string, locales: array<locale>}
type document<'row> = {
  edition: string,
  api: string,
  version: string,
  language: string,
  schema: string,
  rows: array<'row>,
}
type file = {name: string, data: string}

type url
type parameters
type signal
type response = {ok: bool, status: int}
@new external url: string => url = "URL"
@new external relativeUrl: (string, string) => url = "URL"
@get external parameters: url => parameters = "searchParams"
@send external set: (parameters, string, string) => unit = "set"
@val external showUrl: url => string = "String"
@val @scope("AbortSignal") external timeout: int => signal = "timeout"
@val external request: (url, {"signal": signal}) => promise<response> = "fetch"
@send external body: response => promise<string> = "text"
@send external jsonBody: response => promise<JSON.t> = "json"
@module("node:url") external fileURLToPath: url => string = "fileURLToPath"
@module("node:path") external join: (string, string) => string = "join"
@module("node:fs/promises") external temporary: string => promise<string> = "mkdtemp"
@module("node:fs/promises")
external mkdir: (string, ~options: {"recursive": bool}=?) => promise<unit> = "mkdir"
@module("node:fs/promises") external write: (string, string) => promise<unit> = "writeFile"
@module("node:fs/promises") external rename: (string, string) => promise<unit> = "rename"
@module("node:fs/promises")
external remove: (string, {"recursive": bool, "force": bool}) => promise<unit> = "rm"
@module("node:child_process")
external execFile: (string, array<string>, Nullable.t<JsError.t> => unit) => unit = "execFile"
@val @scope("JSON") external pretty: ('data, @as(json`null`) _, @as(2) _) => string = "stringify"
@val @scope(("process", "stdout")) external stdout: string => unit = "write"
@val external moduleUrl: string = "import.meta.url"
@val external main: bool = "import.meta.main"
external asException: JsError.t => exn = "%identity"

let providers: array<provider> = [
  {edition: "global", api: "https://v2.xivapi.com/api", languages: ["en", "ja", "de", "fr"]},
  {edition: "cn", api: "https://boilmaster-chs.augenfrosch.dev/api", languages: ["chs"]},
  {edition: "kr", api: "https://boilmaster-ko.augenfrosch.dev/api", languages: ["ko"]},
  {
    edition: "tw",
    api: "https://boilmaster-tc.augenfrosch.dev/api",
    languages: ["tc"],
    // The Taiwan client uses a different sheet layout from the default provider schema.
    schema: "exdschema@2:rev:cc92abc",
  },
]
let nonempty = text()->minText(1)
let versionList: t<versions> = object({
  "versions": array(object({"key": nonempty, "names": array(text())})),
})
let id = finiteNumber()->integral->nonnegativeFloat
let jobFields: t<jobFields> = object({"Name": text(), "Role": id})
let zoneFields: t<zoneFields> = object({
  "PlaceName": object({"fields": object({"Name": text()})}),
})

let readJson = async (url, schema) => {
  let response = await request(url, {"signal": timeout(45000)})
  if !response.ok {
    let error = await body(response)
    JsError.throwWithMessage(
      showUrl(url) ++ ": HTTP " ++ Int.toString(response.status) ++ " " ++ error,
    )
  }
  parse(schema, await jsonBody(response))
}

let sheetUrl = (request: request, sheet, fields) => {
  let url = url(request.api ++ "/sheet/" ++ sheet)
  let query = parameters(url)
  query->set("language", request.language)
  query->set("version", request.version)
  query->set("fields", fields)
  query->set("limit", "500")
  request.schema->Option.forEach(schema => query->set("schema", schema))
  url
}

let readSheet = async (request, sheet, fields, fieldSchema) => {
  let pageSchema: t<page<'fields>> = object({
    "schema": nonempty,
    "version": nonempty,
    "rows": array(object({"row_id": id, "fields": fieldSchema})),
  })
  let url = sheetUrl(request, sheet, fields)
  let rows = []
  let rec collect = async (previousId, schema) => {
    let page = await readJson(url, pageSchema)
    let schema = schema->Option.getOr(page.schema)
    if page.version != request.version || page.schema != schema {
      JsError.throwWithMessage("Source version or schema changed while reading " ++ showUrl(url))
    }
    let previousId = page.rows->Array.reduce(previousId, (previousId, row) => {
      if row.id <= previousId {
        JsError.throwWithMessage(
          "Unexpected row order at " ++ Float.toString(row.id) ++ " in " ++ showUrl(url),
        )
      }
      rows->Array.push(row)
      row.id
    })

    // Providers may cap page size. Continue to the first empty page.
    if page.rows->Array.length == 0 {
      if rows->Array.length == 0 {
        JsError.throwWithMessage("Empty resource sheet: " ++ showUrl(url))
      }
      {schema, rows}
    } else {
      parameters(url)->set("after", Float.toString(previousId))
      await collect(previousId, Some(schema))
    }
  }
  await collect(-1.0, None)
}

let readLocale = async (provider: provider, version, language): locale => {
  let request = {api: provider.api, language, version, schema: ?provider.schema}
  let (jobs, zones) = await Promise.all2((
    readSheet(request, "ClassJob", "Name,Role", jobFields),
    readSheet(request, "TerritoryType", "PlaceName.Name", zoneFields),
  ))
  {
    language,
    jobs: {
      schema: jobs.schema,
      rows: jobs.rows->Array.map((row: row<jobFields>) => {
        id: row.id,
        name: row.fields.name,
        role: row.fields.role,
      }),
    },
    zones: {
      schema: zones.schema,
      rows: zones.rows->Array.map((row: row<zoneFields>) => {
        id: row.id,
        name: row.fields.place.fields.name,
      }),
    },
  }
}

let readSnapshot = async (provider: provider): snapshot => {
  let {versions} = await readJson(url(provider.api ++ "/version"), versionList)
  let latest = switch versions->Array.find(version => version.names->Array.includes("latest")) {
  | Some(version) => version.key
  | None => JsError.throwWithMessage("No latest version at " ++ provider.api)
  }
  let locales = await provider.languages->Array.map(readLocale(provider, latest, _))->Promise.all
  {edition: provider.edition, api: provider.api, version: latest, locales}
}

let makeFile = (snapshot: snapshot, language, kind, resource: resource<'row>): file => {
  let contents: document<'row> = {
    edition: snapshot.edition,
    api: snapshot.api,
    version: snapshot.version,
    language,
    schema: resource.schema,
    rows: resource.rows,
  }
  {
    name: join(kind, snapshot.edition ++ "-" ++ language ++ ".json"),
    data: pretty(contents) ++ "\n",
  }
}
let editFiles = snapshots =>
  snapshots->Array.flatMap(snapshot =>
    snapshot.locales->Array.flatMap(locale => [
      makeFile(snapshot, locale.language, "jobs", locale.jobs),
      makeFile(snapshot, locale.language, "zones", locale.zones),
    ])
  )
let format = files =>
  Promise.make((resolve, reject) =>
    execFile("vp", ["fmt"]->Array.concat(files), error =>
      switch error->Nullable.toOption {
      | Some(error) => reject(asException(error))
      | None => resolve()
      }
    )
  )

let publish = async (destination, files) => {
  let staging = await temporary(destination ++ "-")
  try {
    await mkdir(join(staging, "jobs"))
    await mkdir(join(staging, "zones"))
    for index in 0 to files->Array.length - 1 {
      let {name, data} = files->Array.getUnsafe(index)
      await write(join(staging, name), data)
    }
    // Wait for all staged files to be formatted before changing the destination.
    await format(files->Array.map(file => join(staging, file.name)))
    await mkdir(join(destination, "jobs"), ~options={"recursive": true})
    await mkdir(join(destination, "zones"), ~options={"recursive": true})
    for index in 0 to files->Array.length - 1 {
      let {name} = files->Array.getUnsafe(index)
      await rename(join(staging, name), join(destination, name))
    }
  } catch {
  | error =>
    await remove(staging, {"recursive": true, "force": true})
    throw(error)
  }
  await remove(staging, {"recursive": true, "force": true})
}

let run = async () => {
  let snapshots = await providers->Array.map(readSnapshot)->Promise.all
  let destination = fileURLToPath(relativeUrl("../src/resources/ffxiv/game-data", moduleUrl))
  await publish(destination, editFiles(snapshots))
  snapshots->Array.forEach(snapshot =>
    snapshot.locales->Array.forEach(locale => {
      let jobs = locale.jobs.rows->Array.length->Int.toString
      let zones = locale.zones.rows->Array.length->Int.toString
      stdout(
        snapshot.edition ++
        "/" ++
        locale.language ++
        " " ++
        snapshot.version ++
        ": " ++
        jobs ++
        " jobs, " ++
        zones ++ " zones\n",
      )
    })
  )
}

if main {
  await run()
}
