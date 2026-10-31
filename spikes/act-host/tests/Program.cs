using System.Reflection;
using System.Runtime.Serialization;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Advanced_Combat_Tracker;

internal static class Program
{
    [STAThread]
    private static int Main(string[] args)
    {
        try
        {
            Run(args);
            return 0;
        }
        catch (Exception error)
        {
            Console.Error.WriteLine(error);
            return 1;
        }
    }

    private static void Run(string[] args)
    {
        if (args.Length != 1)
        {
            throw new ArgumentException("Pass the full path to the spike DLL.");
        }

        string pluginPath = Path.GetFullPath(args[0]);
        Assembly assembly = Assembly.Load(File.ReadAllBytes(pluginPath));
        if (assembly.Location.Length != 0)
        {
            throw new InvalidOperationException("Expected a byte-loaded plugin without an assembly location.");
        }
        CheckInputSerialization(assembly);
        CheckInitialZone(assembly);
        CheckInitialZoneRetry(assembly);
        CheckProximityQuery(assembly);
        CheckProcessSource(assembly);
        CheckOverlayMessage(assembly);
        CheckChatFilter(assembly);
        CheckPositioning(assembly);
        CheckScale(assembly);

        FormActMain form = (FormActMain)FormatterServices.GetUninitializedObject(typeof(FormActMain));
        IActPluginV1 plugin = (IActPluginV1)Activator.CreateInstance(assembly.GetType("Cactbot3.ActSpike.Plugin", true)!)!;
        form.ActPlugins = [new ActPluginData { pluginFile = new FileInfo(pluginPath), pluginObj = plugin }];
        ActGlobals.oFormActMain = form;
        using TabPage tab = new();
        using Label status = new();
        plugin.InitPlugin(tab, status);
        if (status.Text != "cactbot3 host spike running")
        {
            throw new InvalidOperationException("The byte-loaded plugin did not start.");
        }
        plugin.DeInitPlugin();
        plugin.InitPlugin(tab, status);
        plugin.DeInitPlugin();
        Console.WriteLine("Byte-loaded plugin started and stopped twice.");
    }

    private interface IRepository
    {
        public System.Diagnostics.Process GetCurrentFFXIVProcess();
        public uint GetCurrentTerritoryID();
        public uint GetCurrentPlayerID();
        public IReadOnlyList<Combatant> GetCombatantList();
    }

    private sealed class Combatant(uint id, string name, float x, float y)
    {
        public uint ID { get; } = id;
        public string Name { get; } = name;
        public float PosX { get; } = x;
        public float PosY { get; } = y;
    }

    private sealed class Repository : IRepository
    {
        System.Diagnostics.Process IRepository.GetCurrentFFXIVProcess() => System.Diagnostics.Process.GetCurrentProcess();
        uint IRepository.GetCurrentTerritoryID() => 134;
        uint IRepository.GetCurrentPlayerID() => 1;
        IReadOnlyList<Combatant> IRepository.GetCombatantList() => [new(1, "Player", 0, 0), new(2, "Dummy", 3, 4)];
    }

    private delegate void ProcessChangedHandler(System.Diagnostics.Process? process);

    private interface IProcessEvents
    {
        public event ProcessChangedHandler ProcessChanged;
    }

    private sealed class ProcessEvents : IProcessEvents
    {
        private event ProcessChangedHandler? changed;
        event ProcessChangedHandler IProcessEvents.ProcessChanged
        {
            add => changed += value;
            remove => changed -= value;
        }
        public void Raise() => changed?.Invoke(null);
    }

    private sealed class FakePlugin : IActPluginV1
    {
        public bool PluginStarted { get; set; } = true;
        public IRepository DataRepository { get; } = new Repository();
        public ProcessEvents Events { get; } = new();
        public IProcessEvents DataSubscription => Events;
        public void InitPlugin(TabPage pluginScreenSpace, Label pluginStatusText) { }
        public void DeInitPlugin() { }
    }

