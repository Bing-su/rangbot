open EncounterTimelineScenario
let verify = Vitest.verify
let verifyAsync = Vitest.verifyAsync
module F = OverlayFixture
module Canvas = RecordingOverlayCanvas

@val @scope("Number") external infinity: float = "POSITIVE_INFINITY"
external iconId: string => CombatIcon.id = "%identity"
@val external structuredClone: 'value => 'value = "structuredClone"
external surface: string => OverlayPreview.surface = "%identity"
let status = (frame: F.frame) => frame.timelineStatus->Option.getOrThrow
let clear = array => array->Array.splice(~start=0, ~remove=array->Array.length, ~insert=[])
let viewport = (canvas, frame) => OverlayTimelineLayout.timelineViewport(canvas, F.preview(frame))
let plan = (surface, frame, age, paused, motion, visible) =>
  SurfacePlan.surfacePlan(surface, F.preview(frame), age, paused, motion, visible)
let visibleAlerts = frame => OverlayVisibility.visibleAlerts(F.preview(frame))
let frame = {
  ...F.blank,
  alerts: ["info", "alert", "alarm"]->Array.map(F.textAlert),
  timeline: Array.fromInitializer(~length=20, index =>
    F.event({label: "Future " ++ Int.toString(index), remaining: "10", remainingMs: 10000.0})
  ),
  style: Dark,
  timelineDensity: Compact,
}
let choice = (id, actions, followUp, icon) =>
  F.choice({
    kind: "choice",
    id,
    options: actions->Array.mapWithIndex((label, index): TimelineChoiceLayout.optionRow => {
      let first: OverlayRows.row = {
        kind: "event",
        label,
        ?icon,
        relative: true,
        remainingMs: 2500.0,
        remaining: "",
      }
      {
        label: "Path " ++ Int.toString(index + 1),
        actions: switch (index, followUp) {
        | (0, Some(next)) => [first, next]
        | _ => [first]
        },
        omitted: 0,
      }
    }),
  })
verifyAsync(
  "moves a surviving occurrence without retaining a cancelled prediction as history",
  async () => {
    let {canvas, positions} = Canvas.create()
    let drawAt = async input => {
      clear(positions)
      (await Canvas.draw(canvas, input, ()))->ignore
    }
    let yOf = label => positions->Array.find(({text}) => text == label)->Option.map(item => item.y)
    let old = (
      {
        kind: "event",
        id: "old",
        label: "Completed hit",
        remaining: "",
        remainingMs: 100.0,
      }: OverlayRows.row
    )
    let cancelled = (
      {...old, id: "cancelled", label: "Cancelled prediction", remainingMs: 3000.0}: OverlayRows.row
    )
    let next = ({...old, id: "next", label: "Next hit", remainingMs: 4000.0}: OverlayRows.row)
    let encounter = (
      {
        ...frame,
        title: "Fight",
        timelineKey: "encounter",
        renderAtMs: 0.0,
        timeline: [F.event(old), F.event(cancelled), F.event(next)],
        timelineStatus: (
          {
            nowLabel: "Now",
            gapLabel: "· {time} s ·",
            clockKey: "fight",
            originMs: Some(0.0),
            synchronizationLabel: "Resynchronized {time} s",
            completed: dict{},
            signals: [],
            phase: None,
          }: OverlayTimelineStatus.status
        ),
      }: F.frame
    )
    (await drawAt(encounter))->ignore
    let originalY = yOf("Next hit")->Option.getOr(0.0)
    let after = (
      {
        ...encounter,
        timeline: [F.event(({...next, remainingMs: 3800.0}: OverlayRows.row))],
        timelineStatus: (
          {
            ...status(encounter),
            completed: dict{"old": {age: 100.0, label: old.label}},
          }: OverlayTimelineStatus.status
        ),
      }: F.frame
    )
    (await drawAt(({...after, renderAtMs: 200.0}: F.frame)))->ignore
    equal(yOf("Next hit"), Some(originalY))
    equal(yOf("Completed hit")->Option.getOrThrow < yOf("Now")->Option.getOr(0.0), true)
    (await drawAt(({...after, renderAtMs: 300.0, timeOffsetMs: 100.0}: F.frame)))->ignore
    let animatedY = yOf("Next hit")->Option.getOr(0.0)
    equal(animatedY < originalY, true)
    equal(positions->Array.at(-1)->Option.map(item => item.text), Some("3.7"))
    (await drawAt(({...after, renderAtMs: 600.0, timeOffsetMs: 400.0}: F.frame)))->ignore
    equal(yOf("Next hit")->Option.getOrThrow < animatedY, true)
    equal(yOf("Cancelled prediction"), None)
  },
)

verifyAsync(
  "keeps simultaneous authored mechanics separate while sharing their timer",
  async () => {
    let {canvas, labels, rectangles} = Canvas.create()
    let timer = (
      {
        label: "",
        remaining: "",
        remainingMs: 5500.0,
        displayGroup: "overlap",
        countdownLabel: "Impact",
      }: OverlayRows.row
    )

    (
      await Canvas.draw(
        canvas,
        (
          {
            ...frame,
            timeline: [
              F.event(({...timer, label: "Raidwide"}: OverlayRows.row)),
              F.event(({...timer, label: "Spread"}: OverlayRows.row)),
              F.event(({...timer, label: "Move", remainingMs: 6000.0}: OverlayRows.row)),
            ],
          }: F.frame
        ),
        (),
      )
    )->ignore
    equal(
      labels->Array.map(({text}) => text)->Array.filter(label => label != ""),
      ["Raidwide", "Impact 5.5", "Spread", "Move", "Impact 6.0"],
    )
    equal(rectangles->Array.filter(({height}) => height == 2.0)->Array.length, 2)
  },
)

verifyAsync("gives timeline and alerts independent space and bounds rows by height", async () => {
  let timeline = Canvas.create()
  let alerts = Canvas.create()
  (await Canvas.draw(timeline.canvas, frame, ~surface=OverlayPreview.Timeline, ()))->ignore
  (await Canvas.draw(alerts.canvas, frame, ~surface=OverlayPreview.Alerts, ()))->ignore
  equal(timeline.labels->Array.length > 20, true)
  equal(timeline.labels->Array.length < 40, true)
  equal(OverlayCanvas.height(timeline.canvas), 440.0)
  equal(alerts.labels->Array.map(({text}) => text), ["info", "alert", "alarm"])
  equal(OverlayCanvas.height(alerts.canvas), 440.0)
  clear(timeline.labels)

  (
    await Canvas.draw(
      timeline.canvas,
      ({...frame, maximumHeight: 160.0}: F.frame),
      ~surface=OverlayPreview.Timeline,
      (),
    )
  )->ignore
  equal(timeline.labels->Array.length < 20, true)
  equal(OverlayCanvas.height(timeline.canvas) <= 160.0, true)
})

verifyAsync(
  "pins overlapping active mechanics in start order before nearer events and previews",
  async () => {
    let {labels, canvas} = Canvas.create()

    (
      await Canvas.draw(
        canvas,
        (
          {
            ...frame,
            maximumHeight: 100.0,
            timeline: [
              F.event(
                (
                  {
                    label: "Choice",
                    remaining: "",
                    relative: true,
                    remainingMs: 1000.0,
                  }: OverlayRows.row
                ),
              ),
              F.event(({label: "Soon", remaining: "", remainingMs: 100.0}: OverlayRows.row)),
              F.event(
                (
                  {
                    label: "Newer",
                    remaining: "",
                    active: true,
                    durationMs: 2000.0,
                    remainingMs: 1000.0,
                  }: OverlayRows.row
                ),
              ),
              F.event(
                (
                  {
                    label: "Older",
                    remaining: "",
                    active: true,
                    durationMs: 10000.0,
                    remainingMs: 5000.0,
                  }: OverlayRows.row
                ),
              ),
            ],
          }: F.frame
        ),
        (),
      )
    )->ignore
    equal(labels->Array.map(({text}) => text), ["Older", "5.0", "Newer", "1.0", "Soon", "0.1"])
  },
)

