type search
@val @scope("location") external searchString: string = "search"
@new external parseSearch: string => search = "URLSearchParams"
@send external has: (search, string) => bool = "has"
@send external parameter: (search, string) => Null.t<string> = "get"
let query = () => parseSearch(searchString)
let get = (query, key) => parameter(query, key)->Null.toOption
let element = (selector, missing) =>
  switch ReactDOM.querySelector(selector) {
  | Some(target) => target
  | None => JsError.throwWithMessage(missing)
  }
let mount = content =>
  ReactDOM.Client.Root.render(
    ReactDOM.Client.createRoot(element("#app", "Test root not found")),
    content,
  )
