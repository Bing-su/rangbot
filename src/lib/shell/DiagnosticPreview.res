type instruction = Instruction.scene

type severity = RuleTask.severity = | @as("info") Info | @as("alert") Alert | @as("alarm") Alarm

let sample = (
  appearance: OverlayFrame.appearance,
  title,
  language,
  alertText,
  instruction,
  showTimeline,
  showAlerts,
): OverlayFrame.t => {
  let alerts: array<OverlayFrame.alert> = showAlerts
    ? [
        {instruction: None, severity: Info, icon: CombatIcon.Info, text: alertText},
        {instruction: None, severity: Alert, icon: CombatIcon.Stack, text: alertText},
        {
          instruction: Some(instruction),
          severity: Alarm,
          icon: CombatIcon.Warning,
          text: alertText,
        },
      ]
    : []
  let timeline = showTimeline
    ? Array.fromInitializer(~length=12, (index): OverlayRows.row => {
        label: title,
        active: index == 0,
        durationMs: 10_000.0,
        remaining: "",
        remainingMs: Int.toFloat(5000 + index * 4000),
        icon: ?(mod(index, 2) == 0 ? Some(CombatIcon.Raidwide) : None),
      })->Array.map(row => OverlayRows.Entry(row))
    : []
  {
    alerts,
    title,
    language,
    timeline,
    scale: Int.toFloat(appearance.scale),
    style: appearance.style,
    timelineDensity: appearance.timelineDensity,
    timelineOptions: appearance.timelineOptions,
    surfaceSizes: appearance.surfaceSizes,
    surfaceOpacity: appearance.surfaceOpacity,
  }
}