verifyAsync(
  "keeps an active mechanic and counts hidden paths in the header when no row fits",
  async () => {
    let {canvas, labels} = Canvas.create()

    (
      await Canvas.draw(
        canvas,
        (
          {
            ...frame,
            title: "Fight",
            scale: 150.0,
            timelineDensity: Comfortable,
            surfaceSizes: {...frame.surfaceSizes, timeline: {width: 380.0, height: 120.0}},
            timeline: [
              F.event(
                (
                  {
                    label: "Active",
                    remaining: "",
                    active: true,
                    durationMs: 4000.0,
                    remainingMs: 2000.0,
                  }: OverlayRows.row
                ),
              ),
              choice("first", ["Left", "Right"], None, None),
            ],
          }: F.frame
        ),
        (),
      )
    )->ignore
    equal(labels->Array.map(({text}) => text), ["Fight", "00:00", "… (+2)", "Active", "2.0"])
  },
)

[
  (false, 1000.0, "1.0"),
  (true, 1000.0, "1.0"),
  (false, 11000.0, "11"),
  (true, 11000.0, "11"),
]->Array.forEach(((swap, remainingMs, timer)) =>
  verifyAsync(
    `gives the only row to the nearest action at ${Driver.text(remainingMs)} ms (swap ${Driver.text(
        swap,
      )})`,
    async () => {
      let {canvas, labels} = Canvas.create()
      let selected = (
        {
          kind: "event",
          label: "Selected path",
          route: "selected",
          remaining: "",
          remainingMs: 12500.0,
        }: OverlayRows.row
      )
      let nearest = (
        {
          kind: "event",
          label: "Dodge now",
          route: "common",
          remaining: "",
          remainingMs,
        }: OverlayRows.row
      )

      (
        await Canvas.draw(
          canvas,
          (
            {
              ...frame,
              title: "Fight",
              scale: 150.0,
              timelineDensity: Comfortable,
              surfaceSizes: {...frame.surfaceSizes, timeline: {width: 380.0, height: 120.0}},
              timeline: swap
                ? [F.event(nearest), F.event(selected)]
                : [F.event(selected), F.event(nearest)],
            }: F.frame
          ),
          (),
        )
      )->ignore
      equal(labels->Array.map(({text}) => text), ["Fight", "00:00", "Dodge now", timer])
    },
  )
)

verifyAsync(
  "wraps the complete active mechanic and retains its countdown at the minimum surface size",
  async () => {
    let {canvas, positions} = Canvas.create()

    (
      await Canvas.draw(
        canvas,
        (
          {
            ...frame,
            title: "Fight",
            scale: 150.0,
            timelineDensity: Comfortable,
            surfaceSizes: {...frame.surfaceSizes, timeline: {width: 240.0, height: 120.0}},
            timeline: [
              F.event(
                (
                  {
                    kind: "event",
                    label: "Serpentine Scourge Left",
                    icon: iconId("mechanic.move"),
                    remaining: "",
                    remainingMs: 2800.0,
                    durationMs: 4000.0,
                    active: true,
                  }: OverlayRows.row
                ),
              ),
            ],
          }: F.frame
        ),
        (),
      )
    )->ignore
    let mechanic = positions->Array.slice(~start=2)
    equal(mechanic->Array.map(({text}) => text), ["Serpentine", "Scourge Left", "2.8"])
    equal(mechanic->Array.every(({maxWidth}) => maxWidth == None), true)
    equal(
      mechanic->Array.get(0)->Option.map(item => item.y)->Option.getOrThrow <
        mechanic->Array.get(1)->Option.map(item => item.y)->Option.getOr(0.0),
      true,
    )
    equal(
      mechanic->Array.get(1)->Option.map(item => item.y),
      mechanic->Array.get(2)->Option.map(item => item.y),
    )
  },
)

verifyAsync(
  "prioritizes the same confirmed action on both fresh and interpolated countdowns",
  async () => {
    let values = [0.0, 2000.0]
    for ordinal in 0 to values->Array.length - 1 {
      let offset = at(values, ordinal)
      let {canvas, labels} = Canvas.create()

      (
        await Canvas.draw(
          canvas,
          (
            {
              ...frame,
              title: "Fight",
              elapsedMs: 3000.0 -. offset,
              timeOffsetMs: offset,
              surfaceSizes: {...frame.surfaceSizes, timeline: {width: 400.0, height: 160.0}},
              timeline: [
                choice("first", ["Left", "Right"], None, None),
                F.event(
                  (
                    {
                      label: "Next action",
                      remaining: "",
                      remainingMs: 9000.0 +. offset,
                    }: OverlayRows.row
                  ),
                ),
              ],
            }: F.frame
          ),
          (),
        )
      )->ignore
      equal(
        labels->Array.slice(~start=2, ~end=4)->Array.map(({text}) => text),
        ["Next action", "9.0"],
      )
    }
  },
)

verifyAsync("reserves space for every imminent action ahead of candidates", async () => {
  let {canvas, labels} = Canvas.create()

  (
    await Canvas.draw(
      canvas,
      (
        {
          ...frame,
          title: "Fight",
          timelineDensity: Comfortable,
          surfaceSizes: {...frame.surfaceSizes, timeline: {width: 500.0, height: 160.0}},
          timeline: [
            F.event(({label: "First attack", remaining: "", remainingMs: 2000.0}: OverlayRows.row)),
            choice("dodge", ["Left", "Right"], None, None),
            F.event(
              ({label: "Second attack", remaining: "", remainingMs: 8000.0}: OverlayRows.row),
            ),
          ],
        }: F.frame
      ),
      (),
    )
  )->ignore
  equal(
    labels->Array.map(({text}) => text),
    ["Fight", "00:00", "First attack", "2.0", "Second attack", "8.0", "… (+2)"],
  )
})

verifyAsync(
  "keeps the layout between frames and promotes a mechanic at the imminent boundary",
  async () => {
    let {canvas, labels} = Canvas.create()
    let snapshot = (
      {
        ...frame,
        title: "Fight",
        surfaceSizes: {...frame.surfaceSizes, timeline: {width: 400.0, height: 160.0}},
        timeline: [
          choice("first", ["Left", "Right"], None, None),
          F.event(
            (
              {
                label: "Next action",
                remaining: "",
                remainingMs: 10200.0,
                originBasis: "scheduled",
              }: OverlayRows.row
            ),
          ),
        ],
      }: F.frame
    )
    (await Canvas.draw(canvas, snapshot, ()))->ignore
    different(labels->Array.get(2)->Option.map(item => item.text), Some("Next action"))
    clear(labels)
    (await Canvas.draw(canvas, ({...snapshot, timeOffsetMs: 201.0}: F.frame), ()))->ignore
    equal(
      labels->Array.slice(~start=2, ~end=4),
      [{"text": "Next action", "color": "#f8fafc"}, {"text": "~10.0", "color": "#aecaf3"}],
    )
  },
)

