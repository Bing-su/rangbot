type delivery = {
  measure: TimelineDeliveryPanel.signal => promise<option<TimelineDelivery.delivery>>,
  translate: (string, TimelineDeliveryPanel.resultFields) => string,
  icon: BaseTabs.element,
}
type icons = {controls: SummerfordTraining.icons, expand: BaseTabs.element}

module Playback = {
  @react.component
  let make = (~presentation: SummerfordPort.presentation, ~label, ~icons) => {
    let current = React.useRef(presentation)
    let (port, _) = React.useState(() => SummerfordPort.create(() => current.current))
    React.useLayoutEffect1(() => {
      current.current = presentation
      None
    }, [presentation])
    <SummerfordTraining port label contentLanguage={presentation.contentLanguage} icons />
  }
}

@react.component
let make = (
  ~disabled,
  ~canMeasure,
  ~presentation: SummerfordPort.presentation,
  ~label,
  ~icons: icons,
  ~delivery: delivery,
) => {
  let (open_, setOpen) = React.useState(() => false)
  <BaseAccordion.Root onValueChange={items => setOpen(_ => items->Array.includes("training"))}>
    <BaseAccordion.Item value="training" disabled>
      <BaseAccordion.Header render={<h3 />}>
        <BaseAccordion.Trigger
          className="group flex w-full items-center justify-between rounded-md py-4 text-left text-sm font-medium outline-none hover:underline focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50"
        >
          {React.string(label("training.title"))}
          <span ariaHidden=true className="group-data-panel-open:rotate-180"> {icons.expand} </span>
        </BaseAccordion.Trigger>
      </BaseAccordion.Header>
      <BaseAccordion.Panel className="pb-4 text-sm">
        {if open_ && !disabled {
          <>
            <Playback presentation label icons={icons.controls} />
            {if canMeasure {
              <TimelineDeliveryPanel
                measure={delivery.measure}
                label
                translate={delivery.translate}
                language={presentation.uiLanguage}
                icon={delivery.icon}
              />
            } else {
              React.null
            }}
          </>
        } else {
          React.null
        }}
      </BaseAccordion.Panel>
    </BaseAccordion.Item>
  </BaseAccordion.Root>
}
