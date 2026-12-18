open Instruction

let image = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
let backdrop = [
  Rect({color: "#25373e", height: 1.0, width: 1.0, x: 0.0, y: 0.0}),
  Circle({color: "#86d4bb", radius: 0.18, x: 0.5, y: 0.5}),
  Line({color: "#ffdd00", from: {x: 0.1, y: 0.1}, to: {x: 0.9, y: 0.1}, width: 0.04}),
  Polygon({color: "#ff0000", points: [{x: 0.1, y: 0.7}, {x: 0.3, y: 0.7}, {x: 0.2, y: 0.9}]}),
]
let imageTile = src => Image({src, height: 0.2, width: 0.2, x: 0.7, y: 0.7})
let elements = src => backdrop->Array.concat([imageTile(src)])

let scene = Diagrams.screen(elements(image))
let brokenScene = Diagrams.screen(elements("data:image/png;base64,AA=="))