verifyAsync(
  "spends spare height on follow-ups after reserving space for later first actions",
  async () => {
    let {canvas, labels} = Canvas.create()
    let followUp = (
      {
        label: "",
        kind: "event",
        relative: true,
        remaining: "",
        remainingMs: 6000.0,
      }: OverlayRows.row
    )

    (
      await Canvas.draw(
        canvas,
        (
          {
            ...frame,
            title: "Fight",
            timelineDensity: Comfortable,
            surfaceSizes: {...frame.surfaceSizes, timeline: {width: 500.0, height: 182.0}},
            timeline: [
              choice(
                "first",
                ["Left", "Right"],
                Some(({...followUp, label: "Dodge"}: OverlayRows.row)),
                None,
              ),
              choice(
                "second",
                ["Inside", "Outside"],
                Some(({...followUp, label: "Spread"}: OverlayRows.row)),
                None,
              ),
            ],
          }: F.frame
        ),
        (),
      )
    )->ignore
    equal(
      labels->Array.map(({text}) => text),
      [
        "Fight",
        "00:00",
        "Path 1",
        "Left",
        "+2.5",
        "Dodge",
        "+6.0",
        "Path 2",
        "Right",
        "+2.5",
        "Path 1 (+1)",
        "Inside",
        "+2.5",
        "Path 2",
        "Outside",
        "+2.5",
      ],
    )
  },
)

verifyAsync(
  "lets narrow candidates wrap at full glyph width and places their timers on a separate line",
  async () => {
    let {canvas, positions} = Canvas.create()
    let timeline = [
      choice(
        "scourge",
        ["Serpentine Scourge Left", "Serpentine Scourge Right", "Serpentine Scourge Ahead"],
        None,
        Some(iconId("mechanic.stack")),
      ),
    ]

    (
      await Canvas.draw(
        canvas,
        (
          {
            ...frame,
            scale: 150.0,
            surfaceSizes: {...frame.surfaceSizes, timeline: {width: 240.0, height: 450.0}},
            timeline,
          }: F.frame
        ),
        (),
      )
    )->ignore
    let timers = positions->Array.filter(({text}) => text == "+2.5")
    let directions = positions->Array.filter(({text}) => / (Left|Right|Ahead)$/->RegExp.test(text))
    equal(
      directions->Array.map(({text}) => text->String.split(" ")->Array.at(-1)),
      ["Left", "Right", "Ahead"],
    )
    equal(
      directions
      ->Array.mapWithIndex((placement, index) =>
        placement.maxWidth == None &&
          timers->Array.get(index)->Option.mapOr(0.0, item => item.y) > placement.y
      )
      ->Array.every(value => value),
      true,
    )
  },
)

verifyAsync(
  "reuses choice text measurements across animated frames even for offscreen groups",
  async () => {
    let {canvas, measure} = Canvas.create()
    let dense = (
      {
        ...frame,
        surfaceSizes: {...frame.surfaceSizes, timeline: {width: 500.0, height: 160.0}},
        timeline: Array.fromInitializer(~length=100, index =>
          choice(Driver.text(index), ["Left", "Right"], None, None)
        ),
      }: F.frame
    )
    (await Canvas.draw(canvas, dense, ()))->ignore
    let measured = measure->Array.length
    equal(measured > 0, true)
    (await Canvas.draw(canvas, ({...dense, timeOffsetMs: 750.0}: F.frame), ()))->ignore
    equal(measure->Array.length, measured)

    (
      await Canvas.draw(
        canvas,
        ({...dense, timeline: structuredClone(dense.timeline)}: F.frame),
        (),
      )
    )->ignore
    equal(measure->Array.length, measured)
    (await Canvas.draw(canvas, ({...dense, scale: 125.0}: F.frame), ()))->ignore
    equal(measure->Array.length > measured, true)
  },
)

verifyAsync(
  "keeps the first action of three candidates ahead of distant regular rows",
  async () => {
    let {canvas, labels} = Canvas.create()

    (
      await Canvas.draw(
        canvas,
        (
          {
            ...frame,
            title: "Fight",
            timelineDensity: Comfortable,
            surfaceSizes: {...frame.surfaceSizes, timeline: {width: 320.0, height: 240.0}},
            timeline: [
              F.event(({label: "Soon", remaining: "", remainingMs: 2500.0}: OverlayRows.row)),
            ]
            ->Array.concat(
              Array.fromInitializer(~length=5, index =>
                F.event(
                  (
                    {
                      label: `Distant ${Driver.text(index)}`,
                      remaining: "",
                      remainingMs: 15000.0 +. Int.toFloat(index) *. 1000.0,
                    }: OverlayRows.row
                  ),
                )
              ),
            )
            ->Array.concat([choice("later", ["Move to the north", "Spread", "Stack"], None, None)]),
          }: F.frame
        ),
        (),
      )
    )->ignore
    equal(
      labels->Array.map(({text}) => text),
      [
        "Fight",
        "00:00",
        "Soon",
        "2.5",
        "Path 1",
        "Move to the north",
        "+2.5",
        "Path 2",
        "Spread",
        "+2.5",
        "Path 3",
        "Stack",
        "+2.5",
      ],
    )
  },
)

verify("keeps three short paths when a wider path starts fitting in two columns", () => {
  let {canvas} = Canvas.create()
  let timeline = [choice("paths", ["Left", "Back", "Move", "A"->String.repeat(17)], None, None)]
  [420.0, 423.0, 424.0, 450.0]->Array.forEach(width => {
    let {visible} = viewport(
      canvas,
      (
        {
          ...frame,
          title: "Fight",
          timelineDensity: Comfortable,
          surfaceSizes: {...frame.surfaceSizes, timeline: {width, height: 120.0}},
          timeline,
        }: F.frame
      ),
    )
    let hits = visible.entries->Array.filter(item => item.kind == Some("event"))
    equal(hits->Array.map(item => item.label), ["Left", "Back", "Move"])
  })
})

let namedStatus = (
  {
    phase: Some("Opening"),
    nowLabel: "Now",
    gapLabel: "Gap",
    clockKey: "fight",
    originMs: Some(0.0),
    synchronizationLabel: "Sync",
    signals: [],
    completed: dict{},
  }: OverlayTimelineStatus.status
)
verify("preserves visible path count across consecutive choices and header changes", () => {
  let {canvas} = Canvas.create()
  let timeline = [
    choice("first", ["A"->String.repeat(70), "B"->String.repeat(70)], None, None),
    choice("next", ["Left", "Back"], None, None),
  ]
  let count = (width, height) => {
    let {visible} = viewport(
      canvas,
      (
        {
          ...frame,
          title: "Fight",
          timelineStatus: namedStatus,
          timelineDensity: Comfortable,
          surfaceSizes: {...frame.surfaceSizes, timeline: {width, height}},
          timeline,
        }: F.frame
      ),
    )
    equal(visible.rows->Array.every(row => row.top +. row.height <= height -. 8.0), true)
    visible.entries->Array.filter(item => item.kind == Some("option"))->Array.length
  }
  equal(count(240.0, 142.0), 2.0)
  equal(count(240.0, 144.0), 2.0)
  equal(count(300.0, 128.0), 2.0)
  equal(count(304.0, 128.0), 2.0)
  let previous = ref(0)
  for roundIndex in Int.fromFloat(120.0) to Int.fromFloat(400.0) {
    let height = Int.toFloat(roundIndex)
    let paths = count(240.0, height)
    equal(paths >= previous.contents, true)
    previous := paths
  }
  equal(previous.contents, 4)
})

verifyAsync("counts omitted candidates across successive choices in one place", async () => {
  let {canvas, labels} = Canvas.create()

  (
    await Canvas.draw(
      canvas,
      (
        {
          ...frame,
          title: "Fight",
          surfaceSizes: {...frame.surfaceSizes, timeline: {width: 750.0, height: 120.0}},
          timeline: [
            choice("first", ["Left", "Right"], None, None),
            choice("second", ["North", "South"], None, None),
            choice("third", ["Inside", "Outside"], None, None),
          ],
        }: F.frame
      ),
      (),
    )
  )->ignore
  equal(
    labels->Array.map(({text}) => text),
    ["Fight", "00:00", "Path 1", "Left", "+2.5", "Path 2", "Right", "+2.5", "… (+4)"],
  )
})

