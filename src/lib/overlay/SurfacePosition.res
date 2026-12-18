type surface = | @as("timeline") Timeline | @as("alerts") Alerts
type opacity = {background: float, content: float}
type size = {width: float, height: float}

type position = {left: float, top: float}

type action = | @as("on") Start | @as("off") Finish | @as("cancel") Cancel

type pending = {surface: surface, action: action}

type notice = {enabled: bool, size: option<size>, position: option<position>}

type surfaces<'value> = {timeline: 'value, alerts: 'value}

type flags = surfaces<bool>

type geometry = {
  positioningPending: option<pending>,
  surfacePositioning: flags,
  surfaceSizes: surfaces<size>,
  sizeBeforePositioning: surfaces<size>,
  surfacePositions: surfaces<option<position>>,
  positionRestoreFailed: flags,
}

type result = {geometry: geometry, save: bool}

let forSurface = (values, surface) =>
  switch surface {
  | Timeline => values.timeline
  | Alerts => values.alerts
  }

let withSurface = (values, surface, value) =>
  switch surface {
  | Timeline => {...values, timeline: value}
  | Alerts => {...values, alerts: value}
  }

let receive = (state: geometry, surface, notice: notice) => {
  let editing = forSurface(state.surfacePositioning, surface)
  // An earlier start or resize may arrive while finishing or cancelling.
  let positioningPending = switch state.positioningPending {
  | Some(pending) if pending.surface == surface && (!notice.enabled || pending.action == Start) =>
    None
  | pending => pending
  }
  let sizeBeforePositioning =
    notice.enabled && !editing
      ? withSurface(state.sizeBeforePositioning, surface, forSurface(state.surfaceSizes, surface))
      : state.sizeBeforePositioning
  let surfaceSizes = switch (notice.size, notice.enabled, notice.position) {
  | (Some(size), _, _) => withSurface(state.surfaceSizes, surface, size)
  | (None, false, None) if editing =>
    withSurface(state.surfaceSizes, surface, forSurface(state.sizeBeforePositioning, surface))
  | _ => state.surfaceSizes
  }
  let surfacePositioning =
    editing == notice.enabled
      ? state.surfacePositioning
      : withSurface(state.surfacePositioning, surface, notice.enabled)
  let geometry = {
    ...state,
    positioningPending,
    sizeBeforePositioning,
    surfaceSizes,
    surfacePositioning,
  }
  switch (notice.enabled, notice.position) {
  | (false, Some(_) as position) => {
      geometry: {
        ...geometry,
        surfacePositions: withSurface(state.surfacePositions, surface, position),
        positionRestoreFailed: withSurface(state.positionRestoreFailed, surface, false),
      },
      save: true,
    }
  | _ => {geometry, save: false}
  }
}

let needsCancel = (pending, editing) =>
  switch pending {
  | Some({action}) => action == Start
  | None => editing
  }

let sizeForStorage = (editing, savedSize, observedSize) => editing ? savedSize : observedSize

let isBusy = (pending: option<pending>, editing: flags) =>
  pending->Option.isSome || editing.timeline || editing.alerts
