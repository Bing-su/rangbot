open ZodSchema

type alertOutputMode =
  | @as("textAndSound") TextAndSound
  | @as("sound") Sound
  | @as("text") Text
  | @as("none") None

let schema = enumeration([TextAndSound, Sound, Text, None])
let defaultMode = TextAndSound
let includesSound = mode => mode == TextAndSound || mode == Sound
let includesText = mode => mode == TextAndSound || mode == Text

type policy = {
  schema: t<alertOutputMode>,
  defaultMode: alertOutputMode,
  includesSound: alertOutputMode => bool,
  includesText: alertOutputMode => bool,
}
let alertOutput: policy = {schema, defaultMode, includesSound, includesText}
