open TimelinePreferences

type options = TimelinePreferences.options

@send external localeNumber: int => string = "toLocaleString"

let motionId = value =>
  switch value {
  | Off => "none"
  | Reduced => "reduced"
  | Brief => "brief"
  | Smooth => "smooth"
  }

let decimalsId = value =>
  switch value {
  | Always => "always"
  | Imminent => "imminent"
  }

type row = {
  id: string,
  label: string,
  value: string,
  choices: array<SettingSelect.choice>,
  change: string => unit,
}

let row = (~key, ~text, ~value, ~values, ~id, ~describe, ~change) => {
  let translated = values->Array.map((value): SettingSelect.choice => {
    value: id(value),
    label: describe(value),
  })
  {
    id: "timeline-" ++ key,
    label: text("overlay.timeline.preferences." ++ key),
    value: id(value),
    choices: translated,
    change: selected => values->Array.find(value => id(value) == selected)->Option.forEach(change),
  }
}

let numberRow = (~key, ~text, ~value, ~values, ~change) =>
  row(
    ~key,
    ~text,
    ~value,
    ~values,
    ~id=value => Int.toString(value),
    ~describe=value => localeNumber(value),
    ~change,
  )

let translatedRow = (~key, ~text, ~value, ~values, ~id, ~change) =>
  row(
    ~key,
    ~text,
    ~value,
    ~values,
    ~id,
    ~describe=value => text("overlay.timeline.preferences." ++ id(value)),
    ~change,
  )

@react.component
let make = (~value: options, ~change: options => unit, ~text: string => string) => {
  let rows = [
    numberRow(~key="fps", ~text, ~value=value.fps, ~values=choices.fps, ~change=fps =>
      change({...value, fps})
    ),
    translatedRow(
      ~key="motion",
      ~text,
      ~value=value.motion,
      ~values=choices.motion,
      ~id=motionId,
      ~change=motion => change({...value, motion}),
    ),
    numberRow(
      ~key="history",
      ~text,
      ~value=value.history,
      ~values=choices.history,
      ~change=history => change({...value, history}),
    ),
    numberRow(
      ~key="progressSeconds",
      ~text,
      ~value=value.progressSeconds,
      ~values=choices.progressSeconds,
      ~change=progressSeconds => change({...value, progressSeconds}),
    ),
    translatedRow(
      ~key="decimals",
      ~text,
      ~value=value.decimals,
      ~values=choices.decimals,
      ~id=decimalsId,
      ~change=decimals => change({...value, decimals}),
    ),
  ]
  <BaseAccordion.Root>
    <BaseAccordion.Item value="advanced">
      <BaseAccordion.Header render={<h4 />}>
        <BaseAccordion.Trigger
          className="group flex w-full items-start justify-between rounded-md border border-transparent py-4 text-left text-sm font-medium outline-none hover:underline focus-visible:ring-2 focus-visible:ring-ring"
        >
          {React.string(text("overlay.timeline.preferences.advanced"))}
          <span
            ariaHidden=true
            className="mt-1.5 mr-1 size-2 rotate-45 border-r border-b text-muted-foreground group-data-panel-open:rotate-[225deg]"
          />
        </BaseAccordion.Trigger>
      </BaseAccordion.Header>
      <BaseAccordion.Panel className="pb-4 text-sm">
        {rows
        ->Array.map(row =>
          <SettingSelect.Row
            key={row.id}
            id={row.id}
            label={row.label}
            value={row.value}
            choices={row.choices}
            change={row.change}
          />
        )
        ->React.array}
        <div className="flex items-center justify-between gap-3 border-b py-2">
          <label htmlFor="timeline-structure" className="text-sm">
            {React.string(text("overlay.timeline.preferences.structure"))}
          </label>
          <SwitchControl
            id="timeline-structure"
            checked={value.structure}
            change={structure => change({...value, structure})}
            disabled=false
            className=""
            description=None
            invalid=None
          />
        </div>
      </BaseAccordion.Panel>
    </BaseAccordion.Item>
  </BaseAccordion.Root>
}
