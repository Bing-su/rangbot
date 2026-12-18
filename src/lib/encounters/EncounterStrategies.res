type choice = {
  value: string,
  labelKey: string,
  descriptionKey?: string,
  unavailableReasonKey?: string,
}

type optionKind = | @as("boolean") Toggle | @as("select") Select

type setting = {
  id: string,
  kind: optionKind,
  labelKey: string,
  groupId?: string,
  descriptionKey?: string,
  unavailableReasonKey?: string,
  choices?: array<choice>,
}

type settingGroup = {id?: string, labelKey?: string, descriptionKey?: string}
type configuration = {titleKey: string, groups: array<settingGroup>, options: array<setting>}

type registration = {id: string, settings?: configuration, navigationPath?: array<string>}

type entry = {
  id: string,
  configuration: configuration,
  name: string,
  terms: string,
  path: array<string>,
}
type rec group = {key: string, label: string, groups: array<group>, entries: array<entry>}
type contentTextOptions = {ns: string, keySeparator: bool, lng?: string}
type fallbackTextOptions = {defaultValue: string}

@send
external contentText: (LocalizedText.t, Nullable.t<unit>, string, contentTextOptions) => string =
  "call"

@send
external defaultText: (LocalizedText.t, Nullable.t<unit>, string, fallbackTextOptions) => string =
  "call"

@module("../../content/EncounterRegistry.res.js")
external registry: array<registration> = "registry"
@module("../../settings/ContentOptions.res.js")
external optionStorageKey: (string, string) => string = "optionStorageKey"
@module("../../settings/ContentOptions.res.js")
external optionValue: (setting, option<string>) => string = "optionValue"

@send external normalizeUnicode: (string, string) => string = "normalize"
@send external focus: Dom.element => unit = "focus"
@get external inputValue: {..} => string = "value"

let normalize = text =>
  text
  ->normalizeUnicode("NFKC")
  ->String.toLowerCase
  ->String.replaceRegExp(/[\\s_‐‑–—-]+/g, "")

let title = (translate, id, key, language) =>
  contentText(
    translate,
    Nullable.null,
    key,
    {ns: "content:" ++ id, keySeparator: false, lng: ?language},
  )

let groupName = (translate, key) =>
  defaultText(
    translate,
    Nullable.null,
    "combatSettings.groups." ++ key,
    {
      defaultValue: key->String.replaceAll("-", " "),
    },
  )

let entries = (registrations, translate) =>
  registrations->Array.filterMap(entry =>
    entry.settings->Option.map(configuration => {
      let name = title(translate, entry.id, configuration.titleKey, None)
      let route = entry.navigationPath->Option.getOr([])
      let path = route->Array.length == 0 ? ["other"] : route->Array.slice(~start=0, ~end=2)
      let terms =
        [
          name,
          entry.id,
          route->Array.get(route->Array.length - 1)->Option.getOr(""),
          title(translate, entry.id, configuration.titleKey, Some("ko")),
          title(translate, entry.id, configuration.titleKey, Some("en")),
        ]
        ->Array.map(normalize)
        ->Array.join(" ")
      {id: entry.id, configuration, name, path, terms}
    })
  )

let groups = (entries, groupName) => {
  let root = {key: "", label: "", groups: [], entries: []}
  entries->Array.forEach(entry => {
    let parent = entry.path->Array.reduce(root, (parent, part) => {
      let key = parent.key ++ "/" ++ part
      switch parent.groups->Array.find(group => group.key == key) {
      | Some(existing) => existing
      | None =>
        let group = {key, label: groupName(part), groups: [], entries: []}
        parent.groups->Array.push(group)
        group
      }
    })
    parent.entries->Array.push(entry)
  })
  root.groups
}

let groupsFor = entry => {
  let parent = ref("")
  entry.path->Array.map(part => {
    parent := parent.contents ++ "/" ++ part
    parent.contents
  })
}

type state = {triggerOptions: dict<string>, settingsFailed: bool, settingsApplyFailed: bool}

type icons = {
  chevron: BaseTabs.element,
  current: BaseTabs.element,
  list: BaseTabs.element,
  search: BaseTabs.element,
  clear: BaseTabs.element,
}

let button = "inline-flex min-h-8 items-center gap-2 rounded-md px-2 py-1 text-sm outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring"
let outline = button ++ " border justify-center"