verifyAsync(
  "uses the header count if an omission row would replace a candidate's first action",
  async () => {
    let {canvas, labels} = Canvas.create()

    (
      await Canvas.draw(
        canvas,
        (
          {
            ...frame,
            title: "Fight",
            timelineDensity: Comfortable,
            surfaceSizes: {...frame.surfaceSizes, timeline: {width: 250.0, height: 152.0}},
            timeline: [
              choice("first", ["Move to the north", "Move to the south"], None, None),
              choice("second", ["Move to the east", "Move to the west"], None, None),
            ],
          }: F.frame
        ),
        (),
      )
    )->ignore
    equal(
      labels->Array.map(({text}) => text),
      [
        "Fight",
        "00:00",
        "… (+2)",
        "Path 1",
        "Move to the north",
        "+2.5",
        "Path 2",
        "Move to the south",
        "+2.5",
      ],
    )
  },
)

verifyAsync(
  "keeps physical bounds as rows disappear and uses distinct full-row timer tracks",
  async () => {
    let {labels, rectangles, canvas} = Canvas.create()
    let sized = (
      {
        ...frame,
        surfaceSizes: {
          timeline: {width: 640.0, height: 520.0},
          alerts: {width: 700.0, height: 300.0},
        },
        timeline: [
          F.event(
            (
              {
                label: "Active",
                remaining: "",
                active: true,
                durationMs: 10000.0,
                remainingMs: 5000.0,
              }: OverlayRows.row
            ),
          ),
          F.event(({label: "Next", remaining: "", remainingMs: 5000.0}: OverlayRows.row)),
          F.event(({label: "Later", remaining: "", remainingMs: 45000.0}: OverlayRows.row)),
          F.event(
            (
              {
                label: "Relative",
                remaining: "",
                relative: true,
                remainingMs: 4200.0,
              }: OverlayRows.row
            ),
          ),
        ],
      }: F.frame
    )
    (await Canvas.draw(canvas, sized, ()))->ignore
    equal(
      rectangles
      ->Array.filter(rect => rect.color == "#7ddcdf18")
      ->Array.every(rect => rect.width == 628.0),
      true,
    )
    equal(
      rectangles
      ->Array.filter(rect => rect.height == 2.0)
      ->Array.map(({width, color}) => {"width": width, "color": color}),
      [{"width": 314.0, "color": "#ffbd76"}, {"width": 628.0 *. (1.0 /. 3.0), "color": "#7ddcdf"}],
    )
    equal(labels->Array.map(({text}) => text)->Array.includes("+4.2"), true)

    (
      await Canvas.draw(canvas, ({...sized, title: "Still running", timeline: []}: F.frame), ())
    )->ignore
    equal([OverlayCanvas.width(canvas), OverlayCanvas.height(canvas)], [640.0, 520.0])
    (await Canvas.draw(canvas, ({...sized, scale: 150.0}: F.frame), ()))->ignore
    equal([OverlayCanvas.width(canvas), OverlayCanvas.height(canvas)], [640.0, 520.0])
  },
)

verifyAsync("prioritizes severity, expires alerts and reports overflow", async () => {
  let {labels, canvas} = Canvas.create()

  (
    await Canvas.draw(
      canvas,
      (
        {
          ...frame,
          maximumHeight: 190.0,
          timeOffsetMs: 1000.0,
          alerts: [
            ({text: "Expired", severity: Alarm, instruction: None, remainingMs: 500.0}: F.alert),
            ({text: "Info", severity: Info, instruction: None}: F.alert),
            ({text: "Warning", severity: Alert, instruction: None}: F.alert),
            ({text: "Alarm", severity: Alarm, instruction: None}: F.alert),
          ]->Array.concat(
            Array.fromInitializer(~length=10, (index): F.alert => {
              text: `Later ${Driver.text(index)}`,
              instruction: None,
            }),
          ),
        }: F.frame
      ),
      ~surface=OverlayPreview.Alerts,
      (),
    )
  )->ignore
  equal(
    labels->Array.slice(~start=0, ~end=3),
    [
      {"text": "Alarm", "color": "#ff9692"},
      {"text": "Warning", "color": "#ffe08a"},
      {"text": "Info", "color": "#f1f5f9"},
    ],
  )
  equal(labels->Array.map(({text}) => text), ["Alarm", "Warning", "Info", "Later 0", "… (+9)"])
  equal(OverlayCanvas.height(canvas) <= 200.0, true)
})

verifyAsync("uses the full height when all alerts fit without an overflow count", async () => {
  let {labels, canvas} = Canvas.create()

  (
    await Canvas.draw(
      canvas,
      ({...frame, maximumHeight: 124.0}: F.frame),
      ~surface=OverlayPreview.Alerts,
      (),
    )
  )->ignore
  equal(labels->Array.map(({text}) => text), ["info", "alert", "alarm"])
  equal(OverlayCanvas.height(canvas) <= 124.0, true)
})

verifyAsync(
  "keeps two fitting combat actions when the next info message would need an overflow label",
  async () => {
    let {labels, canvas} = Canvas.create()

    (
      await Canvas.draw(
        canvas,
        (
          {
            ...frame,
            surfaceSizes: {...frame.surfaceSizes, alerts: {width: 360.0, height: 120.0}},
            alerts: [
              (
                {
                  text: "An extended danger warning for this attack",
                  severity: Alarm,
                  instruction: None,
                  icon: iconId("status.warning"),
                }: F.alert
              ),
              ({text: "Gather here", severity: Info, instruction: None}: F.alert),
              ({text: "Training note", severity: Info, instruction: None}: F.alert),
            ],
          }: F.frame
        ),
        ~surface=OverlayPreview.Alerts,
        (),
      )
    )->ignore
    equal(
      labels->Array.map(({text}) => text),
      ["An extended danger warning for this", "attack", "Gather here"],
    )
  },
)

verifyAsync("does not give an omitted alarm's space to an info alert", async () => {
  let {labels, canvas} = Canvas.create()

  (
    await Canvas.draw(
      canvas,
      (
        {
          ...frame,
          scale: 150.0,
          surfaceSizes: {...frame.surfaceSizes, alerts: {width: 240.0, height: 164.0}},
          alerts: [
            ({text: "Look away", severity: Alarm, instruction: None}: F.alert),
            (
              {
                text: "Move to the northeast edge to prepare for the final attack",
                severity: Alarm,
                instruction: None,
              }: F.alert
            ),
            ({text: "Ready", severity: Info, instruction: None}: F.alert),
          ],
        }: F.frame
      ),
      ~surface=OverlayPreview.Alerts,
      (),
    )
  )->ignore
  equal(labels->Array.map(({text}) => text), ["Look away", "… (+2)"])
})

[120.0, 140.0, 160.0, 200.0]->Array.forEach(height =>
  verifyAsync(
    `preserves both urgent actions at ${Driver.text(height)}px alert height`,
    async () => {
      let {canvas, labels} = Canvas.create(
        ~textWidth=(text, font) =>
          Int.toFloat(text->String.length) *. (font->String.includes("20px") ? 10.0 : 7.5),
        (),
      )
      let text = "Move to the northeast section of the arena and gather at the edge"

      (
        await Canvas.draw(
          canvas,
          (
            {
              ...frame,
              surfaceSizes: {...frame.surfaceSizes, alerts: {width: 240.0, height}},
              alerts: [
                ({text, severity: Alarm, instruction: None}: F.alert),
                ({text: "Spread", severity: Alarm, instruction: None}: F.alert),
              ],
            }: F.frame
          ),
          ~surface=OverlayPreview.Alerts,
          (),
        )
      )->ignore
      equal(labels->Array.at(-1)->Option.map(item => item.text), Some("Spread"))
      equal(
        labels->Array.slice(~start=0, ~end=-1)->Array.map(line => line.text)->Array.join(" "),
        text,
      )
    },
  )
)

