type numberFormat
type packetLabel = {packet: string}
type count = {count: int}

@new @scope("Intl") external numberFormat: string => numberFormat = "NumberFormat"
@send external formatNumber: (numberFormat, float) => string = "format"
@send
external packetText: (LocalizedText.t, Nullable.t<unit>, string, packetLabel) => string = "call"
@send external countText: (LocalizedText.t, Nullable.t<unit>, string, count) => string = "call"
@send
external summaryText: (LocalizedText.t, Nullable.t<unit>, string, PacketCapture.summary) => string =
  "call"
@send
external sampleText: (
  LocalizedText.t,
  Nullable.t<unit>,
  string,
  PacketCapture.sampleCount,
) => string = "call"

type icons = {
  receive: BaseTabs.element,
  expand: BaseTabs.element,
  help: BaseTabs.element,
  start: BaseTabs.element,
  save: BaseTabs.element,
  stop: BaseTabs.element,
  discard: BaseTabs.element,
  replay: BaseTabs.element,
}

let control = "inline-flex min-h-8 items-center justify-center gap-2 rounded-md px-2 text-sm font-medium outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50"
let outline = control ++ " border"

let stateLabel = (status, text) => {
  let id = PacketCapture.statusId(status)
  DiagnosticEvidence.withStatus(
    "span",
    {
      "data-status": id,
      "className": PacketCapture.issue(status) ? "font-semibold" : "text-muted-foreground",
    },
    React.string(text("packetCapture.layoutStatus." ++ id)),
  )
}

let layoutLength = (layout: PacketCapture.layout) => {
  let actual = switch layout.lastMismatchBytes->Nullable.toOption {
  | Some(bytes) => Int.toString(bytes)
  | None =>
    layout.actualPayloadBytes
    ->Nullable.toOption
    ->Option.map(value => Int.toString(value))
    ->Option.getOr("—")
  }
  "≥" ++ Int.toString(layout.minimumPayloadBytes) ++ " → " ++ actual ++ " B"
}

let rowLength = (layouts: array<PacketCapture.layout>) =>
  switch layouts {
  | [layout] => layoutLength(layout)
  | [] => "—"
  | layouts =>
    Int.toString(layouts->Array.filter(layout => layout.received > 0.0)->Array.length) ++
    "/" ++
    Int.toString(layouts->Array.length)
  }

module InfoPopover = {
  @react.component
  let make = (~name, ~label, ~title, ~size, ~className, ~trigger, ~children) =>
    <BasePopover.Root>
      <BasePopover.Trigger render={<button type_="button" ariaLabel=name />} className>
        {trigger}
      </BasePopover.Trigger>
      <BasePopover.Portal>
        <BasePopover.Positioner align="end" sideOffset=4 collisionPadding=12 className="z-50">
          <BasePopover.Popup
            render={<div role="dialog" ariaLabel=label />}
            className={size ++ " max-w-[calc(100vw-1.5rem)] space-y-2 rounded-md border bg-popover p-3 text-start text-popover-foreground shadow-md outline-none"}
          >
            <h3 className="text-sm font-semibold"> {React.string(title)} </h3>
            {children}
          </BasePopover.Popup>
        </BasePopover.Positioner>
      </BasePopover.Portal>
    </BasePopover.Root>
}

module Decoders = {
  @react.component
  let make = (~row: PacketCapture.row, ~label, ~text, ~expand) =>
    <BaseAccordion.Root>
      <BaseAccordion.Item value={row.group}>
        <BaseAccordion.Header render={<div />}>
          <BaseAccordion.Trigger
            className="group inline-flex min-w-0 flex-wrap items-center gap-1 rounded-md text-left leading-normal wrap-anywhere outline-none hover:underline focus-visible:ring-2 focus-visible:ring-ring"
          >
            {React.string(label)}
            <span ariaHidden=true className="group-data-panel-open:rotate-180"> {expand} </span>
          </BaseAccordion.Trigger>
        </BaseAccordion.Header>
        <BaseAccordion.Panel className="pb-0">
          <ul className="mt-1 space-y-1 text-xs font-normal text-muted-foreground">
            {row.layouts
            ->Array.map(layout => {
              let opcode = Int.toString(layout.opcode, ~radix=16)->String.toUpperCase
              let status = layout->PacketCapture.layoutStatus->PacketCapture.statusId
              <li key={layout.family}>
                <code> {React.string(layout.family)} </code>
                {React.string(
                  " · 0x" ++
                  opcode ++
                  " · " ++
                  layoutLength(layout) ++
                  " · " ++
                  Float.toString(layout.received) ++
                  " · " ++
                  text("packetCapture.layoutStatus." ++ status),
                )}
              </li>
            })
            ->React.array}
          </ul>
        </BaseAccordion.Panel>
      </BaseAccordion.Item>
    </BaseAccordion.Root>
}

