type choice = {value: string, label: string, lang?: string, unavailable?: string}

let labelFor = (choice: choice) => <span lang=?{choice.lang}> {React.string(choice.label)} </span>

@react.component
let make = (
  ~id: string,
  ~value: string,
  ~choices: array<choice>,
  ~change: string => unit,
  ~className="",
  ~disabled=false,
  ~description: option<string>=?,
  ~invalid: option<bool>=?,
  ~fallback: option<string>=?,
) => {
  let selected = choices->Array.find(choice => choice.value == value)
  let onValueChange = next =>
    switch next->Nullable.toOption {
    | Some(value) => change(value)
    | None => ()
    }

  <BaseSelect.Root value disabled onValueChange>
    <BaseSelect.Trigger
      id
      render={<button
        type_="button"
        ariaDescribedby=?description
        ariaInvalid=?{invalid->Option.map(value => value ? #"true" : #"false")}
      />}
      className={"flex min-h-8 w-max max-w-full min-w-[min(8rem,100%)] items-center justify-between gap-2 whitespace-normal rounded-md border border-input px-2.5 py-1 text-sm shadow-xs focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50 " ++
      className}
    >
      {switch selected {
      | Some(choice) => labelFor(choice)
      | None => React.string(fallback->Option.getOr(value))
      }}
      <span
        ariaHidden=true className="size-2 shrink-0 -translate-y-0.5 rotate-45 border-r border-b"
      />
    </BaseSelect.Trigger>
    <BaseSelect.Portal>
      <BaseSelect.Positioner className="z-50" sideOffset=4 alignItemWithTrigger=false>
        <BaseSelect.Popup
          className="max-h-(--available-height) max-w-[calc(100vw-1rem)] min-w-(--anchor-width) overflow-y-auto rounded-md border bg-popover p-1 text-popover-foreground shadow-md"
        >
          {choices
          ->Array.map(choice => {
            let reasonId = id ++ "-" ++ choice.value ++ "-reason"
            let description = choice.unavailable->Option.map(_ => reasonId)
            <BaseSelect.Item
              key={choice.value}
              value={choice.value}
              label={choice.label}
              disabled={choice.unavailable->Option.isSome}
              render={<div ariaLabel={choice.label} ariaDescribedby=?description />}
              className="cursor-default rounded-sm px-2 py-1.5 text-sm whitespace-normal outline-none data-highlighted:bg-accent data-highlighted:text-accent-foreground data-selected:font-semibold data-disabled:opacity-60"
            >
              {labelFor(choice)}
              {switch choice.unavailable {
              | Some(reason) =>
                <span id=reasonId className="block text-xs"> {React.string(reason)} </span>
              | None => React.null
              }}
            </BaseSelect.Item>
          })
          ->React.array}
        </BaseSelect.Popup>
      </BaseSelect.Positioner>
    </BaseSelect.Portal>
  </BaseSelect.Root>
}

module Row = {
  @react.component
  let make = (~id, ~label, ~value, ~choices, ~change) =>
    <div className="flex flex-wrap items-center justify-between gap-x-3 gap-y-1 border-b py-2">
      <label htmlFor=id className="text-sm"> {React.string(label)} </label>
      {make({id, value, choices, change})}
    </div>
}
