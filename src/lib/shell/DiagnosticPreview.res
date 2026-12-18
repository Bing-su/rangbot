type instruction = Instruction.scene

type severity = | @as("info") Info | @as("alert") Alert | @as("alarm") Alarm

type alert = {
  instruction: option<instruction>,
  severity: severity,
  icon: CombatIcon.id,
  text: string,
}

type row = {
  label: string,
  active: bool,
  durationMs: int,
  remaining: string,
  remainingMs: int,
  icon?: CombatIcon.id,
}

type sample = {
  alerts: array<alert>,
  title: string,
  language: string,
  timeline: array<row>,
}

let sample = (title, language, alertText, instruction, showTimeline, showAlerts) => {
  let alerts = showAlerts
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
    ? Array.fromInitializer(~length=12, index => {
        label: title,
        active: index == 0,
        durationMs: 10_000,
        remaining: "",
        remainingMs: 5000 + index * 4000,
        icon: ?(mod(index, 2) == 0 ? Some(CombatIcon.Raidwide) : None),
      })
    : []
  {alerts, title, language, timeline}
}