verifyAsync("reserves the urgent countdown before an informational row", async () => {
  let {canvas, labels} = Canvas.create()

  (
    await Canvas.draw(
      canvas,
      (
        {
          ...frame,
          scale: 150.0,
          surfaceSizes: {...frame.surfaceSizes, alerts: {width: 240.0, height: 165.0}},
          alerts: [
            (
              {
                text: "Stop Moving => Spread",
                severity: Alarm,
                countdownRemainingMs: 2000.0,
                instruction: None,
              }: F.alert
            ),
            ({text: "Ready", severity: Info, instruction: None}: F.alert),
          ],
        }: F.frame
      ),
      ~surface=OverlayPreview.Alerts,
      (),
    )
  )->ignore
  let text = labels->Array.map(label => label.text)
  equal(
    text->Array.slice(~start=0, ~end=text->Array.findIndex(item => item == "2.0"))->Array.join(" "),
    "Stop Moving => Spread",
  )
  equal(text->Array.includes("Ready"), false)
})

verifyAsync("drops a decorative icon before an actionable countdown", async () => {
  let {canvas, labels, images} = Canvas.create()

  (
    await Canvas.draw(
      canvas,
      (
        {
          ...frame,
          scale: 150.0,
          surfaceSizes: {...frame.surfaceSizes, alerts: {width: 240.0, height: 120.0}},
          alerts: [
            (
              {
                text: "Look away from the glowing eyes",
                severity: Alarm,
                icon: iconId("status.warning"),
                countdownRemainingMs: 9000.0,
                instruction: None,
              }: F.alert
            ),
          ],
        }: F.frame
      ),
      ~surface=OverlayPreview.Alerts,
      (),
    )
  )->ignore
  equal(labels->Array.map(({text}) => text), ["Look away from", "the glowing eyes", "9.0"])
  equal(images.contents, 1)
})

verifyAsync("puts the countdown below the entire action in a narrow short window", async () => {
  let {labels, canvas} = Canvas.create()

  (
    await Canvas.draw(
      canvas,
      (
        {
          ...frame,
          scale: 150.0,
          surfaceSizes: {...frame.surfaceSizes, alerts: {width: 240.0, height: 120.0}},
          alerts: [
            (
              {
                text: "Stop Moving => Spread",
                instruction: None,
                countdownRemainingMs: 2000.0,
              }: F.alert
            ),
          ],
        }: F.frame
      ),
      ~surface=OverlayPreview.Alerts,
      (),
    )
  )->ignore
  equal(labels->Array.map(({text}) => text), ["Stop Moving =>", "Spread", "2.0"])
})

verify("joins a diagram only to the same action at the same time", () => {
  let instruction = Diagrams.screen([
    Marker({role: Safe, position: {x: 0.25, y: 0.5}, radius: 0.1}),
  ])
  let text: F.alert = {
    actionKey: "gather",
    text: "Safe spot",
    severity: Alarm,
    issuedAtMs: 3000.0,
    instruction: None,
  }
  let diagram = {...text, severity: Alert, issuedAtMs: 1000.0, instruction: Some(instruction)}
  equal(visibleAlerts({...frame, alerts: [diagram, text]}), [text, diagram])
  equal(
    visibleAlerts({...frame, alerts: [{...diagram, issuedAtMs: 3000.0}, text]}),
    [{...text, instruction: Some(instruction)}],
  )
})

verifyAsync(
  "compacts the highest severity message at the smallest window with enlarged text",
  async () => {
    let {labels, canvas, fonts} = Canvas.create()

    (
      await Canvas.draw(
        canvas,
        (
          {
            ...frame,
            scale: 150.0,
            surfaceSizes: {...frame.surfaceSizes, alerts: {width: 240.0, height: 120.0}},
            alerts: [
              (
                {
                  text: "Danger: move out of the marked area",
                  severity: Alarm,
                  instruction: None,
                  icon: iconId("status.warning"),
                }: F.alert
              ),
              ({text: "Stack", severity: Alert, instruction: None}: F.alert),
            ],
          }: F.frame
        ),
        ~surface=OverlayPreview.Alerts,
        (),
      )
    )->ignore
    equal(
      labels->Array.map(({text}) => text)->Array.join(" "),
      "Danger: move out of the marked area",
    )
    equal(labels->Array.every(({color}) => color == "#ff9692"), true)
    equal(fonts->Array.every(font => font->String.startsWith("600 16px")), true)
  },
)

verifyAsync("restores left text alignment after drawing a centered overflow count", async () => {
  let {alignments, canvas} = Canvas.create()

  (
    await Canvas.draw(
      canvas,
      ({...frame, maximumHeight: 80.0}: F.frame),
      ~surface=OverlayPreview.Alerts,
      (),
    )
  )->ignore

  (
    await Canvas.draw(
      canvas,
      ({...frame, alerts: frame.alerts->Array.slice(~start=0, ~end=1)}: F.frame),
      ~surface=OverlayPreview.Alerts,
      (),
    )
  )->ignore
  equal(alignments->Array.at(-1), Some("left"))
})

verifyAsync(
  "gives all branch candidates equal weight and emphasizes the next known events",
  async () => {
    let {fonts, canvas} = Canvas.create()

    (
      await Canvas.draw(
        canvas,
        (
          {
            ...frame,
            timeline: Array.fromInitializer(~length=4, _ =>
              F.event(
                (
                  {
                    label: "Candidate",
                    relative: true,
                    remaining: "",
                    remainingMs: 1000.0,
                  }: OverlayRows.row
                ),
              )
            )->Array.concat([
              F.event(
                ({label: "Known first", remaining: "", remainingMs: 2000.0}: OverlayRows.row),
              ),
              F.event(
                ({label: "Known second", remaining: "", remainingMs: 3000.0}: OverlayRows.row),
              ),
            ]),
          }: F.frame
        ),
        (),
      )
    )->ignore
    equal(
      fonts->Array.slice(~start=0, ~end=2)->Array.every(font => font->String.startsWith("700 ")),
      true,
    )
    equal(
      fonts->Array.slice(~start=2, ~end=4)->Array.every(font => font->String.startsWith("600 ")),
      true,
    )
    equal(fonts->Array.slice(~start=4)->Array.every(font => font->String.startsWith("400 ")), true)
  },
)

verifyAsync("reuses alert text geometry across countdown, theme and height changes", async () => {
  let {canvas, measure, labels} = Canvas.create()
  (await Canvas.draw(canvas, frame, ~surface=OverlayPreview.Alerts, ()))->ignore
  let measured = measure->Array.length

  (
    await Canvas.draw(
      canvas,
      (
        {
          ...frame,
          timeOffsetMs: 1000.0,
          style: Light,
          maximumHeight: 72.0,
          alerts: frame.alerts->Array.map((alert): F.alert => {...alert, remainingMs: 10000.0}),
        }: F.frame
      ),
      ~surface=OverlayPreview.Alerts,
      (),
    )
  )->ignore
  equal(measured > 0, true)
  equal(measure->Array.length, measured)
  equal(OverlayCanvas.width(canvas), 560.0)
  equal(labels->Array.at(-1)->Option.map(item => item.text), Some("… (+2)"))
})