module Samples = {
  @react.component
  let make = (~row: PacketCapture.row, ~label, ~translate, ~text, ~numbers, ~expand) => {
    let description = text("packetCapture.samples") ++ " · " ++ label
    let caption =
      row.status == CaptureOnly
        ? formatNumber(numbers, row.sampleCount.matching)
        : sampleText(translate, Nullable.null, "packetCapture.sampleCount", row.sampleCount)
    <InfoPopover
      name=description
      label=description
      title=label
      size="w-80"
      className="inline-flex h-5 w-full items-center justify-start gap-2 rounded-md p-0 text-xs font-normal outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring"
      trigger={<>
        {DiagnosticEvidence.withStatus(
          "span",
          {
            "data-status": row.sampleCount.mismatched > 0.0 ? "error" : "healthy",
            "className": "whitespace-nowrap",
          },
          React.string(caption),
        )}
        <span className="ml-auto shrink-0"> {expand} </span>
      </>}
    >
      <ul className="space-y-1 text-xs">
        {row.samples
        ->Array.map(sample => {
          let caption = sample.captureOnly
            ? formatNumber(numbers, sample.matching)
            : sampleText(
                translate,
                Nullable.null,
                "packetCapture.sampleCount",
                {matching: sample.matching, mismatched: sample.mismatched},
              )
          <React.Fragment key={sample.family}>
            {DiagnosticEvidence.withStatus(
              "li",
              {
                "data-status": sample.mismatched > 0.0 ? "error" : "healthy",
                "className": "",
              },
              <>
                <code> {React.string(sample.family)} </code>
                {React.string(" · " ++ caption)}
              </>,
            )}
          </React.Fragment>
        })
        ->React.array}
      </ul>
    </InfoPopover>
  }
}

module Row = {
  @react.component
  let make = (
    ~row: PacketCapture.row,
    ~checked,
    ~disabled,
    ~change,
    ~translate,
    ~text,
    ~numbers,
    ~icons,
  ) => {
    let label = row.group == "MapEffectSingle" ? text("packetCapture.mapEffectSingle") : row.group
    let helpLabel = packetText(translate, Nullable.null, "packetCapture.helpLabel", {packet: label})
    let hasLayouts = row.layouts->Array.length > 0
    <tr className="border-b align-top hover:bg-muted/50">
      <td className="px-2 py-2">
        <BaseCheckbox
          label={packetText(
            translate,
            Nullable.null,
            "packetCapture.selectPacket",
            {packet: label},
          )}
          checked
          disabled={row.status == Unsupported || disabled}
          change
        />
      </td>
      <th scope="row" className="px-2 py-2 font-medium">
        <div className="grid grid-cols-[minmax(0,1fr)_auto] items-start gap-1">
          <div className="min-w-0">
            {hasLayouts
              ? <Decoders row label text expand={icons.expand} />
              : <span className="wrap-anywhere"> {React.string(label)} </span>}
          </div>
          <InfoPopover
            name=helpLabel
            label=helpLabel
            title=label
            size="w-72"
            className={control ++ " -mt-1.5 size-8 text-muted-foreground"}
            trigger={icons.help}
          >
            <p className="text-sm leading-relaxed">
              {React.string(
                DiagnosticEvidence.labelOr(
                  translate,
                  "packetCapture.help." ++ row.group,
                  text("packetCapture.helpUnavailable"),
                ),
              )}
            </p>
          </InfoPopover>
        </div>
        <div
          className="mt-0.5 flex flex-wrap items-center gap-x-2 gap-y-0.5 text-xs font-normal sm:hidden"
        >
          {stateLabel(row.status, text)}
          {hasLayouts
            ? <span className="inline-flex items-center gap-1 text-muted-foreground tabular-nums">
                {icons.receive}
                <span className="sr-only"> {React.string(text("packetCapture.received"))} </span>
                {React.string(formatNumber(numbers, row.received))}
              </span>
            : React.null}
        </div>
      </th>
      <td className="hidden px-2 py-2 text-right tabular-nums sm:table-cell">
        {React.string(hasLayouts ? formatNumber(numbers, row.received) : "—")}
      </td>
      <td className="hidden px-2 py-2 text-xs tabular-nums sm:table-cell">
        {React.string(rowLength(row.layouts))}
      </td>
      <td className="hidden px-2 py-2 text-xs sm:table-cell"> {stateLabel(row.status, text)} </td>
      <td className="px-2 py-2 text-xs tabular-nums">
        {row.samples->Array.length > 0
          ? <Samples row label translate text numbers expand={icons.expand} />
          : <span className="inline-flex h-5 items-center"> {React.string("—")} </span>}
      </td>
    </tr>
  }
}

