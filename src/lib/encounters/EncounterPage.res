type runtime = Runtime.t

type preferences = SettingsController.controller
type output = LiveOutput.controller
external positionView: SettingsController.state => OverlayPositionControls.state = "%identity"
external appearanceView: SettingsController.state => OverlaySettings.appearance = "%identity"
external strategyView: SettingsController.state => EncounterStrategies.state = "%identity"
external settingView: EncounterStrategies.setting => SettingsController.choiceOption = "%identity"

@module("#src/settings/AlertOutput.res.js") @scope("alertOutput")
external includesSound: string => bool = "includesSound"
@module("#src/settings/AlertOutput.res.js") @scope("alertOutput")
external alertOutput: ValidatedChoice.schema<string> = "schema"
@module("#src/settings/LanguagePreferences.res.js") @scope("languagePreferences")
external contentLanguage: ValidatedChoice.schema<string> = "contentLanguage"
let languageChoices = LanguageOptions.choices
@module("#src/settings/SurfaceOptions.res.js") @scope("overlayScale")
external scale: ValidatedChoice.schema<int> = "schema"
@module("#src/settings/SurfaceOptions.res.js") @scope("presentation")
external density: ValidatedChoice.schema<string> = "timelineDensity"
@module("#src/settings/SurfaceOptions.res.js") @scope("presentation")
external style: ValidatedChoice.schema<string> = "style"

let openPainter = PreviewPainter.openPainter

type trainingDuration = {alertDurationMs: float}
@val @scope("Object")
external trainingOptions: (
  trainingDuration,
  SettingsController.appearance,
  SettingsController.visibility,
) => SummerfordPort.options = "assign"

@send
external deliveryText: (
  LocalizedText.t,
  Nullable.t<unit>,
  string,
  TimelineDeliveryPanel.resultFields,
) => string = "call"

@module("lucide") external activity: ShellIcon.icon = "Activity"
@module("lucide") external audio: ShellIcon.icon = "AudioLines"
@module("lucide") external bell: ShellIcon.icon = "BellRing"
@module("lucide") external check: ShellIcon.icon = "Check"
@module("lucide") external chevronDown: ShellIcon.icon = "ChevronDown"
@module("lucide") external chevronRight: ShellIcon.icon = "ChevronRight"
@module("lucide") external clock: ShellIcon.icon = "Clock"
@module("lucide") external crosshair: ShellIcon.icon = "Crosshair"
@module("lucide") external eye: ShellIcon.icon = "Eye"
@module("lucide") external gitFork: ShellIcon.icon = "GitFork"
@module("lucide") external languages: ShellIcon.icon = "Languages"
@module("lucide") external list: ShellIcon.icon = "List"
@module("lucide") external monitor: ShellIcon.icon = "Monitor"
@module("lucide") external pause: ShellIcon.icon = "Pause"
@module("lucide") external play: ShellIcon.icon = "Play"
@module("lucide") external restart: ShellIcon.icon = "RotateCcw"
@module("lucide") external search: ShellIcon.icon = "Search"
@module("lucide") external speech: ShellIcon.icon = "Speech"
@module("lucide") external timer: ShellIcon.icon = "Timer"
@module("lucide") external volume: ShellIcon.icon = "Volume2"
@module("lucide") external close: ShellIcon.icon = "X"

let icon = node => ShellIcon.render(node)
let muted = node => ShellIcon.render(node, ~className="text-muted-foreground")