module OptionControl = {
  @react.component
  let make = (~encounterId, ~setting: setting, ~state: state, ~change, ~translate, ~text) => {
    let key = optionStorageKey(encounterId, setting.id)
    let id = "option-" ++ key
    let descriptionId = id ++ "-description"
    let raw = state.triggerOptions->Dict.get(key)
    let (value, valid) = try (optionValue(setting, raw), true) catch {
    | _ => (raw->Option.getOr(""), false)
    }
    let local = key => title(translate, encounterId, key, None)
    let choices = setting.choices->Option.getOr([])
    let current = choices->Array.find(choice => choice.value == value)
    let selectedDescription = current->Option.flatMap(choice => choice.descriptionKey)
    let reason = switch setting.unavailableReasonKey {
    | Some(_) as reason => reason
    | None => current->Option.flatMap(choice => choice.unavailableReasonKey)
    }
    let change = value => change(encounterId, setting, value)
    let disabled = setting.unavailableReasonKey->Option.isSome
    let describe = key =>
      key->Option.map(key => <p> {React.string(local(key))} </p>)->Option.getOr(React.null)
    <div className="border-b py-4 last:border-b-0">
      <div className="flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between sm:gap-6">
        <label htmlFor=id className="text-sm font-medium">
          {React.string(local(setting.labelKey))}
        </label>
        {switch setting.kind {
        | Toggle =>
          <SwitchControl
            id
            checked={value == "true"}
            change={value => change(value ? "true" : "false")}
            disabled
            className=""
            description={Some(descriptionId)}
            invalid={Some(!valid)}
          />
        | Select =>
          <SettingSelect
            id
            value
            change
            disabled
            description=descriptionId
            invalid={!valid}
            fallback={text("combatSettings.invalidChoice")}
            className="min-h-9 w-full text-left sm:w-64 sm:shrink-0"
            choices={choices->Array.map((choice): SettingSelect.choice => {
              value: choice.value,
              label: local(choice.labelKey),
              unavailable: ?{choice.unavailableReasonKey->Option.map(local)},
            })}
          />
        }}
      </div>
      <div id=descriptionId className="mt-2 max-w-prose space-y-1 text-sm text-muted-foreground">
        {describe(setting.descriptionKey)}
        {describe(selectedDescription)}
        {describe(reason)}
        {!valid
          ? <p role="alert"> {React.string(text("combatSettings.invalidChoice"))} </p>
          : React.null}
      </div>
    </div>
  }
}