    private static void CheckProcessSource(Assembly assembly)
    {
        Type hostType = assembly.GetType("Cactbot3.ActSpike.Host", true)!;
        object host = Activator.CreateInstance(hostType, ".")!;
        FieldInfo field(string name) => hostType.GetField(name, BindingFlags.NonPublic | BindingFlags.Instance)!;
        FakePlugin plugin = new();
        FormActMain form = (FormActMain)FormatterServices.GetUninitializedObject(typeof(FormActMain));
        form.ActPlugins = [new ActPluginData { pluginFile = new FileInfo("FFXIV_ACT_Plugin.dll"), pluginObj = plugin }];
        Type bufferType = assembly.GetType("Cactbot3.Host.InputBuffer", true)!;
        object buffer = Activator.CreateInstance(bufferType, "process", 10, 200, (Func<long>)(() => 0))!;
        field("act").SetValue(host, form);
        field("input").SetValue(host, buffer);
        MethodInfo check = hostType.GetMethod("CheckProcessSubscription", BindingFlags.NonPublic | BindingFlags.Instance)!;
        check.Invoke(host, null);
        plugin.Events.Raise();
        System.Collections.IEnumerable events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        if (events.Cast<object>().Any() || (long)field("snapshotRevision").GetValue(host)! != (long)field("zoneRevision").GetValue(host)!)
        {
            throw new InvalidOperationException("A process change before the first zone must permit a fresh snapshot.");
        }
        field("zoneObserved").SetValue(host, true);
        plugin.Events.Raise();
        events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        object loss = events.Cast<object>().Single();
        if ((string?)loss.GetType().GetProperty("Kind")!.GetValue(loss) != "sourceLost")
        {
            throw new InvalidOperationException("A process change must invalidate the active source.");
        }
        field("zoneObserved").SetValue(host, true);
        form.ActPlugins = [];
        check.Invoke(host, null);
        events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        loss = events.Cast<object>().Single();
        if ((string?)loss.GetType().GetProperty("Kind")!.GetValue(loss) != "sourceLost")
        {
            throw new InvalidOperationException("Removing the plugin must invalidate the active source.");
        }
        plugin.Events.Raise();
        events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        if (events.Cast<object>().Any())
        {
            throw new InvalidOperationException("A removed plugin must no longer deliver process events.");
        }
    }

    private static void CheckInitialZoneRetry(Assembly assembly)
    {
        Type hostType = assembly.GetType("Cactbot3.ActSpike.Host", true)!;
        object host = Activator.CreateInstance(hostType, ".")!;
        System.Reflection.FieldInfo field(string name) => hostType.GetField(name, BindingFlags.NonPublic | BindingFlags.Instance)!;
        FakePlugin plugin = new() { PluginStarted = false };
        FormActMain form = (FormActMain)FormatterServices.GetUninitializedObject(typeof(FormActMain));
        form.ActPlugins = [new ActPluginData { pluginFile = new FileInfo("FFXIV_ACT_Plugin.dll"), pluginObj = plugin }];
        Type bufferType = assembly.GetType("Cactbot3.Host.InputBuffer", true)!;
        object buffer = Activator.CreateInstance(bufferType, "retry", 10, 200, (Func<long>)(() => 0))!;
        field("act").SetValue(host, form);
        field("input").SetValue(host, buffer);
        field("inputClock").SetValue(host, System.Diagnostics.Stopwatch.StartNew());
        MethodInfo attempt = hostType.GetMethod("TryInitialZone", BindingFlags.NonPublic | BindingFlags.Instance)!;
        attempt.Invoke(host, null);
        Task first = (Task)field("snapshotTask").GetValue(host)!;
        if (!first.Wait(2000))
        {
            throw new InvalidOperationException("The first territory query did not finish.");
        }
        if ((bool)field("initialZoneResolved").GetValue(host)!)
        {
            throw new InvalidOperationException("A stopped plugin supplied a territory.");
        }
        plugin.PluginStarted = true;
        field("snapshotNextAttempt").SetValue(host, long.MaxValue);
        attempt.Invoke(host, null);
        if (!ReferenceEquals(first, field("snapshotTask").GetValue(host)))
        {
            throw new InvalidOperationException("Territory retries must be rate limited.");
        }
        field("snapshotNextAttempt").SetValue(host, 0L);
        field("zoneRevision").SetValue(host, 1L);
        attempt.Invoke(host, null);
        if (!ReferenceEquals(first, field("snapshotTask").GetValue(host)))
        {
            throw new InvalidOperationException("A newer zone record must stop the initial snapshot retry.");
        }
        field("zoneRevision").SetValue(host, 0L);
        if (!System.Threading.SpinWait.SpinUntil(() =>
        {
            attempt.Invoke(host, null);
            return (bool)field("initialZoneResolved").GetValue(host)!;
        }, 3000))
        {
            throw new InvalidOperationException("A later started plugin did not supply a territory.");
        }
        System.Collections.IEnumerable events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        object snapshot = events.Cast<object>().Single();
        if ((string?)snapshot.GetType().GetProperty("ZoneId")!.GetValue(snapshot) != "86")
        {
            throw new InvalidOperationException("The retry delivered an incorrect territory.");
        }
        object latest = field("snapshotTask").GetValue(host)!;
        bufferType.GetMethod("AddSourceLost")!.Invoke(buffer, null);
        field("initialZoneResolved").SetValue(host, false);
        field("snapshotNextAttempt").SetValue(host, 0L);
        attempt.Invoke(host, null);
        if (!ReferenceEquals(latest, field("snapshotTask").GetValue(host)))
        {
            throw new InvalidOperationException("Input loss must stop the initial snapshot retry.");
        }
    }

