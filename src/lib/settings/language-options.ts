import { languagePreferences } from "$src/settings/language-preferences";

const names = { ko: "한국어", en: "English" };
export const languageOptions = languagePreferences.displayLanguage.options.map((value) => ({
  value,
  label: names[value],
  lang: value,
}));
