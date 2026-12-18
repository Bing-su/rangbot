module Canvas = OverlayCanvas

type iconNode
type svg
type svgAttributes = {stroke: string}

@module("lucide") external check: iconNode = "Check"
@module("lucide") external circleDot: iconNode = "CircleDot"
@module("lucide") external clock: iconNode = "Clock"
@module("lucide") external expand: iconNode = "Expand"
@module("lucide") external fork: iconNode = "GitFork"
@module("lucide") external merge: iconNode = "GitMerge"
@module("lucide") external info: iconNode = "Info"
@module("lucide") external move: iconNode = "Move"
@module("lucide") external repeat: iconNode = "Repeat"
@module("lucide") external shieldAlert: iconNode = "ShieldAlert"
@module("lucide") external timer: iconNode = "Timer"
@module("lucide") external warning: iconNode = "TriangleAlert"
@module("lucide") external users: iconNode = "Users"
@module("lucide") external createSvg: (iconNode, svgAttributes) => svg = "createElement"
@get external outerHtml: svg => string = "outerHTML"
@val external encodeComponent: string => string = "encodeURIComponent"

let source = (id: CombatIcon.id) =>
  switch id {
  | Clock => clock
  | Timer => timer
  | Info => info
  | Warning => warning
  | Spread => expand
  | Stack => users
  | Tankbuster => shieldAlert
  | Raidwide => circleDot
  | Move => move
  | Choice => fork
  | Selected => check
  | Merge => merge
  | Loop => repeat
  }

let cache = Map.make()

let loadIcon: Canvas.iconLoader = async (id, color) => {
  let key = CombatIcon.key(id) ++ ":" ++ color
  let pending = switch cache->Map.get(key) {
  | Some(pending) => pending
  | None =>
    let image = Canvas.createImage()
    let svg = createSvg(source(id), {stroke: color})->outerHtml
    Canvas.imageSource(image, "data:image/svg+xml;charset=utf-8," ++ encodeComponent(svg))
    let pending = Canvas.decodeImage(image)->Promise.thenResolve(() => Some(image))
    cache->Map.set(key, pending)
    pending
  }
  // Keep showing the combat instruction even if its icon failed to decode.
  await pending->Promise.catch(_ => Promise.resolve(None))
}