@react.component
let make = (
  ~state: state,
  ~registrations=registry,
  ~change: (string, setting, string) => unit,
  ~text: string => string,
  ~translate: LocalizedText.t,
  ~currentEncounterId: option<string>,
  ~icons: icons,
) => {
  let (selectedId, setSelectedId) = React.useState(() => None)
  let (openGroups, setOpenGroups) = React.useState(() => Dict.make())
  let (mobileOpen, setMobileOpen) = React.useState(() => false)
  let (search, setSearch) = React.useState(() => "")
  let (focusRequest, requestFocus) = React.useState(() => 0)
  let heading = React.useRef(Nullable.null)
  let searchBox = React.useRef(Nullable.null)
  let available = React.useMemo2(
    () => entries(registrations, translate),
    (registrations, translate),
  )
  let localGroup = key => groupName(translate, key)
  let navigation = React.useMemo1(() => groups(available, localGroup), [available])
  let current =
    currentEncounterId->Option.flatMap(id => available->Array.find(entry => entry.id == id))
  let selected = switch selectedId->Option.flatMap(id =>
    available->Array.find(entry => entry.id == id)
  ) {
  | Some(_) as selected => selected
  | None => available->Array.get(0)
  }
  let selectedGroups = selected->Option.map(groupsFor)->Option.getOr(["/07-dt"])
  let query = normalize(search)
  let matching = available->Array.filter(entry => entry.terms->String.includes(query))
  let choose = entry => {
    setSelectedId(_ => Some(entry.id))
    setOpenGroups(previous => {
      let next = previous->Dict.copy
      groupsFor(entry)->Array.forEach(key => next->Dict.set(key, true))
      next
    })
    setSearch(_ => "")
    setMobileOpen(_ => false)
    requestFocus(count => count + 1)
  }
  React.useLayoutEffect1(() => {
    if focusRequest > 0 {
      heading.current->Nullable.toOption->Option.forEach(focus)
    }
    None
  }, [focusRequest])

  let link = (entry, showPath) => {
    let active = selected->Option.map(current => current.id == entry.id)->Option.getOr(false)
    <BaseButton
      key={entry.id}
      className={button ++
      " h-auto w-full flex-col items-start gap-0 py-1.5 text-left whitespace-normal " ++ (
        active ? "bg-secondary" : ""
      )}
      render={<button type_="button" ariaCurrent=?{active ? Some(#"true") : None} />}
      onClick={() => choose(entry)}
    >
      <span> {React.string(entry.name)} </span>
      {showPath
        ? <span className="text-xs font-normal text-muted-foreground">
            {React.string(entry.path->Array.map(localGroup)->Array.join(" / "))}
          </span>
        : React.null}
    </BaseButton>
  }

  let rec groupList = list =>
    <ul className="space-y-0.5">
      {list
      ->Array.map(group => {
        let open_ =
          openGroups->Dict.get(group.key)->Option.getOr(selectedGroups->Array.includes(group.key))
        <li key={group.key}>
          <BaseButton
            className={button ++ " h-auto w-full justify-start px-1.5 text-left whitespace-normal"}
            render={<button type_="button" ariaExpanded=open_ />}
            onClick={() =>
              setOpenGroups(previous => {
                let next = previous->Dict.copy
                next->Dict.set(group.key, !open_)
                next
              })}
          >
            <span className={open_ ? "rotate-90" : ""}> {icons.chevron} </span>
            {React.string(group.label)}
          </BaseButton>
          {open_
            ? <div className="ml-3 border-l pl-1.5">
                {group.groups->Array.length > 0 ? groupList(group.groups) : React.null}
                {group.entries->Array.map(entry => link(entry, false))->React.array}
              </div>
            : React.null}
        </li>
      })
      ->React.array}
    </ul>
  let optionGroup = (entry: entry, group: settingGroup) => {
    let options = entry.configuration.options->Array.filter(option => option.groupId == group.id)
    let local = key => title(translate, entry.id, key, None)
    options->Array.length == 0
      ? React.null
      : <fieldset key={group.id->Option.getOr("")} className="mt-5 min-w-0">
          {group.labelKey
          ->Option.map(key =>
            <legend className="text-sm font-semibold"> {React.string(local(key))} </legend>
          )
          ->Option.getOr(React.null)}
          {group.descriptionKey
          ->Option.map(key =>
            <p className="mt-1 text-sm text-muted-foreground"> {React.string(local(key))} </p>
          )
          ->Option.getOr(React.null)}
          {options
          ->Array.map(setting =>
            <OptionControl
              key={setting.id} encounterId={entry.id} setting state change translate text
            />
          )
          ->React.array}
        </fieldset>
  }

  let navigationLabel = text("combatSettings.choose")
  let searchLabel = text("combatSettings.search")
  <div className="@container space-y-4 py-3">
    <p className="max-w-prose text-sm text-muted-foreground">
      {React.string(text("combatSettings.help"))}
    </p>
    {state.settingsFailed
      ? <p role="alert" className="text-sm">
          {React.string(text("diagnosticLog.event.settingsError"))}
        </p>
      : React.null}
    {state.settingsApplyFailed
      ? <p role="alert" className="text-sm"> {React.string(text("combatSettings.applyFailed"))} </p>
      : React.null}
    <div className="grid gap-4 @min-[42rem]:grid-cols-[14rem_minmax(0,1fr)] @min-[42rem]:gap-6">
      <div className="min-w-0">
        <BaseButton
          className={outline ++ " @min-[42rem]:hidden"}
          render={<button
            type_="button" ariaExpanded=mobileOpen ariaControls="combat-navigation"
          />}
          onClick={() => setMobileOpen(open_ => !open_)}
        >
          {icons.list}
          {React.string(navigationLabel)}
        </BaseButton>
        <nav
          id="combat-navigation"
          ariaLabel=navigationLabel
          className={"mt-2 min-w-0 space-y-2 rounded-md border p-2 @min-[42rem]:mt-0 @min-[42rem]:block " ++ (
            mobileOpen ? "" : "hidden"
          )}
        >
          <div className="flex items-center gap-1.5">
            {icons.search}
            <input
              type_="text"
              ref={ReactDOM.Ref.domRef(searchBox)}
              ariaLabel=searchLabel
              placeholder=searchLabel
              className="h-9 w-full min-w-0 rounded-md border border-input px-2.5 py-1 text-base outline-none focus-visible:ring-2 focus-visible:ring-ring md:text-sm"
              value=search
              onChange={event => {
                let value = ReactEvent.Form.currentTarget(event)->inputValue
                setSearch(_ => value)
              }}
            />
            {if search != "" {
              let label = text("combatSettings.clear")
              <BaseButton
                className={button ++ " size-8 shrink-0 justify-center"}
                render={<button type_="button" title=label ariaLabel=label />}
                onClick={() => {
                  setSearch(_ => "")
                  searchBox.current->Nullable.toOption->Option.forEach(focus)
                }}
              >
                {icons.clear}
              </BaseButton>
            } else {
              React.null
            }}
          </div>
          {current
          ->Option.map(entry =>
            <BaseButton className={outline ++ " w-full"} onClick={() => choose(entry)}>
              {icons.current}
              {React.string(text("combatSettings.current"))}
            </BaseButton>
          )
          ->Option.getOr(React.null)}
          <div className="max-h-[58vh] overflow-y-auto">
            {if search->String.trim == "" {
              groupList(navigation)
            } else if matching->Array.length == 0 {
              <p className="px-2 py-3 text-sm text-muted-foreground" role="status">
                {React.string(text("combatSettings.noResults"))}
              </p>
            } else {
              matching->Array.map(entry => link(entry, true))->React.array
            }}
          </div>
        </nav>
      </div>
      {switch selected {
      | None =>
        <p className="text-sm text-muted-foreground">
          {React.string(text("combatSettings.empty"))}
        </p>
      | Some(entry) =>
        let headingId = "settings-" ++ entry.id
        <section key={entry.id} className="min-w-0" ariaLabelledby=headingId>
          <h2
            ref={ReactDOM.Ref.domRef(heading)}
            tabIndex={-1}
            id=headingId
            className="text-lg font-semibold"
          >
            {React.string(entry.name)}
          </h2>
          {optionGroup(entry, {})}
          {entry.configuration.groups->Array.map(group => optionGroup(entry, group))->React.array}
        </section>
      }}
    </div>
  </div>
}
