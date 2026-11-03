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
            throw new ArgumentException("Pass the full path to the ACT plugin DLL.");
        }

        string pluginPath = Path.GetFullPath(args[0]);
        Assembly assembly = Assembly.Load(File.ReadAllBytes(pluginPath));
        if (assembly.Location.Length != 0)
        {
            throw new InvalidOperationException("Expected a byte-loaded plugin without an assembly location.");
        }
        FormActMain form = (FormActMain)FormatterServices.GetUninitializedObject(typeof(FormActMain));
        IActPluginV1 plugin = (IActPluginV1)Activator.CreateInstance(assembly.GetType("Rangbot.ActPlugin.Plugin", true)!)!;
        form.ActPlugins = [new ActPluginData { pluginFile = new FileInfo(pluginPath), pluginObj = plugin }];
        ActGlobals.oFormActMain = form;
        using TabPage tab = new();
        using Label status = new();
        plugin.InitPlugin(tab, status);
        try
        {
            if (status.Text != "Rangbot ACT plugin running")
            {
                throw new InvalidOperationException("The byte-loaded plugin did not start.");
            }
            // Resolve the same byte-loaded dependency used by the plugin, including in the packaged ZIP.
            Assembly shared = AppDomain.CurrentDomain.GetAssemblies()
                .Single(candidate => candidate.GetName().Name == "Rangbot.Host" && candidate.Location.Length == 0);
            CheckEmbeddedOpcodeProfiles(shared);
            CheckDiagnosticsSnapshot(assembly);
            CheckInputSerialization(shared);
            CheckInitialZone(shared);
            CheckInitialZoneRetry(assembly, shared);
            CheckProximityQuery(assembly, shared);
            CheckProcessSource(assembly, shared);
            CheckOverlayMessage(shared);
            CheckChatFilter(shared);
            CheckPositioning(assembly);
            CheckScale(shared);
        }
        finally
        {
            plugin.DeInitPlugin();
        }
        plugin.InitPlugin(tab, status);
        plugin.DeInitPlugin();
        Console.WriteLine("Byte-loaded plugin started and stopped twice.");
    }

    private interface IRepository
    {
        public System.Diagnostics.Process GetCurrentFFXIVProcess();
        public uint GetCurrentTerritoryID();
        public string GetGameVersion();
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
        string IRepository.GetGameVersion() => "2026.10.16.0000.0000";
        uint IRepository.GetCurrentPlayerID() => 1;
        IReadOnlyList<Combatant> IRepository.GetCombatantList() => [new(1, "Player", 0, 0), new(2, "Dummy", 3, 4)];
    }

    private delegate void ProcessChangedHandler(System.Diagnostics.Process? process);
    private delegate void NetworkReceivedHandler(string connection, long epoch, byte[] packet);

    private interface IProcessEvents
    {
        public event ProcessChangedHandler ProcessChanged;
        public event NetworkReceivedHandler NetworkReceived;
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
        private event NetworkReceivedHandler? received;
        public bool NetworkReady { get; set; } = true;
        event NetworkReceivedHandler IProcessEvents.NetworkReceived
        {
            add
            {
                if (!NetworkReady)
                {
                    throw new InvalidOperationException("Network callback is not ready.");
                }
                received += value;
            }
            remove => received -= value;
        }
        public void Receive(byte[] packet) => received?.Invoke("game", 0, packet);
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

    private static void CheckProcessSource(Assembly assembly, Assembly shared)
    {
        Type hostType = assembly.GetType("Rangbot.ActPlugin.GameInputSession", true)!;
        object host = Activator.CreateInstance(hostType, BindingFlags.NonPublic | BindingFlags.Instance, null,
            [(Func<string, string, string, long>)((_, _, _) => 0)], null)!;
        FieldInfo field(string name) => hostType.GetField(name, BindingFlags.NonPublic | BindingFlags.Instance)!;
        FakePlugin plugin = new();
        FormActMain form = (FormActMain)FormatterServices.GetUninitializedObject(typeof(FormActMain));
        form.ActPlugins = [new ActPluginData { pluginFile = new FileInfo("FFXIV_ACT_Plugin.dll"), pluginObj = plugin }];
        Type bufferType = shared.GetType("Rangbot.Host.InputBuffer", true)!;
        object buffer = Activator.CreateInstance(bufferType, "process", 10, 200, (Func<long>)(() => 0), null)!;
        field("act").SetValue(host, form);
        field("input").SetValue(host, buffer);
        MethodInfo check = hostType.GetMethod("CheckProcessSubscription", BindingFlags.NonPublic | BindingFlags.Instance)!;
        plugin.Events.NetworkReady = false;
        check.Invoke(host, null);
        object processSubscription = field("processSubscription").GetValue(host)
            ?? throw new InvalidOperationException("The process handler should attach before the network handler is ready.");
        if (field("networkSubscription").GetValue(host) is not null)
        {
            throw new InvalidOperationException("An unavailable network callback must remain unsubscribed.");
        }
        plugin.Events.NetworkReady = true;
        field("nextSubscriptionAttempt").SetValue(host, 0L);
        check.Invoke(host, null);
        if (!ReferenceEquals(processSubscription, field("processSubscription").GetValue(host)))
        {
            throw new InvalidOperationException("Retrying the network callback must retain the process handler.");
        }
        plugin.Events.Raise();
        System.Collections.IEnumerable events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        if (events.Cast<object>().Any() || (long)field("snapshotRevision").GetValue(host)! != (long)field("zoneRevision").GetValue(host)!)
        {
            throw new InvalidOperationException("A process change before the first zone must permit a fresh snapshot.");
        }
        byte[] packet = new byte[64];
        BitConverter.GetBytes(packet.Length).CopyTo(packet, 0);
        BitConverter.GetBytes((ushort)864).CopyTo(packet, 18);
        BitConverter.GetBytes(0x4001F001u).CopyTo(packet, 32);
        plugin.Events.Receive(packet);
        events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        if (events.Cast<object>().Any())
        {
            throw new InvalidOperationException("Packets must wait for a known build.");
        }
        Type decoderType = shared.GetType("Rangbot.Host.FfxivPacketLogs", true)!;
        field("packetDecoder").SetValue(host, Activator.CreateInstance(decoderType, "2026.10.16.0000.0000", null, null));
        plugin.Events.Receive(packet);
        events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        object observed = events.Cast<object>().Single();
        if (observed.GetType().GetProperty("Line")!.GetValue(observed) is not string line
            || !line.EndsWith("266 10A:4001F001:0000:0000", StringComparison.Ordinal))
        {
            throw new InvalidOperationException("The public packet callback must reach the ordered input buffer.");
        }
        field("zoneObserved").SetValue(host, true);
        plugin.Events.Raise();
        plugin.Events.Receive(packet);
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

    private static void CheckInitialZoneRetry(Assembly assembly, Assembly shared)
    {
        Type hostType = assembly.GetType("Rangbot.ActPlugin.GameInputSession", true)!;
        object host = Activator.CreateInstance(hostType, BindingFlags.NonPublic | BindingFlags.Instance, null,
            [(Func<string, string, string, long>)((_, _, _) => 0)], null)!;
        System.Reflection.FieldInfo field(string name) => hostType.GetField(name, BindingFlags.NonPublic | BindingFlags.Instance)!;
        FakePlugin plugin = new() { PluginStarted = false };
        FormActMain form = (FormActMain)FormatterServices.GetUninitializedObject(typeof(FormActMain));
        form.ActPlugins = [new ActPluginData { pluginFile = new FileInfo("FFXIV_ACT_Plugin.dll"), pluginObj = plugin }];
        Type bufferType = shared.GetType("Rangbot.Host.InputBuffer", true)!;
        object buffer = Activator.CreateInstance(bufferType, "retry", 10, 200, (Func<long>)(() => 0), null)!;
        field("act").SetValue(host, form);
        field("input").SetValue(host, buffer);
        field("inputClock").SetValue(host, System.Diagnostics.Stopwatch.StartNew());
        MethodInfo attempt = hostType.GetMethod("TryRepositorySnapshots", BindingFlags.NonPublic | BindingFlags.Instance)!;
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
        if (!System.Threading.SpinWait.SpinUntil(() => (bool)field("gameVersionPublished").GetValue(host)!, 2000)
            || (bool)field("initialZoneResolved").GetValue(host)!)
        {
            throw new InvalidOperationException("A newer zone record must stop the territory retry while allowing the game version.");
        }
        // The packet source may start before the initial territory is known.
        Type decoderType = shared.GetType("Rangbot.Host.FfxivPacketLogs", true)!;
        object decoder = Activator.CreateInstance(decoderType, "2026.10.16.0000.0000", null, null)!;
        field("packetDecoder").SetValue(host, decoder);
        MethodInfo decode = decoderType.GetMethod("Decode", [typeof(long), typeof(byte[])])!;
        byte[] engagement = new byte[48];
        BitConverter.GetBytes(engagement.Length).CopyTo(engagement, 0);
        BitConverter.GetBytes((ushort)847).CopyTo(engagement, 18);
        engagement[42] = 1;
        if (((IReadOnlyList<string>)decode.Invoke(decoder, [0L, engagement])!).Count != 1)
        {
            throw new InvalidOperationException("The test must observe an engagement before the initial territory.");
        }
        field("zoneRevision").SetValue(host, 0L);
        field("snapshotNextAttempt").SetValue(host, 0L);
        if (!System.Threading.SpinWait.SpinUntil(() =>
        {
            attempt.Invoke(host, null);
            return (bool)field("initialZoneResolved").GetValue(host)!;
        }, 3000))
        {
            throw new InvalidOperationException("A later started plugin did not supply a territory.");
        }
        if (((IReadOnlyList<string>)decode.Invoke(decoder, [0L, engagement])!).Count != 1)
        {
            throw new InvalidOperationException("The initial territory must clear pre-territory packet history.");
        }
        System.Collections.IEnumerable events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        object[] observed = events.Cast<object>().ToArray();
        if (observed.Length != 2)
        {
            throw new InvalidOperationException("The game version and territory must each be queued once.");
        }
        string payload = (string)observed[0].GetType().GetProperty("Payload")!.GetValue(observed[0])!;
        Dictionary<string, object> version = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(payload);
        if ((string)version["type"] != "GameVersion" || (string)version["gameVersion"] != "2026.10.16.0000.0000")
        {
            throw new InvalidOperationException("The game version must reach the ordered queue as producer JSON.");
        }
        object snapshot = observed[1];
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

    private static void CheckProximityQuery(Assembly assembly, Assembly shared)
    {
        const string source = "0123456789abcdef0123456789abcdef";
        Type hostType = assembly.GetType("Rangbot.ActPlugin.GameInputSession", true)!;
        object host = Activator.CreateInstance(hostType, BindingFlags.NonPublic | BindingFlags.Instance, null,
            [(Func<string, string, string, long>)((_, _, _) => 0)], null)!;
        FieldInfo field(string name) => hostType.GetField(name, BindingFlags.NonPublic | BindingFlags.Instance)!;
        FormActMain form = (FormActMain)FormatterServices.GetUninitializedObject(typeof(FormActMain));
        form.ActPlugins = [new ActPluginData { pluginFile = new FileInfo("FFXIV_ACT_Plugin.dll"), pluginObj = new FakePlugin() }];
        Type bufferType = shared.GetType("Rangbot.Host.InputBuffer", true)!;
        object buffer = Activator.CreateInstance(bufferType, source, 10, 200, (Func<long>)(() => 0), null)!;
        field("act").SetValue(host, form);
        field("input").SetValue(host, buffer);
        field("inputClock").SetValue(host, System.Diagnostics.Stopwatch.StartNew());
        field("inputSource").SetValue(host, source);
        field("lastSentSequence").SetValue(host, 2L);
        Type requestType = shared.GetType("Rangbot.Host.ProximityRequest", true)!;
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
        Type type = assembly.GetType("Rangbot.Host.FfxivSnapshot", true)!;
        object? zone = type.GetMethod("TryGetTerritory")!.Invoke(null, [new FakePlugin()]);
        if (zone is not string result || result != "86")
        {
            throw new InvalidOperationException("The .NET Framework territory snapshot did not use the public repository interface.");
        }
    }

    private static void CheckScale(Assembly assembly)
    {
        Type type = assembly.GetType("Rangbot.Host.OverlayScale", true)!;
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
        Type type = assembly.GetType("Rangbot.Host.ChatFilter", true)!;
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
        Type type = assembly.GetType("Rangbot.ActPlugin.OverlayWindow", true)!;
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

    private static void CheckDiagnosticsSnapshot(Assembly assembly)
    {
        const BindingFlags instance = BindingFlags.NonPublic | BindingFlags.Instance;
        Type inputType = assembly.GetType("Rangbot.ActPlugin.GameInputSession", true)!;
        object input = Activator.CreateInstance(inputType, instance, null,
            [(Func<string, string, string, long>)((_, _, _) => 0)], null)!;
        Type diagnosticsType = assembly.GetType("Rangbot.ActPlugin.HostDiagnostics", true)!;
        object diagnostics = Activator.CreateInstance(diagnosticsType, instance | BindingFlags.Public, null, [input], null)!;
        MethodInfo reply = diagnosticsType.GetMethod("Reply", instance)!;
        List<string> messages = [];
        Action<string> post = messages.Add;
        string request = Guid.NewGuid().ToString("N");

        reply.Invoke(diagnostics, ["invalid", null, false, null, post]);
        reply.Invoke(diagnostics, [request, null, false, null, post]);
        Dictionary<string, object> message = new JavaScriptSerializer()
            .Deserialize<Dictionary<string, object>>(messages.Single());
        if (!Equals(message["kind"], "hostDiagnostics") || !Equals(message["requestId"], request)
            || !Equals(message["packetProfile"], "Unavailable") || !Equals(message["captureStatus"], "Idle")
            || message["inputSource"] is not null || message["preview"] is not null)
        {
            throw new InvalidOperationException("The diagnostic reply must describe the idle input without changing it.");
        }
    }

    private static void CheckEmbeddedOpcodeProfiles(Assembly assembly)
    {
        // Reading a real profile forces Tomlyn and its dependencies to load through the ACT bootstrap.
        Type profiles = assembly.GetType("Rangbot.Host.FfxivOpcodeProfiles", throwOnError: true)!;
        MethodInfo forBuild = profiles.GetMethod("ForBuild", BindingFlags.Static | BindingFlags.NonPublic)!;
        object? profile = forBuild.Invoke(null, ["2026.10.16.0000.0000", "Global"]);
        if (profile is null || !AppDomain.CurrentDomain.GetAssemblies().Any(dependency =>
            dependency.GetName().Name == "Tomlyn" && dependency.Location.Length == 0))
        {
            throw new InvalidOperationException("Expected the plugin to read its opcode profile using embedded Tomlyn.");
        }
    }

    private static void CheckInputSerialization(Assembly assembly)
    {
        Type bufferType = assembly.GetType("Rangbot.Host.InputBuffer", true)!;
        object buffer = Activator.CreateInstance(bufferType, "smoke", 2, 200, (Func<long>)(() => 0), null)!;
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
        Type messageType = assembly.GetType("Rangbot.Host.OverlayMessage", true)!;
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
