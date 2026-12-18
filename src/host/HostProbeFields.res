type packetFamily = {
  family: string,
  opcode: float,
  minimumPayloadBytes: float,
  actualPayloadBytes: Null.t<float>,
  lengthMismatches: float,
  lastMismatchBytes: Null.t<float>,
  received: float,
  noOutput: float,
  decodeRejected: float,
  decodeLogId: Null.t<float>,
  produced: float,
  queued: float,
  queueRejected: float,
  firstSequence: Null.t<float>,
  lastSequence: Null.t<float>,
}
type replay = {
  profileMatched: bool,
  rejected: float,
  lengthMismatch: float,
  truncated: float,
  produced: float,
}
type profile =
  | @as("Active") Active
  | @as("ProfileUnavailable") ProfileUnavailable
  | @as("Unavailable") Unavailable
  | @as("WaitingForBuild") WaitingForBuild

type evidence = {
  actVersion: Null.t<string>,
  pluginVersion: Null.t<string>,
  gameBuild: Null.t<string>,
  region: Null.t<string>,
  gameSourceLost: Null.t<string>,
  inputSource: Null.t<string>,
  processSubscribed: bool,
  packetSubscribed: bool,
  packetProfile: profile,
  packetProfileIssue: Null.t<string>,
  packetCallbacks: float,
  packetAttachAttempts: float,
  packetAttachFailures: float,
  packetAttachLogId: Null.t<float>,
  packetInvalidFrames: float,
  packetHeaderChecks: float,
  territoryResets: float,
  unsupportedFamilies: array<string>,
  packetFamilies: array<packetFamily>,
  overlayReady: bool,
  overlayWidth: Null.t<float>,
  overlayHeight: Null.t<float>,
  overlayPositionVisible: Null.t<bool>,
  overlayFrameSequence: Null.t<float>,
  captureStatus: string,
  captureStarted: bool,
  captureStopped: bool,
  captureSaved: bool,
  replayStatus: string,
  replayEvidence: Null.t<replay>,
}
