let forward = ("871", "forward")
let backward = ("872", "backward")
let left = ("873", "left")
let right = ("874", "right")

let directions = EncounterDefinition.matchEffects([forward, backward, left, right])
let longitudinal = EncounterDefinition.matchEffects([forward, backward])
let lateral = EncounterDefinition.matchEffects([left, right])
