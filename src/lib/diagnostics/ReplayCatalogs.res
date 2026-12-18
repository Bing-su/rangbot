type catalog = I18nextRuntime.instance
type t = Map.t<string, catalog>

let get = (catalogs, id) => catalogs->Map.get(id)