verifyAsync(
  "draws separate clock countdowns, clamps at zero and retains the plain spoken text",
  async () => {
    let {canvas, labels, images, fonts, alignments, backgrounds, positions} = Canvas.create()
    let timed = (
      {
        ...frame,
        alerts: [
          (
            {
              text: "Move",
              instruction: None,
              remainingMs: 8000.0,
              countdownRemainingMs: 5100.0,
            }: F.alert
          ),
        ],
      }: F.frame
    )
    (await Canvas.draw(canvas, timed, ~surface=OverlayPreview.Alerts, ()))->ignore

    (
      await Canvas.draw(
        canvas,
        ({...timed, timeOffsetMs: 1100.0}: F.frame),
        ~surface=OverlayPreview.Alerts,
        (),
      )
    )->ignore

    (
      await Canvas.draw(
        canvas,
        ({...timed, timeOffsetMs: 6000.0}: F.frame),
        ~surface=OverlayPreview.Alerts,
        (),
      )
    )->ignore
    equal(labels->Array.map(({text}) => text), ["Move", "5.1", "Move", "4.0", "Move", "0.0"])
    contains(Canvas.loaded, (iconId("ui.clock"), "#f1f5f9"))
    equal(images.contents, 3)
    equal(alignments, ["left", "right", "left", "right", "left", "right"])
    backgrounds->Array.forEachWithIndex(((left, _, width, _, _), index) => {
      equal(
        positions
        ->Array.get(Int.fromFloat(Int.toFloat(index) *. 2.0 +. 1.0))
        ->Option.map(item => item.x),
        Some(left +. width -. 9.0),
      )
    })
    equal(
      fonts,
      Array.fromInitializer(~length=3, _ => [
        "600 20px \"Inter Variable\", \"Malgun Gothic\", sans-serif",
        "600 18px \"Inter Tabular\", \"Inter Variable\", \"Malgun Gothic\", sans-serif",
      ])->Array.flat,
    )
    equal(timed.alerts->Array.get(0)->Option.map(item => item.text), Some("Move"))
  },
)

verifyAsync(
  "keeps countdown geometry fixed across digit changes and reserves it when wrapping",
  async () => {
    let {canvas, positions, measure} = Canvas.create()
    let timed = (
      {
        ...frame,
        surfaceSizes: {...frame.surfaceSizes, alerts: {width: 240.0, height: 440.0}},
        alerts: [
          (
            {
              text: "A long combat instruction",
              instruction: None,
              countdownRemainingMs: 10000.0,
            }: F.alert
          ),
        ],
      }: F.frame
    )
    (await Canvas.draw(canvas, timed, ~surface=OverlayPreview.Alerts, ()))->ignore
    let initial = positions->Array.copy
    let measured = measure->Array.length
    clear(positions)

    (
      await Canvas.draw(
        canvas,
        ({...timed, timeOffsetMs: 100.0}: F.frame),
        ~surface=OverlayPreview.Alerts,
        (),
      )
    )->ignore
    equal(measure->Array.length, measured)
    equal(positions->Array.slice(~start=0, ~end=-1), initial->Array.slice(~start=0, ~end=-1))
    equal(positions->Array.at(-1), Some({...initial->Array.at(-1)->Option.getOrThrow, text: "9.9"}))
    equal(initial->Array.at(-1)->Option.map(item => item.text), Some("10.0"))
    equal(initial->Array.length > 2, true)
    let timer = initial->Array.at(-1)
    equal(timer->Option.isSome, true)
    initial
    ->Array.slice(~start=0, ~end=-1)
    ->Array.forEach(line => {
      equal(
        line.x +. Int.toFloat(line.text->String.length) *. 8.0 <
          timer->Option.map(item => item.x)->Option.getOr(0.0) -. 22.0,
        true,
      )
    })
  },
)

verifyAsync("keeps countdown text visible and reports a failed clock image", async () => {
  Canvas.failedOnce := true
  let {canvas, labels} = Canvas.create()
  let failed = await Canvas.draw(
    canvas,
    (
      {
        ...frame,
        alerts: [({text: "Move", instruction: None, countdownRemainingMs: 3200.0}: F.alert)],
      }: F.frame
    ),
    ~surface=OverlayPreview.Alerts,
    (),
  )
  equal(failed, true)
  equal(labels->Array.map(({text}) => text), ["Move", "3.2"])
})

verifyAsync("remeasures text when scale changes inside fixed alert bounds", async () => {
  let {canvas, measure} = Canvas.create()
  (await Canvas.draw(canvas, frame, ~surface=OverlayPreview.Alerts, ()))->ignore
  let measured = measure->Array.length

  (
    await Canvas.draw(
      canvas,
      ({...frame, scale: 150.0}: F.frame),
      ~surface=OverlayPreview.Alerts,
      (),
    )
  )->ignore
  equal(measure->Array.length > measured, true)
  equal([OverlayCanvas.width(canvas), OverlayCanvas.height(canvas)], [560.0, 440.0])
})

verifyAsync(
  "remeasures translated text but still expires alerts using the current display time",
  async () => {
    let {canvas, measure, labels} = Canvas.create()
    let initial = (
      {
        ...frame,
        alerts: [({text: "Move", instruction: None, remainingMs: 1000.0}: F.alert)],
      }: F.frame
    )
    (await Canvas.draw(canvas, initial, ~surface=OverlayPreview.Alerts, ()))->ignore
    let measured = measure->Array.length

    (
      await Canvas.draw(
        canvas,
        (
          {
            ...initial,
            alerts: [({...at(initial.alerts, 0), text: "회피", instruction: None}: F.alert)],
          }: F.frame
        ),
        ~surface=OverlayPreview.Alerts,
        (),
      )
    )->ignore
    equal(measure->Array.length > measured, true)
    clear(labels)

    (
      await Canvas.draw(
        canvas,
        ({...initial, timeOffsetMs: 1000.0}: F.frame),
        ~surface=OverlayPreview.Alerts,
        (),
      )
    )->ignore
    equal(labels, [])
    equal(OverlayCanvas.height(canvas), 1.0)
  },
)

verifyAsync(
  "bounds cached text revisions instead of retaining every changing message",
  async () => {
    let {canvas, measure} = Canvas.create()
    let original = ({...frame, alerts: [({text: "Original", instruction: None}: F.alert)]}: F.frame)
    (await Canvas.draw(canvas, original, ~surface=OverlayPreview.Alerts, ()))->ignore

    (
      await Canvas.draw(
        canvas,
        (
          {
            ...frame,
            alerts: Array.fromInitializer(~length=65, (index): F.alert => {
              text: `HP ${Driver.text(index)}`,
              instruction: None,
            }),
          }: F.frame
        ),
        ~surface=OverlayPreview.Alerts,
        (),
      )
    )->ignore
    let measured = measure->Array.length
    (await Canvas.draw(canvas, original, ~surface=OverlayPreview.Alerts, ()))->ignore
    equal(measure->Array.length > measured, true)
  },
)

verifyAsync("shows the merge together with a repeat starting on the same frame", async () => {
  let {canvas, labels} = Canvas.create()
  let scene = (
    {...frame, title: "Fight", timelineKey: "fight", timelineStatus: namedStatus}: F.frame
  )
  (await Canvas.draw(canvas, ({...scene, renderAtMs: 0.0}: F.frame), ()))->ignore

  (
    await Canvas.draw(
      canvas,
      (
        {
          ...scene,
          renderAtMs: 100.0,
          timelineStatus: (
            {
              ...namedStatus,
              signals: [
                (
                  {
                    id: "joined",
                    icon: iconId("structure.merge"),
                    label: "Merge",
                  }: OverlayRowMotion.signal
                ),
                (
                  {
                    id: "repeat",
                    icon: iconId("structure.loop"),
                    label: "Repeat 1 / 3",
                    iteration: 1,
                    persistent: true,
                  }: OverlayRowMotion.signal
                ),
              ],
            }: OverlayTimelineStatus.status
          ),
        }: F.frame
      ),
      (),
    )
  )->ignore
  equal(labels->Array.map(({text}) => text), someArray(["Merge", "Repeat 1 / 3"]))
})

verifyAsync(
  "keeps a distant mechanic visible at maximum scale in the smallest window",
  async () => {
    let {canvas, labels} = Canvas.create()

    (
      await Canvas.draw(
        canvas,
        (
          {
            ...frame,
            title: "Fight",
            scale: 150.0,
            timelineDensity: Comfortable,
            surfaceSizes: {...frame.surfaceSizes, timeline: {width: 240.0, height: 120.0}},
            timeline: [
              F.event(({label: "Later", remaining: "", remainingMs: 18000.0}: OverlayRows.row)),
            ],
          }: F.frame
        ),
        (),
      )
    )->ignore
    equal(labels->Array.map(item => item.text)->Array.includes("Later"), true)
  },
)

