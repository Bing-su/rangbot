// Playwright callbacks run in the browser, where each test initializes its own observations.
declare global {
  var alertReads: number | undefined;
  var arenaTextCalls: [string, number, number][] | undefined;
  var decodeReleased: boolean | undefined;
  var decodeWaiting: boolean | undefined;
  var denyCopy: boolean | undefined;
  var diagnosticCopy: string | undefined;
  var diagnosticInputSource: string | undefined;
  var diagnosticLostSource: string | undefined;
  var diagnosticOverlayHeight: number | undefined;
  var diagnosticOverlayWidth: number | undefined;
  var holdDecode: boolean | undefined;
  var holdSurfaceAck: boolean | "timeline" | "alerts" | undefined;
  var inputStartRequests: number | undefined;
  var keepInputAlive: number | undefined;
  var logCopy: string | undefined;
  var markerLabels: string[] | undefined;
  var positionMessages: string[] | undefined;
  var scaleMessages: string[] | undefined;
  var speechCancellations: number | undefined;
  var speechStarts: number | undefined;
  var structuredMessages: string[] | undefined;
  var structuredSpoken: string[] | undefined;
  var surfaceMessages: string[] | undefined;
  var timelineLabels: string[] | undefined;
  var timelinePaints: number | undefined;
  var trainingBarWidths: [number, number][] | undefined;
}

// oxlint-disable-next-line unicorn/require-module-specifiers -- Global augmentation requires a module.
export {};
