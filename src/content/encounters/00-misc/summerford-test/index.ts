import type EncounterRegistration from "../../../registration";
import english from "./en.toml?raw";
import encounter from "./encounter";
import korean from "./ko.toml?raw";

const registration = {
  catalogs: { en: english, ko: korean },
  descriptionKey: "app.liveTestDescription",
  encounter,
  id: "summerford",
} satisfies EncounterRegistration;

export default registration;