verifyAsync("moves a localized countdown below a label when both would overlap", async () => {
  let {canvas, positions} = Canvas.create()

  (
    await Canvas.draw(
      canvas,
      (
        {
          ...frame,
          surfaceSizes: {...frame.surfaceSizes, timeline: {width: 240.0, height: 120.0}},
          timeline: [
            F.event(
              (
                {
                  label: "Long action name",
                  remaining: "",
                  countdownLabel: "Impact",
                  originBasis: "scheduled",
                  remainingMs: 9500.0,
                }: OverlayRows.row
              ),
            ),
          ],
        }: F.frame
      ),
      (),
    )
  )->ignore
  let timer = positions->Array.find(item => item.text == "Impact ~9.5")
  equal(
    timer->Option.map(item => item.y)->Option.getOrThrow >
      positions
      ->Array.find(item => item.text == "Long action name")
      ->Option.map(item => item.y)
      ->Option.getOr(infinity),
    true,
  )
})

[0.0, 1.0, 2.0]->Array.forEach(history =>
  verify(
    `keeps all visible paths as Now and ${Driver.text(history)} history slots become available`,
    () => {
      let {canvas} = Canvas.create()
      let labels = [
        "Serpentine Scourge Left",
        "Serpentine Scourge Right",
        "Raptor Knuckles Northeast",
      ]
      let scene = (
        {
          ...frame,
          title: "Fight",
          timelineStatus: namedStatus,
          timelineDensity: Compact,
          timelineOptions: {...TimelinePreferences.defaults, history: Int.fromFloat(history)},
          timeline: [
            F.event(({label: "Soon", remaining: "", remainingMs: 2000.0}: OverlayRows.row)),
            choice("routes", labels, None, None),
          ],
        }: F.frame
      )
      let view = height =>
        viewport(
          canvas,
          (
            {
              ...scene,
              surfaceSizes: {...frame.surfaceSizes, timeline: {width: 380.0, height}},
            }: F.frame
          ),
        ).visible
      for roundIndex in Int.fromFloat(219.0) to Int.fromFloat(272.0) {
        let height = Int.toFloat(roundIndex)
        let visible = view(height)
        equal(
          visible.entries
          ->Array.filter(entry => entry.kind == Some("event"))
          ->Array.map(entry => entry.label),
          labels,
        )
        equal(visible.rows->Array.every(row => row.top +. row.height <= height -. 8.0), true)
      }
      equal(view(235.0).showNow, false)
      equal(view(236.0).showNow, true)
      equal(view(272.0).pastSlots, Int.fromFloat(history))
    },
  )
)

[219.0, 220.0]->Array.forEach(height =>
  verify(`keeps five distant events with a ${Driver.text(height)}px viewport`, () => {
    let {canvas} = Canvas.create()
    let view = viewport(
      canvas,
      (
        {
          ...frame,
          title: "Fight",
          timelineStatus: namedStatus,
          timelineDensity: Comfortable,
          surfaceSizes: {...frame.surfaceSizes, timeline: {width: 380.0, height}},
          timeline: Array.fromInitializer(
            ~length=5,
            i =>
              F.event(
                (
                  {
                    label: "Later " ++ Driver.text(i),
                    remaining: "",
                    remainingMs: 11000.0 +. Int.toFloat(i) *. 2000.0,
                  }: OverlayRows.row
                ),
              ),
          ),
        }: F.frame
      ),
    )
    equal(view.visible.entries->Array.length, 5)
  })
)

[219.0, 220.0]->Array.forEach(height =>
  verifyAsync(
    `keeps five imminent rows when crossing the history threshold at ${Driver.text(height)}px`,
    async () => {
      let {canvas, labels} = Canvas.create()

      (
        await Canvas.draw(
          canvas,
          (
            {
              ...frame,
              title: "Fight",
              timelineKey: "fight",
              renderAtMs: 0.0,
              timelineStatus: namedStatus,
              timelineDensity: Comfortable,
              surfaceSizes: {...frame.surfaceSizes, timeline: {width: 380.0, height}},
              timeline: Array.fromInitializer(
                ~length=6,
                i =>
                  F.event(
                    (
                      {
                        label: "Attack " ++ Driver.text(i),
                        remainingMs: 3000.0,
                        remaining: "",
                      }: OverlayRows.row
                    ),
                  ),
              ),
            }: F.frame
          ),
          (),
        )
      )->ignore
      equal(labels->Array.filter(({text}) => text->String.startsWith("Attack"))->Array.length, 5)
    },
  )
)

verifyAsync(
  "reserves the hidden candidate count even with a phase and a repeat label",
  async () => {
    let {canvas, labels} = Canvas.create()

    (
      await Canvas.draw(
        canvas,
        (
          {
            ...frame,
            title: "Fight",
            timelineKey: "fight",
            renderAtMs: 0.0,
            timelineStatus: (
              {
                ...namedStatus,
                signals: [
                  (
                    {
                      id: "loop",
                      icon: iconId("structure.loop"),
                      persistent: true,
                      label: "Repeat 1 / 3",
                    }: OverlayRowMotion.signal
                  ),
                ],
              }: OverlayTimelineStatus.status
            ),
            timelineDensity: Comfortable,
            surfaceSizes: {...frame.surfaceSizes, timeline: {width: 380.0, height: 120.0}},
            timeline: [
              F.event(({label: "First", remainingMs: 2000.0, remaining: ""}: OverlayRows.row)),
              F.event(({label: "Second", remainingMs: 3000.0, remaining: ""}: OverlayRows.row)),
              choice("first", ["Left", "Right"], None, None),
            ],
          }: F.frame
        ),
        (),
      )
    )->ignore
    equal(
      labels->Array.map(({text}) => text),
      someArray(["… (+2)", "Opening", "Repeat 1 / 3", "First", "Second"]),
    )
  },
)

verify("shows the nearest countdown and wakes when its ten-second bar starts", () => {
  let {canvas} = Canvas.create()
  let scene = (
    {
      ...frame,
      title: "Fight",
      surfaceSizes: {...frame.surfaceSizes, timeline: {width: 380.0, height: 120.0}},
      scale: 150.0,
      timelineOptions: {...TimelinePreferences.defaults, progressSeconds: 10},
      timeline: [
        F.event(({label: "Far", remaining: "", remainingMs: 30000.0}: OverlayRows.row)),
        F.event(({label: "Soon", remaining: "", remainingMs: 10500.0}: OverlayRows.row)),
      ],
    }: F.frame
  )
  let {visible} = viewport(canvas, scene)
  equal(visible.entries->Array.map(entry => entry.label), ["Soon"])
  partial(
    plan(OverlayPreview.Timeline, scene, 0.0, false, Some(false), Some(visible)),
    {"animated": false, "nextChangeMs": 500.0},
  )
  let later = viewport(canvas, ({...scene, timeOffsetMs: 500.0}: F.frame))
  equal(later.visible.entries->Array.map(entry => entry.label), ["Soon"])
  equal(
    plan(OverlayPreview.Timeline, scene, 500.0, false, Some(false), Some(later.visible)).animated,
    true,
  )
})