let strategyIcons: EncounterStrategies.icons = {
  chevron: icon(chevronRight),
  current: icon(crosshair),
  list: icon(list),
  search: ShellIcon.render(search, ~className="ml-1 text-muted-foreground"),
  clear: icon(close),
}
let overlayIcons: OverlaySettings.icons = {
  position: {preview: icon(eye), move: icon(crosshair), finish: icon(check), cancel: icon(close)},
  legend: {timer: icon(timer), clock: icon(clock), branch: icon(gitFork)},
}
let trainingIcons: OverlayTraining.icons = {
  controls: {
    timer: overlayIcons.legend.timer,
    play: icon(play),
    pause: icon(pause),
    restart: icon(restart),
  },
  expand: muted(chevronDown),
}
let deliveryIcon = icon(activity)
let overlayIcon = icon(monitor)
let contentIcon = icon(languages)
let audioIcon = icon(audio)
let outputIcon = muted(bell)
let speechIcon = muted(speech)
let soundIcon = muted(volume)

module AudioToggle = {
  @react.component
  let make = (~id, ~label, ~icon, ~disabled, ~checked, ~change, ~failure) => <>
    <label htmlFor=id className="flex items-center justify-between gap-2 border-b py-2 text-sm">
      <span className="flex items-center gap-2">
        {icon}
        {React.string(label)}
      </span>
      <SwitchControl id disabled checked change className="" description=None invalid=None />
    </label>
    {failure
    ->Option.map(text => <p role="status"> {React.string(text)} </p>)
    ->Option.getOr(React.null)}
  </>
}

module Audio = {
  @react.component
  let make = (~preferences: preferences, ~output: output, ~text) => {
    let snapshot = preferences.state
    let failures = output.state
    let enabled = preferences.audioEnabled
    let choices = ValidatedChoice.choices(alertOutput)->Array.map((value): SettingSelect.choice => {
      value,
      label: text("audio.outputMode." ++ value),
    })
    let setOutput = ValidatedChoice.change(alertOutput, mode => {
      preferences.savePreferences({alertOutput: mode})->ignore
      if !includesSound(mode) {
        Speech.cancel()
        Sound.cancel()
      }
    })
    let setSpeech = checked => {
      preferences.savePreferences({speechEnabled: checked})->ignore
      if !checked {
        Speech.cancel()
      }
      output.clearSpeechFailure()
    }
    let setSound = checked => {
      preferences.savePreferences({soundEnabled: checked})->ignore
      if !checked {
        Sound.cancel()
      }
      output.clearSoundFailure()
    }
    <>
      <div className="flex flex-wrap items-center justify-between gap-x-3 gap-y-1 border-b py-2">
        <label htmlFor="alertOutput" className="flex items-center gap-2 text-sm">
          {outputIcon}
          {React.string(text("audio.alertOutput"))}
        </label>
        {SettingSelect.make({
          id: "alertOutput",
          value: snapshot.alertOutput,
          choices,
          change: setOutput,
        })}
      </div>
      {!enabled
        ? <p className="text-sm text-muted-foreground">
            {React.string(text("audio.disabledByOutput"))}
          </p>
        : React.null}
      <AudioToggle
        id="speechEnabled"
        label={text("audio.speech")}
        icon=speechIcon
        disabled={!enabled}
        checked={snapshot.speechEnabled}
        change=setSpeech
        failure={failures.speechFailed ? Some(text("audio.speechFailed")) : None}
      />
      <AudioToggle
        id="soundEnabled"
        label={text("audio.sound")}
        icon=soundIcon
        disabled={!enabled}
        checked={snapshot.soundEnabled}
        change=setSound
        failure={failures.soundFailed ? Some(text("audio.soundFailed")) : None}
      />
    </>
  }
}

let overlayControls = (preferences: preferences): OverlaySettings.controls => {
  select: preferences.selectSurface,
  setVisibility: (surface, visible) => {
    let change: SettingsController.preferencesPatch = switch surface {
    | OverlayPreview.Timeline => {overlayTimeline: visible}
    | OverlayPreview.Alerts => {overlayAlerts: visible}
    }
    preferences.savePreferences(change)->ignore
  },
  preview: preferences.previewOverlay,
  togglePositioning: preferences.toggleSurfacePositioning,
  cancel: preferences.cancelSurfacePositioning,
  scale: ValidatedChoice.change(scale, preferences.selectOverlayScale),
  density: ValidatedChoice.change(density, value =>
    preferences.savePreferences({timelineDensity: value})->ignore
  ),
  timelineOptions: value => preferences.savePreferences({timelineOptions: value})->ignore,
  style: ValidatedChoice.change(style, value =>
    preferences.savePreferences({overlayStyle: value})->ignore
  ),
  resize: preferences.resizeSurface,
  setOpacity: preferences.setOpacity,
  reset: preferences.resetSurfaceGeometry,
}

