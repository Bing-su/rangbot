type label = (string, float, float)

// Keep the browser's Canvas receiver and full argument list through the test observer.
let install: unit => unit = %raw(`() => {
  const labels = [];
  globalThis.rangbotCanvasText = labels;
  const original = CanvasRenderingContext2D.prototype.fillText;
  CanvasRenderingContext2D.prototype.fillText = function (...args) {
    labels.push([args[0], args[1], args[2]]);
    return original.apply(this, args);
  };
}`)
@val @scope("globalThis") external recorded: array<label> = "rangbotCanvasText"
let labels = () => recorded
