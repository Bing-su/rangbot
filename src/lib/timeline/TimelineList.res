type resizeObserver
@new external makeResizeObserver: (unit => unit) => resizeObserver = "ResizeObserver"
@send external observe: (resizeObserver, Dom.element) => unit = "observe"
@send external disconnect: resizeObserver => unit = "disconnect"
@get external clientWidth: Dom.element => int = "clientWidth"

let rows = (entries: array<TimelineLayout.entry>) =>
  entries
  ->Array.mapWithIndex((entry, index) =>
    <li
      key={Int.toString(index)}
      className="relative flex h-[22px] min-w-0 items-center justify-between gap-1 overflow-hidden rounded-[3px] bg-slate-800/75 px-1.5 text-xs leading-none text-slate-50"
    >
      {switch TimelineLayout.fraction(entry) {
      | Some(fill) =>
        <span
          ariaHidden=true
          className="absolute inset-y-0 left-0 bg-cyan-800/90"
          style={ReactDOMStyle._dictToStyle(dict{"width": Float.toString(fill *. 100.0) ++ "%"})}
        />
      | None => React.null
      }}
      <span lang=?{entry.lang} title={entry.label} className="relative min-w-0 truncate">
        {React.string(entry.label)}
      </span>
      {React.string(" ")}
      <span className="relative shrink-0 tabular-nums"> {React.string(entry.remaining)} </span>
    </li>
  )
  ->React.array

module BranchHeader = {
  @react.component
  let make = (~label, ~merge=false) =>
    <div className="flex h-[18px] items-center justify-center gap-2 text-[11px] text-slate-300">
      <span ariaHidden=true className="grow border-t border-dashed border-slate-500" />
      <svg
        role="img"
        ariaLabel=label
        className="size-3.5"
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        strokeWidth="2"
      >
        <circle cx="6" cy="6" r="3" />
        {if merge {
          <>
            <circle cx="18" cy="18" r="3" />
            <path d="M6 21V9a9 9 0 0 0 9 9" />
          </>
        } else {
          <>
            <circle cx="12" cy="18" r="3" />
            <circle cx="18" cy="6" r="3" />
            <path d="M18 9v2c0 .6-.4 1-1 1H7c-.6 0-1-.4-1-1V9M12 12v3" />
          </>
        }}
      </svg>
      <span ariaHidden=true className="grow border-t border-dashed border-slate-500" />
    </div>
}

@react.component
let make = (
  ~entries,
  ~label,
  ~alternatives=[],
  ~afterMerge=[],
  ~selectionLabel="",
  ~mergeLabel="",
) => {
  let list = React.useRef(Nullable.null)
  let (width, setWidth) = React.useState(() => 340)
  React.useLayoutEffect0(() =>
    switch list.current->Nullable.toOption {
    | None => None
    | Some(element) =>
      let measure = () => setWidth(_ => clientWidth(element))
      measure()
      let observer = makeResizeObserver(measure)
      observer->observe(element)
      Some(() => observer->disconnect)
    }
  )
  let visible = TimelineLayout.fit({entries, alternatives, afterMerge, width})
  <ol
    ref={ReactDOM.Ref.domRef(list)}
    ariaLabel=label
    className="w-[340px] max-w-full space-y-0.5 rounded-md bg-slate-950/90 p-1 text-slate-50"
  >
    {rows(visible.entries)}
    {if visible.alternatives->Array.length > 0 {
      <li>
        <BranchHeader label=selectionLabel />
        <div
          className={visible.columns == 2
            ? "grid grid-cols-2 gap-x-1 gap-y-0.5"
            : "grid grid-cols-1 gap-x-1 gap-y-0.5"}
        >
          {visible.alternatives
          ->Array.mapWithIndex((option, index) =>
            <ol
              key={Int.toString(index)}
              ariaLabel={option.label}
              className="min-w-0 space-y-0.5 border-l border-dashed border-slate-500 pl-1"
            >
              {rows(option.entries)}
            </ol>
          )
          ->React.array}
        </div>
      </li>
    } else {
      React.null
    }}
    {if visible.afterMerge->Array.length > 0 {
      <li>
        <BranchHeader label=mergeLabel merge=true />
        <ol ariaLabel=mergeLabel className="space-y-0.5"> {rows(visible.afterMerge)} </ol>
      </li>
    } else {
      React.null
    }}
  </ol>
}