@react.component
let make = (
  ~runtime: runtime,
  ~encounterTab: string,
  ~currentEncounterId: option<string>,
  ~canControl: bool,
  ~translate: LocalizedText.t,
  ~uiLanguage: string,
  ~activeContentLanguage: string,
  ~training: bool,
  ~previewFrame: OverlayPreview.frame,
) => {
  let preferences = runtime.preferences
  let snapshot = preferences.state
  let text = key => LocalizedText.text(translate, key)
  let select = tab => {
    runtime.selectEncounterTab(tab)
    if tab != "overlay" {
      preferences.leaveOverlay()
    }
  }
  let changeLanguage = ValidatedChoice.change(contentLanguage, value =>
    preferences.savePreferences({contentLanguage: value})->ignore
  )
  let chooseOption = (id, setting, value) =>
    preferences.selectContentOption(id, settingView(setting), value)->ignore
  let language =
    <SettingSelect.Row
      id="content-language"
      label={text("language.content")}
      value={snapshot.contentLanguage}
      choices={Array.concat(
        [{SettingSelect.value: "followUi", label: text("language.followInterface")}],
        languageChoices,
      )}
      change=changeLanguage
    />
  let trainingPanel: OverlaySettings.trainingPanel = {
    presentation: {
      options: trainingOptions(
        {alertDurationMs: 4000.0},
        preferences.appearance,
        preferences.visibility,
      ),
      uiLanguage,
      contentLanguage: activeContentLanguage,
      translate,
      speechEnabled: preferences.audioEnabled && snapshot.speechEnabled,
      soundEnabled: preferences.audioEnabled && snapshot.soundEnabled,
      onFrame: runtime.presentTraining,
      onReleaseFailed: preferences.failOverlay,
    },
    icons: trainingIcons,
    delivery: {
      measure: runtime.measureTimeline,
      translate: (key, fields) => deliveryText(translate, Nullable.null, key, fields),
      icon: deliveryIcon,
    },
  }
  let overlay =
    <OverlaySettings
      position={positionView(snapshot)}
      appearance={appearanceView(snapshot)}
      controls={overlayControls(preferences)}
      canControl
      training
      text
      previewFrame
      openPainter
      icons=overlayIcons
      trainingPanel
    />
  let strategies =
    <EncounterStrategies
      state={strategyView(snapshot)}
      change=chooseOption
      text
      translate
      currentEncounterId
      icons=strategyIcons
    />
  let intro =
    encounterTab == "strategies"
      ? None
      : Some(
          <p className="pt-2 text-xs text-muted-foreground">
            {React.string(text("combatSettings.sharedScope"))}
          </p>,
        )
  <PanelTabs
    selected=encounterTab
    select
    label={text("navigation.encounterSettings")}
    intro
    border=true
    pages={[
      {
        id: "strategies",
        label: text("navigation.strategies"),
        content: strategies,
        panelClass: "pt-2",
      },
      {
        id: "overlay",
        label: text("navigation.overlay"),
        icon: overlayIcon,
        content: overlay,
        panelClass: "space-y-4 pt-2",
      },
      {
        id: "audio",
        label: text("navigation.audio"),
        icon: audioIcon,
        content: <Audio preferences output=runtime.output text />,
        panelClass: "grid gap-1 pt-2",
      },
      {
        id: "content-language",
        label: text("navigation.contentLanguage"),
        icon: contentIcon,
        content: language,
        panelClass: "pt-2",
      },
    ]}
  />
}
