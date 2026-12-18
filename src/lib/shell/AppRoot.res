type pageIcons = {
  encounter: BaseTabs.element,
  settings: BaseTabs.element,
  diagnostics: BaseTabs.element,
}

@react.component
let make = (
  ~selected: string,
  ~select: string => unit,
  ~logo: string,
  ~text: string => string,
  ~connectionStatus: ConnectionPolicy.status,
  ~statusIcon: BaseTabs.element,
  ~pageIcons: pageIcons,
  ~openConnectionDiagnostics: unit => unit,
  ~encounter: option<BaseTabs.element>,
  ~settings: option<BaseTabs.element>,
  ~diagnostics: option<BaseTabs.element>,
  ~settingsFailed: bool,
  ~overlayFailed: bool,
) => {
  let diagnosticsLabel = text("navigation.diagnostics")
  // Long diagnostics panels scroll inside the shell, leaving navigation visible.
  <main className="flex h-svh flex-col overflow-hidden p-3 sm:p-4">
    {if settingsFailed {
      <p role="status"> {React.string(text("settings.failed"))} </p>
    } else {
      React.null
    }}
    {if overlayFailed {
      <p role="status"> {React.string(text("overlay.updateFailed"))} </p>
    } else {
      React.null
    }}
    <AppShell
      selected
      select
      logo
      label={text("navigation.label")}
      statusIcon
      statusLabel={text(ConnectionPolicy.labelKey(connectionStatus))}
      diagnosticsLabel
      openConnectionDiagnostics
      features={[
        {
          id: "encounter",
          label: text("navigation.encounter"),
          icon: pageIcons.encounter,
          content: encounter,
        },
      ]}
      management={[
        {
          id: "settings",
          label: text("navigation.appSettings"),
          icon: pageIcons.settings,
          content: settings,
        },
        {
          id: "diagnostics",
          label: diagnosticsLabel,
          icon: pageIcons.diagnostics,
          content: diagnostics,
        },
      ]}
    />
  </main>
}