    private static void CheckProximityQuery(Assembly assembly)
    {
        const string source = "0123456789abcdef0123456789abcdef";
        Type hostType = assembly.GetType("Cactbot3.ActSpike.Host", true)!;
        object host = Activator.CreateInstance(hostType, ".")!;
        FieldInfo field(string name) => hostType.GetField(name, BindingFlags.NonPublic | BindingFlags.Instance)!;
        FormActMain form = (FormActMain)FormatterServices.GetUninitializedObject(typeof(FormActMain));
        form.ActPlugins = [new ActPluginData { pluginFile = new FileInfo("FFXIV_ACT_Plugin.dll"), pluginObj = new FakePlugin() }];
        Type bufferType = assembly.GetType("Cactbot3.Host.InputBuffer", true)!;
        object buffer = Activator.CreateInstance(bufferType, source, 10, 200, (Func<long>)(() => 0))!;
        field("act").SetValue(host, form);
        field("input").SetValue(host, buffer);
        field("inputClock").SetValue(host, System.Diagnostics.Stopwatch.StartNew());
        field("inputSource").SetValue(host, source);
        field("lastSentSequence").SetValue(host, 2L);
        Type requestType = assembly.GetType("Cactbot3.Host.ProximityRequest", true)!;
        object request = requestType.GetMethod("Parse")!.Invoke(null, [source + ":3:86:Dummy"])!;
        Task query = (Task)hostType.GetMethod("QueryProximityAsync", BindingFlags.NonPublic | BindingFlags.Instance)!.Invoke(host, [request])!;
        if (!query.Wait(2000))
        {
            throw new InvalidOperationException("The proximity query did not finish.");
        }
        System.Collections.IEnumerable events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        object result = events.Cast<object>().Single();
        if ((double?)result.GetType().GetProperty("Distance")!.GetValue(result) != 5
            || (long?)result.GetType().GetProperty("WatchId")!.GetValue(result) != 3)
        {
            throw new InvalidOperationException("The proximity query did not deliver the requested measurement.");
        }
    }

    private static void CheckInitialZone(Assembly assembly)
    {
        Type type = assembly.GetType("Cactbot3.Host.FfxivSnapshot", true)!;
        object? zone = type.GetMethod("TryGetTerritory")!.Invoke(null, [new FakePlugin()]);
        if (zone is not string result || result != "86")
        {
            throw new InvalidOperationException("The .NET Framework territory snapshot did not use the public repository interface.");
        }
    }

    private static void CheckScale(Assembly assembly)
    {
        Type type = assembly.GetType("Cactbot3.Host.OverlayScale", true)!;
        MethodInfo size = type.GetMethod("TryGetSize")!;
        object?[] input = ["125", null];
        if (size.Invoke(null, input) is not true || input[1] is not System.Drawing.Size actual
            || actual != new System.Drawing.Size(475, 550) || size.Invoke(null, ["126", null]) is not false)
        {
            throw new InvalidOperationException("The .NET Framework overlay scale did not enforce its bounds.");
        }
    }

