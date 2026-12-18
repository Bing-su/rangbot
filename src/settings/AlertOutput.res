open ZodSchema

type alertOutputMode =
  | @as("textAndSound") TextAndSound
  | @as("sound") Sound
  | @as("text") Text
  | @as("none") None

let modes: array<alertOutputMode> = [TextAndSound, Sound, Text, None]
let schema = enumeration(modes)
let defaultMode = TextAndSound
let includesSound = mode => mode == TextAndSound || mode == Sound
let includesText = mode => mode == TextAndSound || mode == Text
