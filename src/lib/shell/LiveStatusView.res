type alert = {
  severity: option<string>,
  language: option<string>,
  text: string,
}

type session = {zoneId: option<string>, role: option<string>}

type encounter = {session: session, selectedId: option<string>}

type live = {state: option<encounter>, status: ConnectionPolicy.status}

type sourceAlert = {messageKey: string, severity?: string}

@tag("kind")
type translation =
  | @as("translated") Translated({text: string, language: string})
  | @as("missing") Missing({key: string})

type translatedAlert = {alert: sourceAlert, translation: translation}

type presentation = {alerts: array<translatedAlert>, timeline: array<TimelineLayout.entry>}

type messages = {
  text: string => string,
  role: string => string,
  missing: string => string,
}

let statusKey = (live, hasContent) =>
  switch (live.status, live.state) {
  | (ConnectionPolicy.Lost, _) => "live.failed"
  | (status, None) => ConnectionPolicy.labelKey(status)
  | (_, Some({session: {zoneId: None}})) => "live.zoneWaiting"
  | (_, Some({selectedId: None})) if hasContent => "live.wrongZone"
  | (_, Some(_)) => "live.ready"
  }

let presentAlert = (messages, {alert, translation}): alert => {
  let (text, language) = switch translation {
  | Translated({text, language}) => (text, Some(language))
  | Missing(_) => (messages.missing(alert.messageKey), None)
  }
  {
    text,
    language,
    severity: alert.severity->Option.map(level => messages.text("live.severity." ++ level)),
  }
}

@react.component
let make = (
  ~live: live,
  ~presentation: presentation,
  ~hasAlerts: bool,
  ~hasContent: bool,
  ~messages: messages,
) => {
  let description = switch live.state {
  | None | Some({session: {zoneId: None}}) | Some({selectedId: Some(_)}) =>
    Some(messages.text(hasContent ? "live.description" : "live.noContent"))
  | Some(_) => None
  }
  let role =
    live.state->Option.map(encounter =>
      messages.role(messages.text("live.role." ++ encounter.session.role->Option.getOr("unknown")))
    )
  let alerts =
    live.status == ConnectionPolicy.Lost || !hasAlerts
      ? []
      : presentation.alerts->Array.map(item => presentAlert(messages, item))

  <section className="space-y-2" ariaLabelledby="live-title">
    <h2 id="live-title" className="text-sm font-semibold">
      {React.string(messages.text("live.alerts"))}
    </h2>
    {description->Option.map(text => <p> {React.string(text)} </p>)->Option.getOr(React.null)}
    {role->Option.map(text => <p> {React.string(text)} </p>)->Option.getOr(React.null)}
    {if presentation.timeline->Array.length > 0 {
      <TimelineList entries={presentation.timeline} label={messages.text("live.timeline")} />
    } else {
      React.null
    }}
    {if alerts->Array.length == 0 {
      <p role="status"> {React.string(messages.text(statusKey(live, hasContent)))} </p>
    } else {
      <div role="status">
        {alerts
        ->Array.mapWithIndex((alert, index) =>
          <React.Fragment key={Int.toString(index)}>
            {alert.severity
            ->Option.map(text => <span className="sr-only"> {React.string(text)} </span>)
            ->Option.getOr(React.null)}
            <p lang=?{alert.language}> {React.string(alert.text)} </p>
          </React.Fragment>
        )
        ->React.array}
      </div>
    }}
  </section>
}