module Discard = {
  @react.component
  let make = (~disabled, ~text, ~icon, ~discard) => {
    let label = text("packetCapture.discard")
    <BaseAlertDialog.Root>
      <BaseAlertDialog.Trigger
        disabled
        className={control ++ " size-9"}
        render={<button type_="button" title=label ariaLabel=label />}
      >
        {icon}
      </BaseAlertDialog.Trigger>
      <BaseAlertDialog.Portal>
        <BaseAlertDialog.Backdrop className="fixed inset-0 z-50 bg-black/50" />
        <BaseAlertDialog.Popup
          className="fixed top-1/2 left-1/2 z-50 grid w-[min(28rem,calc(100vw-2rem))] -translate-x-1/2 -translate-y-1/2 gap-4 rounded-lg border bg-background p-5 text-sm shadow-lg outline-none"
        >
          <BaseAlertDialog.Title className="text-base font-semibold">
            {React.string(label)}
          </BaseAlertDialog.Title>
          <BaseAlertDialog.Description className="text-muted-foreground">
            {React.string(text("packetCapture.discardConfirm"))}
          </BaseAlertDialog.Description>
          <div className="flex justify-end gap-2">
            <BaseAlertDialog.Close className=outline>
              {React.string(text("common.cancel"))}
            </BaseAlertDialog.Close>
            <BaseAlertDialog.Close
              className={control ++ " bg-destructive text-white hover:bg-destructive/90"}
              onClick=discard
            >
              {React.string(label)}
            </BaseAlertDialog.Close>
          </div>
        </BaseAlertDialog.Popup>
      </BaseAlertDialog.Portal>
    </BaseAlertDialog.Root>
  }
}

type selection = {inventory: option<PacketCapture.inventory>, selected: array<string>}