    private static void CheckChatFilter(Assembly assembly)
    {
        Type type = assembly.GetType("Cactbot3.Host.ChatFilter", true)!;
        MethodInfo parse = type.GetMethod("Parse")!;
        object filter = parse.Invoke(null, ["[{\"code\":\"001D\",\"mode\":\"suffix\",\"text\":\"나무인형.\"},{\"code\":\"0038\",\"mode\":\"prefix\",\"text\":\"cactbot lang\"}]"])
            ?? throw new InvalidOperationException("The framework chat filter was rejected.");
        MethodInfo matches = type.GetMethod("Matches")!;
        if (matches.Invoke(filter, ["001D", "Player 나무인형."]) is not true
            || matches.Invoke(filter, ["001D", "private"]) is not false
            || matches.Invoke(filter, ["0038", "cactbot lang extra"]) is not true
            || matches.Invoke(filter, ["0038", "other cactbot lang"]) is not false
            || parse.Invoke(null, ["[{\"code\":1234,\"mode\":\"exact\",\"text\":\"value\"}]"]) is not null)
        {
            throw new InvalidOperationException("The framework chat filter did not enforce its rules.");
        }
    }

    private static void CheckPositioning(Assembly assembly)
    {
        Type type = assembly.GetType("Cactbot3.ActSpike.OverlayWindow", true)!;
        using Form window = (Form)Activator.CreateInstance(type)!;
        MethodInfo setPositioning = type.GetMethod("SetPositioning")!;
        PropertyInfo createParams = type.GetProperty("CreateParams", BindingFlags.Instance | BindingFlags.NonPublic)!;
        int style() => ((CreateParams)createParams.GetValue(window)!).ExStyle;
        if ((style() & 0x20) == 0)
        {
            throw new InvalidOperationException("The overlay must initially pass clicks through.");
        }
        setPositioning.Invoke(window, [true]);
        if ((style() & 0x20) != 0)
        {
            throw new InvalidOperationException("The overlay must accept clicks while positioning.");
        }
        setPositioning.Invoke(window, [false]);
        if ((style() & 0x20) == 0)
        {
            throw new InvalidOperationException("The overlay must pass clicks through after positioning.");
        }
    }

    private static void CheckInputSerialization(Assembly assembly)
    {
        Type bufferType = assembly.GetType("Cactbot3.Host.InputBuffer", true)!;
        object buffer = Activator.CreateInstance(bufferType, "smoke", 2, 200, (Func<long>)(() => 0))!;
        const string line = "01|2026-10-30T12:00:00+09:00|123|예시 \"A\"|0123456789abcdef";
        object? accepted = bufferType.GetMethod("AddLog")!.Invoke(buffer, [false, line]);
        if (accepted is not true)
        {
            throw new InvalidOperationException("Synthetic input was not accepted.");
        }
        System.Collections.IEnumerable events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        object item = events.Cast<object>().Single();
        string json = (string)item.GetType().GetMethod("ToJson")!.Invoke(item, null)!;
        Dictionary<string, object> data = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(json);
        if (data.Count != 6 || (string)data["sourceId"] != "smoke" || (string)data["kind"] != "log"
            || (bool)data["imported"] || (string)data["line"] != line
            || Convert.ToInt64(data["sequence"], System.Globalization.CultureInfo.InvariantCulture) != 1
            || Convert.ToInt64(data["elapsedMs"], System.Globalization.CultureInfo.InvariantCulture) != 0)
        {
            throw new InvalidOperationException("The .NET Framework input JSON did not match the protocol.");
        }
    }

    private static void CheckOverlayMessage(Assembly assembly)
    {
        Type messageType = assembly.GetType("Cactbot3.Host.OverlayMessage", true)!;
        MethodInfo parse = messageType.GetMethod("Parse")!;
        byte[] header = [137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 1, 124, 0, 0, 1, 184];
        string json = "{\"sourceId\":\"smoke\",\"sequence\":1,\"expiresMs\":4000,\"image\":\"" + Convert.ToBase64String(header) + "\"}";
        object? valid = parse.Invoke(null, [json, "smoke", 0L, 0L]);
        if (valid is null || messageType.GetProperty("Image")!.GetValue(valid) is not byte[]
            || parse.Invoke(null, [json, "smoke", 0L, 4000L]) is not null)
        {
            throw new InvalidOperationException("The .NET Framework overlay message validation failed.");
        }
    }
}
