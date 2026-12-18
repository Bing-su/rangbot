type page = {
  id: string,
  label: string,
  icon?: BaseTabs.element,
  content: BaseTabs.element,
  panelClass: string,
}

@react.component
let make = (
  ~selected: string,
  ~select: string => unit,
  ~label: string,
  ~pages: array<page>,
  ~intro: option<BaseTabs.element>,
  ~border: bool,
) => {
  let onValueChange = value => value->Nullable.toOption->Option.forEach(select)
  let listClass = "inline-flex w-fit max-w-full flex-wrap items-center justify-start gap-1 px-[3px] py-[3px]"
  <BaseTabs.Root
    value=selected orientation="horizontal" onValueChange className="flex flex-col gap-2"
  >
    <BaseTabs.List
      render={<div ariaLabel=label />}
      activateOnFocus=true
      className={border ? listClass ++ " border-b" : listClass}
    >
      {pages
      ->Array.map(page =>
        <BaseTabs.Tab
          key={page.id}
          value={page.id}
          render={<button type_="button" />}
          className="relative inline-flex flex-1 items-center justify-center gap-1.5 rounded-md border border-transparent px-2 py-1 text-sm font-medium whitespace-nowrap text-foreground/60 transition-colors after:absolute after:inset-x-0 after:-bottom-1 after:h-0.5 after:bg-foreground after:opacity-0 hover:text-foreground focus-visible:ring-2 focus-visible:ring-ring focus-visible:outline-none data-active:text-foreground data-active:after:opacity-100"
        >
          {page.icon->Option.getOr(React.null)}
          {React.string(page.label)}
        </BaseTabs.Tab>
      )
      ->React.array}
    </BaseTabs.List>
    {intro->Option.getOr(React.null)}
    {pages
    ->Array.map(page =>
      <BaseTabs.Panel
        key={page.id} value={page.id} className={"flex-1 text-sm outline-none " ++ page.panelClass}
      >
        {page.content}
      </BaseTabs.Panel>
    )
    ->React.array}
  </BaseTabs.Root>
}