@react.component
let make = (
  ~translate: LocalizedText.t,
  ~language: string,
  ~showDiagnostics: unit => unit,
  ~icons: icons,
) => {
  let (selection, setSelection) = React.useState(() => {inventory: None, selected: []})
  let (replayStatus, setReplayStatus) = React.useState(() => "Idle")
  let (commandFailed, setCommandFailed) = React.useState(() => false)
  let send = command => {
    let ok = HostClient.hostClient.requestPacketCapture(command)
    setCommandFailed(_ => !ok)
  }
  React.useLayoutEffect0(() => {
    let unsubscribe = HostClient.hostClient.listenPacketCapture(
      next => {
        setSelection(previous => {
          inventory: Some(next),
          selected: PacketCapture.retainsSelection(previous.inventory, next)
            ? previous.selected
            : [],
        })
      },
      next => setReplayStatus(_ => next),
    )
    // A newly opened inventory requests its own snapshot even if the host has not changed.
    send(HostClient.Status)
    Some(unsubscribe)
  })

  let inventory = selection.inventory
  let status = inventory->Option.map(inventory => inventory.status)
  let hasSample = switch status {
  | Some("Recording" | "Ready" | "SaveFailed") => true
  | _ => false
  }
  let recording = status == Some("Recording")
  let canCapture =
    inventory->Option.flatMap(inventory => inventory.layouts->Nullable.toOption)->Option.isSome
  let rows = inventory->Option.map(PacketCapture.rows)->Option.getOr([])
  let selectable = rows->Array.filter(row => row.status != Unsupported)->Array.map(row => row.group)
  let selected = selection.selected
  let allSelected =
    selectable->Array.length > 0 && selectable->Array.length == selected->Array.length
  let start = () => {
    PacketCapture.startCapture(inventory, selected)->Option.forEach(ok =>
      setCommandFailed(_ => !ok)
    )
  }
  let change = (group, checked) =>
    setSelection(previous => {
      let selected = checked
        ? previous.selected->Array.concat([group])
        : previous.selected->Array.filter(value => value != group)
      {...previous, selected}
    })
  let selectAll = checked =>
    setSelection(previous => {...previous, selected: checked ? selectable : []})
  let numbers = React.useMemo1(() => numberFormat(language), [language])
  let text = key => LocalizedText.text(translate, key)
  let startLabel = if hasSample {
    recording ? "packetCapture.stopAndSave" : "packetCapture.save"
  } else {
    "packetCapture.start"
  }
  let stopLabel = text("packetCapture.stop")
  let statusText = switch status {
  | None => text("packetCapture.waitingForStatus")
  | Some("Idle") => ""
  | Some(status) => text("packetCapture.status." ++ status)
  }
  let th = (key, className) =>
    <th scope="col" className={className ++ " px-2 py-2"}>
      {React.string(text("packetCapture." ++ key))}
    </th>
  <div className="space-y-5 text-sm">
    <section className="space-y-2.5" ariaLabelledby="packet-capture-title">
      <h2 id="packet-capture-title" className="sr-only">
        {React.string(text("packetCapture.title"))}
      </h2>
      {inventory
      ->Option.map(inventory =>
        <div
          className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1 text-xs text-muted-foreground"
        >
          <p className="font-medium text-foreground tabular-nums">
            {React.string(
              inventory.region->Nullable.toOption->Option.getOr("—") ++
              " · " ++
              inventory.build->Nullable.toOption->Option.getOr("—"),
            )}
          </p>
          <p>
            {React.string(
              canCapture
                ? summaryText(
                    translate,
                    Nullable.null,
                    "packetCapture.summary",
                    PacketCapture.summary(rows),
                  )
                : text("packetCapture.profile.ProfileUnavailable"),
            )}
          </p>
        </div>
      )
      ->Option.getOr(React.null)}
      <p role="status" className="min-h-5 text-sm text-muted-foreground">
        {React.string(statusText)}
      </p>
      {status->Option.isNone
        ? <BaseButton className=outline onClick=showDiagnostics>
            {React.string(text("navigation.diagnostics"))}
          </BaseButton>
        : React.null}
      <div className="flex flex-wrap items-center gap-2">
        <BaseButton
          className={control ++ " w-52 max-w-full min-h-9 bg-primary text-xs text-primary-foreground hover:bg-primary/90 sm:text-sm"}
          disabled={!hasSample && (selected->Array.length == 0 || !canCapture)}
          onClick={() => hasSample ? send(HostClient.Save) : start()}
        >
          {hasSample ? icons.save : icons.start}
          {React.string(text(startLabel))}
        </BaseButton>
        <BaseButton
          className={outline ++ " size-9"}
          disabled={!recording}
          onClick={() => send(HostClient.Stop)}
          render={<button type_="button" title=stopLabel ariaLabel=stopLabel />}
        >
          {icons.stop}
        </BaseButton>
        <Discard
          disabled={!hasSample} text icon={icons.discard} discard={() => send(HostClient.Discard)}
        />
        <span className="min-w-20 text-xs text-muted-foreground">
          {React.string(
            countText(
              translate,
              Nullable.null,
              "packetCapture.selected",
              {count: selected->Array.length},
            ),
          )}
        </span>
      </div>
      <p className="text-xs text-muted-foreground">
        {React.string(text("packetCapture.privacy"))}
      </p>
      {if inventory->Option.isSome {
        <div className="max-h-[55svh] overflow-auto">
          <table className="w-full min-w-3xl table-fixed border-collapse text-left text-sm">
            <caption className="sr-only"> {React.string(text("packetCapture.inventory"))} </caption>
            <thead
              className="sticky top-0 z-10 border-y bg-background text-xs text-muted-foreground"
            >
              <tr>
                <th scope="col" className="w-9 px-2 py-2">
                  <BaseCheckbox
                    label={text(
                      allSelected ? "packetCapture.clearSelection" : "packetCapture.selectAll",
                    )}
                    checked=allSelected
                    indeterminate={selected->Array.length > 0 && !allSelected}
                    disabled={selectable->Array.length == 0 || hasSample}
                    change=selectAll
                  />
                </th>
                {th("packet", "")}
                {th("received", "hidden w-16 text-right sm:table-cell")}
                {th("length", "hidden w-28 sm:table-cell")}
                {th("state", "hidden w-40 sm:table-cell")}
                {th("samples", "w-56")}
              </tr>
            </thead>
            <tbody>
              {rows
              ->Array.map(row =>
                <Row
                  key={row.group}
                  row
                  checked={selected->Array.includes(row.group)}
                  disabled=hasSample
                  change={checked => change(row.group, checked)}
                  translate
                  text
                  numbers
                  icons
                />
              )
              ->React.array}
            </tbody>
          </table>
        </div>
      } else {
        React.null
      }}
    </section>
    <section ariaLabel={text("packetCapture.replay")}>
      <div className="flex flex-wrap items-center gap-2">
        <BaseButton
          className=outline
          disabled={status->Option.isNone || replayStatus == "Running"}
          onClick={() => send(HostClient.Replay)}
        >
          {icons.replay}
          {React.string(text("packetCapture.replay"))}
        </BaseButton>
        <span role="status">
          {React.string(
            replayStatus == "Idle" ? "" : text("packetCapture.replayStatus." ++ replayStatus),
          )}
        </span>
      </div>
    </section>
    {commandFailed
      ? <p role="alert" className="text-destructive">
          {React.string(text("packetCapture.commandFailed"))}
        </p>
      : React.null}
  </div>
}
