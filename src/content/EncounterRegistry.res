type registration = {...EncounterCompiler.registration, navigationPath: array<string>}
type metadata = EncounterCompiler.metadata
type factory = EncounterCompiler.factory
type encounter = EncounterCompiler.encounter

type navigation = {navigationPath: array<string>}
type getter<'value> = {get: unit => 'value, enumerable: bool, configurable: bool}
type accessors = {
  catalogs: getter<EncounterAssets.catalogs>,
  encounter: getter<encounter>,
}
@val @scope("Object")
external withNavigation: (dict<unit>, metadata, navigation) => registration = "assign"
@val @scope("Object")
external withAccessors: (registration, accessors) => registration = "defineProperties"

let directoryFor = path => path->String.slice(~start=0, ~end=path->String.lastIndexOf("/"))
let getter = get => {get, enumerable: true, configurable: true}

let registerEncounter = (path, input) =>
  switch EncounterCompiler.readFactory(EncounterCompiler.unknown(input)) {
  | None =>
    JsError.throwWithMessage("Expected an encounter exported with defineEncounter: " ++ path)
  | Some(factory) =>
    let directory = directoryFor(path)
    let assets = ref(None)
    let registration: ref<option<EncounterCompiler.registration>> = ref(None)
    let loadAssets = () =>
      switch assets.contents {
      | Some(compiled) => compiled
      | None =>
        let compiled = EncounterAssets.loadEncounterAssets(directory)
        assets.contents = Some(compiled)
        compiled
      }
    let boundEncounter = () =>
      switch registration.contents {
      | Some(bound) => bound.encounter
      | None =>
        let bound = EncounterCompiler.call(factory)(loadAssets())
        registration.contents = Some(bound)
        bound.encounter
      }
    let navigationPath =
      directory->String.slice(~start=String.length("./encounters/"))->String.split("/")
    let entry = withNavigation(
      Dict.make(),
      EncounterCompiler.metadata(factory),
      {navigationPath: navigationPath},
    )
    withAccessors(
      entry,
      {
        catalogs: getter(() => loadAssets().catalogs),
        encounter: getter(boundEncounter),
      },
    )
  }

// The Vite glob discovers compiled definitions. Field encounters can omit the timeline.
let encounters: dict<factory> = %raw(`import.meta.glob("./encounters/**/*Encounter.res.js", {
  eager: true,
  import: "encounter"
})`)

let registerAll = encounters => {
  let pathsById = Map.make()
  let directories = Set.make()
  encounters
  ->Dict.toArray
  ->Array.map(((path, input)) => {
    let directory = directoryFor(path)
    if directories->Set.has(directory) {
      JsError.throwWithMessage("Multiple encounter modules in " ++ directory)
    }
    directories->Set.add(directory)
    let entry = registerEncounter(path, input)
    switch pathsById->Map.get(entry.id) {
    | Some(previous) =>
      JsError.throwWithMessage(
        "Duplicate encounter ID " ++ entry.id ++ ": " ++ previous ++ " and " ++ path,
      )
    | None => pathsById->Map.set(entry.id, path)
    }
    entry
  })
}

let registry = registerAll(encounters)

type contentRoute = {id: string, zoneIds: option<array<string>>}
@val @scope("Object")
external bindRouteEncounter: (
  contentRoute,
  @as("encounter") _,
  getter<encounter>,
) => EncounterRouter.route = "defineProperty"
let lazyRoute = (id, zoneIds, get) => bindRouteEncounter({id, zoneIds}, getter(get))

let route = (entry: registration) => lazyRoute(entry.id, Some(entry.zoneIds), () => entry.encounter)
let routes = entries => entries->Array.map(route)
