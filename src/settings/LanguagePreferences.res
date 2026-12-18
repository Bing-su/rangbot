open ZodSchema

type display =
  | @as("ko") Korean
  | @as("en") English
type interfaceLanguage =
  | @as("system") System
  | ...display
type content =
  | @as("followUi") FollowUi
  | ...display
type log =
  | @as("followPlugin") FollowPlugin
  | ...display
type pluginLanguage =
  | @as("en") PluginEnglish
  | @as("fr") PluginFrench
  | @as("de") PluginGerman
  | @as("ja") PluginJapanese
  | @as("cn") PluginChinese
  | @as("ko") PluginKorean
  | @as("tc") PluginTraditionalChinese

type browserLanguages = array<string> => display
external logLanguageName: log => string = "%identity"
external localeName: pluginLanguage => string = "%identity"

let displays: array<display> = [Korean, English]
let displayLanguage = enumeration(displays)
let interfaceLanguage: t<interfaceLanguage> = enumeration(
  ([System, Korean, English]: array<interfaceLanguage>),
)
let contentLanguage: t<content> = enumeration(([FollowUi, Korean, English]: array<content>))
let logLanguage: t<log> = enumeration(([FollowPlugin, Korean, English]: array<log>))
let pluginLanguage = enumeration([
  PluginEnglish,
  PluginFrench,
  PluginGerman,
  PluginJapanese,
  PluginChinese,
  PluginKorean,
  PluginTraditionalChinese,
])

let fromBrowser: browserLanguages = locales =>
  locales
  ->Array.findMap(locale => {
    let primary = locale->String.split("-")->Array.get(0)->Option.map(String.toLowerCase)
    safeParse(displayLanguage, primary).data
  })
  ->Option.getOr((English: display))

@val @scope("navigator") external languages: array<string> = "languages"
let browserLanguage = () => (fromBrowser(languages) :> string)

let resolveLogLanguage = (selection, detected) =>
  selection == FollowPlugin
    ? detected->Option.map(localeName)->Option.getOr("unknown")
    : logLanguageName(selection)

type policy = {
  displayLanguage: t<display>,
  interfaceLanguage: t<interfaceLanguage>,
  contentLanguage: t<content>,
  fromBrowser: browserLanguages,
  pluginLanguage: t<pluginLanguage>,
  logLanguage: t<log>,
  resolveLogLanguage: (log, option<pluginLanguage>) => string,
}

let languagePreferences: policy = {
  displayLanguage,
  interfaceLanguage,
  contentLanguage,
  fromBrowser,
  pluginLanguage,
  logLanguage,
  resolveLogLanguage,
}