verifyAsync("keeps the Now line clear when a spare history slot appears", async () => {
  let {canvas, positions} = Canvas.create()
  let timeline = Array.fromInitializer(~length=5, i =>
    F.event(
      (
        {
          id: Driver.text(i),
          label: "Hit " ++ Driver.text(i),
          kind: "event",
          remaining: "",
          remainingMs: 3000.0,
        }: OverlayRows.row
      ),
    )
  )
  let scene = (
    {
      ...frame,
      timeline,
      timelineKey: "fight",
      timelineStatus: namedStatus,
      title: "Fight",
      surfaceSizes: {...frame.surfaceSizes, timeline: {width: 380.0, height: 220.0}},
    }: F.frame
  )
  (await Canvas.draw(canvas, ({...scene, renderAtMs: 0.0}: F.frame), ()))->ignore
  let checkClearance = async renderAtMs => {
    clear(positions)

    (
      await Canvas.draw(
        canvas,
        ({...scene, timeline: timeline->Array.slice(~start=0, ~end=4), renderAtMs}: F.frame),
        (),
      )
    )->ignore
    let now = positions->Array.find(({text}) => text == "Now")
    let hit = positions->Array.find(({text}) => text == "Hit 0")
    equal(
      hit->Option.map(item => item.y)->Option.getOr(0.0) -.
        now->Option.map(item => item.y)->Option.getOr(infinity) >= 20.0,
      true,
    )
  }
  (await checkClearance(100.0))->ignore
  (await checkClearance(125.0))->ignore
  (await checkClearance(200.0))->ignore
  (await checkClearance(400.0))->ignore
})

verifyAsync("keeps the route and repetition numbers when full names cannot fit", async () => {
  let {canvas, labels} = Canvas.create()

  (
    await Canvas.draw(
      canvas,
      (
        {
          ...frame,
          title: "Fight",
          timelineKey: "seek",
          renderAtMs: 0.0,
          scale: 150.0,
          surfaceSizes: {...frame.surfaceSizes, timeline: {width: 240.0, height: 240.0}},
          timelineStatus: (
            {
              ...namedStatus,
              signals: [
                (
                  {
                    id: "choice",
                    icon: iconId("structure.selected"),
                    persistent: true,
                    label: "Long name for path two",
                    compactLabel: "#2",
                  }: OverlayRowMotion.signal
                ),
                (
                  {
                    id: "repeat",
                    icon: iconId("structure.loop"),
                    persistent: true,
                    label: "Repeat 2 of 3",
                    iteration: 2,
                    compactLabel: "2/3",
                  }: OverlayRowMotion.signal
                ),
              ],
            }: OverlayTimelineStatus.status
          ),
        }: F.frame
      ),
      (),
    )
  )->ignore
  equal(labels->Array.map(item => item.text), someArray(["#2", "2/3"]))
})

verifyAsync("restores both an active route and its iteration after a seek", async () => {
  let {canvas, labels} = Canvas.create()

  (
    await Canvas.draw(
      canvas,
      (
        {
          ...frame,
          title: "Fight",
          timelineKey: "seek",
          renderAtMs: 0.0,
          timelineStatus: (
            {
              ...namedStatus,
              signals: [
                (
                  {
                    id: "choice",
                    icon: iconId("structure.selected"),
                    persistent: true,
                    label: "Left",
                  }: OverlayRowMotion.signal
                ),
                (
                  {
                    id: "repeat",
                    icon: iconId("structure.loop"),
                    persistent: true,
                    label: "Repeat 2 / 3",
                    iteration: 2,
                  }: OverlayRowMotion.signal
                ),
              ],
            }: OverlayTimelineStatus.status
          ),
        }: F.frame
      ),
      (),
    )
  )->ignore
  equal(labels->Array.map(({text}) => text), someArray(["Left", "Repeat 2 / 3"]))
})

[
  (OverlayTheme.Light, "#a45806", "#227a83", "#7040b8"),
  (OverlayTheme.Dark, "#ffbd76", "#7ddcdf", "#c4a7ff"),
]->Array.forEach(((style, focus, progress, selected)) =>
  verifyAsync(
    `highlights simultaneous confirmed actions independently of route selection in ${Driver.text(
        style,
      )}`,
    async () => {
      let {canvas, rectangles, labels, fonts} = Canvas.create()
      let event = ({label: "", remaining: "", remainingMs: 3500.0, kind: "event"}: OverlayRows.row)

      (
        await Canvas.draw(
          canvas,
          (
            {
              ...frame,
              style,
              title: "Fight",
              timelineKey: "fight",
              renderAtMs: 0.0,
              timelineStatus: (
                {
                  ...namedStatus,
                  signals: [
                    (
                      {
                        id: "route",
                        icon: iconId("structure.selected"),
                        confirmedOption: "left",
                        persistent: true,
                        label: "Left",
                      }: OverlayRowMotion.signal
                    ),
                  ],
                }: OverlayTimelineStatus.status
              ),
              timeline: [
                F.event(({...event, label: "Possible", route: "unresolved"}: OverlayRows.row)),
                F.event(({...event, label: "Spread", displayGroup: "one"}: OverlayRows.row)),
                F.event(({...event, label: "Stack", displayGroup: "one"}: OverlayRows.row)),
                F.event(({...event, label: "Hit", countdownLabel: "Impact"}: OverlayRows.row)),
                F.event(({...event, label: "Later", remainingMs: 4500.0}: OverlayRows.row)),
                F.event(({...event, label: "Offset", relative: true}: OverlayRows.row)),
              ],
            }: F.frame
          ),
          (),
        )
      )->ignore
      contains(labels, {"text": "Left", "color": selected})
      equal(
        rectangles->Array.filter(rect => rect.width == 3.0 && rect.color == focus)->Array.length,
        3,
      )
      equal(
        rectangles->Array.filter(rect => rect.height == 2.0)->Array.map(rect => rect.color),
        [focus, focus, progress],
      )
      ["Spread", "Stack", "Hit", "Impact 3.5"]->Array.forEach(
        text => {
          expectMatch(
            fonts->Array.get(labels->Array.findIndex(label => label.text == text)),
            /^700 /,
          )
        },
      )
    },
  )
)

[
  (OverlayTheme.Light, "#7040b8", "#8b5cf624"),
  (OverlayTheme.Dark, "#c4a7ff", "#ac86ff30"),
]->Array.forEach(((style, accent, fill)) =>
  verifyAsync(
    `uses the ${Driver.text(style)} transition palette for repeat and merge markers and notices`,
    async () => {
      let {canvas, labels, rectangles} = Canvas.create()
      let scene = (
        {
          ...frame,
          style,
          title: "Fight",
          timelineKey: "fight",
          renderAtMs: 0.0,
          timelineStatus: namedStatus,
          timeline: [
            F.event(({kind: "loop", label: "Iteration", remaining: ""}: OverlayRows.row)),
            F.event(({kind: "merge", label: "Join", remaining: ""}: OverlayRows.row)),
            F.event(({kind: "option", label: "Possible", remaining: ""}: OverlayRows.row)),
          ],
        }: F.frame
      )
      (await Canvas.draw(canvas, scene, ()))->ignore
      contains(labels, {"text": "Iteration", "color": accent})
      contains(labels, {"text": "Join", "color": accent})
      excludes(labels, {"text": "Possible", "color": accent})

      (
        await Canvas.draw(
          canvas,
          (
            {
              ...scene,
              renderAtMs: 100.0,
              timelineStatus: (
                {
                  ...namedStatus,
                  signals: [
                    (
                      {
                        id: "branch",
                        icon: iconId("structure.merge"),
                        label: "Merge",
                      }: OverlayRowMotion.signal
                    ),
                    (
                      {
                        id: "repeat",
                        icon: iconId("structure.loop"),
                        label: "Repeat 2",
                        persistent: true,
                      }: OverlayRowMotion.signal
                    ),
                  ],
                }: OverlayTimelineStatus.status
              ),
            }: F.frame
          ),
          (),
        )
      )->ignore
      contains(labels, {"text": "Merge", "color": accent})
      contains(labels, {"text": "Repeat 2", "color": accent})
      equal(rectangles->Array.filter(rect => rect.color == fill)->Array.length, 2)
    },
  )
)
