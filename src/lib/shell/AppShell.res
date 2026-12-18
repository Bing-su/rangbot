type page = {
  id: string,
  label: string,
  icon: BaseTabs.element,
  content: option<BaseTabs.element>,
}

let links = pages =>
  pages
  ->Array.map(page =>
    <BaseTabs.Tab
      key={page.id}
      value={page.id}
      render={<button type_="button" ariaLabel={page.label} />}
      className="nav-item inline-flex items-center rounded-md text-sm font-medium outline-none focus-visible:ring-2 focus-visible:ring-ring"
    >
      {page.icon}
      <span className="nav-label"> {React.string(page.label)} </span>
    </BaseTabs.Tab>
  )
  ->React.array

@react.component
let make = (
  ~selected: string,
  ~select: string => unit,
  ~features: array<page>,
  ~management: array<page>,
  ~logo: string,
  ~label: string,
  ~statusIcon: BaseTabs.element,
  ~statusLabel: string,
  ~diagnosticsLabel: string,
  ~openConnectionDiagnostics: unit => unit,
) => {
  let onValueChange = value => value->Nullable.toOption->Option.forEach(select)
  <BaseTabs.Root
    value=selected
    orientation="vertical"
    onValueChange
    className="flex min-h-0 flex-1 gap-3 sm:gap-5"
  >
    <aside className="flex w-12 shrink-0 flex-col border-r pr-2 min-[720px]:w-36">
      <h1 className="mb-3 px-1">
        <img src=logo alt="Rangbot" className="size-9" />
      </h1>
      <BaseTabs.List
        render={<div ariaLabel=label />}
        activateOnFocus=true
        className="flex min-h-0 w-full flex-1 flex-col items-stretch justify-start gap-1 p-0"
      >
        <div className="min-h-0 flex-1 space-y-1 overflow-y-auto px-0.5"> {links(features)} </div>
        <div className="space-y-1 border-t px-0.5 pt-2"> {links(management)} </div>
      </BaseTabs.List>
      <div className="mt-2 border-t pt-2" ariaLive=#polite>
        <button
          type_="button"
          className="connection-link inline-flex min-h-9 w-full items-center justify-center gap-2 rounded-md px-1 text-left text-xs whitespace-normal outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring min-[720px]:justify-start"
          ariaLabel={diagnosticsLabel ++ " · " ++ statusLabel}
          onClick={_ => openConnectionDiagnostics()}
        >
          {statusIcon}
          <span className="nav-label"> {React.string(statusLabel)} </span>
        </button>
      </div>
    </aside>
    {Array.concat(features, management)
    ->Array.map(page =>
      <BaseTabs.Panel
        key={page.id}
        value={page.id}
        className="min-h-0 min-w-0 flex-1 overflow-y-auto text-sm outline-none"
      >
        {page.content->Option.getOr(React.null)}
      </BaseTabs.Panel>
    )
    ->React.array}
  </BaseTabs.Root>
}
