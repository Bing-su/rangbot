using System.Diagnostics;
using System.Reflection;
using System.Runtime.InteropServices;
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
            if (error is ReflectionTypeLoadException loading)
            {
                foreach (Exception? cause in loading.LoaderExceptions) { Console.Error.WriteLine(cause); }
            }
            return 1;
        }
    }

    private static void Run(string[] args)
    {
        if (args.Length is < 1 or > 2 || (args.Length == 2 && args[1] is not ("--startup" or "--dependencies")))
        {
            throw new ArgumentException("Pass the full path to the ACT plugin DLL, optionally followed by --startup or --dependencies.");
        }

        string pluginPath = Path.GetFullPath(args[0]);
        Stopwatch startup = Stopwatch.StartNew();
        IActPluginV1 plugin = DiscoverPlugin(pluginPath);
        Assembly assembly = plugin.GetType().Assembly;
        Console.WriteLine($"Plugin discovery: {startup.ElapsedMilliseconds} ms");
        // Leave the timed WebView startup cold. Both other modes run the same cold input checks.
        if (args.Length == 1 || args[1] == "--dependencies")
        {
            CheckMergedPlugin(assembly, pluginPath);
            if (args.Length == 2) { return; }
        }
        FormActMain form = (FormActMain)FormatterServices.GetUninitializedObject(typeof(FormActMain));
        form.ActPlugins = [new ActPluginData { pluginFile = new FileInfo(pluginPath), pluginObj = plugin }];
        ActGlobals.oFormActMain = form;
        using TabPage tab = new();
        using Label status = new();
        using Form screen = new() { Opacity = 0, ShowInTaskbar = false };
        using TabControl tabs = new();
        screen.Controls.Add(tabs);
        tabs.TabPages.Add(tab);
        screen.Show();
        Application.DoEvents();
        startup.Restart();
        plugin.InitPlugin(tab, status);
        Console.WriteLine($"Plugin initialization: {startup.ElapsedMilliseconds} ms");
        try
        {
            if (args.Length == 2)
            {
                CheckWebStartup(plugin, tab, status, startup);
                return;
            }
            if (status.Text != "Rangbot ACT plugin running")
            {
                throw new InvalidOperationException("The byte-loaded plugin did not start.");
            }
            CheckWebViewProfile(tab, pluginPath);
            CheckInputDelivery(assembly);
            CheckDiagnosticPreparation(assembly);
            CheckDiagnosticsSnapshot(assembly);
            CheckInitialZone(assembly);
            // These checks block while the host awaits; a worker thread has no unpumped WinForms context.
            Task.Run(() =>
            {
                CheckInitialZoneRetry(assembly);
                CheckInitialPlayer(assembly);
                CheckProximityQuery(assembly);
                CheckPositionQueryRefresh(assembly);
            }).GetAwaiter().GetResult();
            CheckProcessSource(assembly);
            CheckSurfaceDescriptors(assembly);
            CheckPositioning(assembly);
            CheckSurfacePositionCommands(plugin);
            CheckSurfaceReachability(assembly);
            CheckScale(assembly);
        }
        finally
        {
            plugin.DeInitPlugin();
        }
        plugin.InitPlugin(tab, status);
        plugin.DeInitPlugin();
        Console.WriteLine("Byte-loaded plugin started and stopped twice.");
    }

    private static IActPluginV1 DiscoverPlugin(string pluginPath)
    {
        Assembly assembly = Assembly.Load(File.ReadAllBytes(pluginPath));
        if (assembly.Location.Length != 0)
        {
            throw new InvalidOperationException("Expected a byte-loaded plugin without an assembly location.");
        }

        // ACT checks interfaces on every type, including internal dependencies, before InitPlugin.
        Type entry = assembly.GetTypes().Single(type => type.GetInterfaces().Contains(typeof(IActPluginV1)));
        if (!entry.IsPublic)
        {
            throw new InvalidOperationException("The ACT plugin entry point must be public.");
        }
        return (IActPluginV1)Activator.CreateInstance(entry)!;
    }

    private static void CheckWebStartup(IActPluginV1 plugin, TabPage tab, Label status, Stopwatch startup)
    {
        object host = plugin.GetType().GetField("host", BindingFlags.Instance | BindingFlags.NonPublic)!.GetValue(plugin)!;
        object input = host.GetType().GetField("gameInput", BindingFlags.Instance | BindingFlags.NonPublic)!.GetValue(host)!;
        Control view = tab.Controls[0];
        PropertyInfo core = view.GetType().GetProperty("CoreWebView2")!;
        PropertyInfo clock = input.GetType().GetProperty("InputClock", BindingFlags.Instance | BindingFlags.NonPublic)!;
        long? coreReady = null;
        long longestPumpPass = startup.ElapsedMilliseconds;
        long longestUiQueueDelay = 0;
        // A DoEvents pass can service many messages; measure posted-callback delay separately from its total duration.
        using System.Threading.Timer responsiveness = new(_ =>
        {
            long postedAt = startup.ElapsedMilliseconds;
            try
            {
                tab.BeginInvoke(new Action(() => longestUiQueueDelay = Math.Max(longestUiQueueDelay, startup.ElapsedMilliseconds - postedAt)));
            }
            catch (InvalidOperationException)
            {
                // Closing the owned test window can race the final timer callback.
            }
        }, null, 0, 10);
        // Pump a real WinForms parent like ACT, rather than charging its first-window setup to WebView2.
        while (clock.GetValue(input) is null && startup.ElapsedMilliseconds < 30_000)
        {
            long dispatchStarted = startup.ElapsedMilliseconds;
            Application.DoEvents();
            longestPumpPass = Math.Max(longestPumpPass, startup.ElapsedMilliseconds - dispatchStarted);
            if (coreReady is null && core.GetValue(view) is not null) { coreReady = startup.ElapsedMilliseconds; }
            if (status.Text.Contains("failed")) { throw new InvalidOperationException(status.Text); }
            Thread.Sleep(1);
        }
        if (clock.GetValue(input) is null) { throw new TimeoutException("The bundled app did not prepare live input."); }
        foreach (string name in new[] { "overlay", "alertsOverlay" })
        {
            Form overlay = (Form)host.GetType().GetField(name, BindingFlags.Instance | BindingFlags.NonPublic)!.GetValue(host)!;
            if (!overlay.Visible || !overlay.IsHandleCreated)
            {
                throw new InvalidOperationException("Native surfaces must be prepared before the first live source starts.");
            }
        }
        Console.WriteLine($"WebView core ready: {coreReady} ms; live input ready: {startup.ElapsedMilliseconds} ms; longest pump pass: {longestPumpPass} ms; UI queue delay: {longestUiQueueDelay} ms");
        CheckImmediateInput(host, input);
    }

    private static void CheckImmediateInput(object host, object input)
    {
        const BindingFlags instance = BindingFlags.Instance | BindingFlags.NonPublic;
        System.Windows.Forms.Timer timer = (System.Windows.Forms.Timer)host.GetType().GetField("timer", instance)!.GetValue(host)!;
        timer.Stop();
        object buffer = input.GetType().GetField("input", instance)!.GetValue(input)!;
        long target = (long)buffer.GetType().GetProperty("LatestSequence", instance)!.GetValue(buffer)! + 2;
        MethodInfo broadcast = input.GetType().GetMethod("TryBroadcast", instance)!;
        PropertyInfo sent = input.GetType().GetProperty("LastSentSequence", instance)!;
        Stopwatch delivery = Stopwatch.StartNew();
        Task.Run(() =>
        {
            for (int index = 0; index < 2; index++)
            {
                if (broadcast.Invoke(input, ["{\"type\":\"BroadcastMessage\",\"source\":\"delivery-check\",\"msg\":{\"ordinal\":" + index + "}}"]) is not true)
                {
                    throw new InvalidOperationException("The delivery probe could not enqueue input.");
                }
            }
        }).GetAwaiter().GetResult();
        // The heartbeat is stopped: only producer notifications can deliver these numbered records.
        while ((long)sent.GetValue(input)! < target && delivery.ElapsedMilliseconds < 5000)
        {
            Application.DoEvents();
            Thread.Sleep(1);
        }
        if ((long)sent.GetValue(input)! < target) { throw new TimeoutException("Input delivery still depends on the polling timer."); }
        Console.WriteLine($"Two ordered inputs delivered with heartbeat stopped: {delivery.ElapsedMilliseconds} ms");
    }

    private static void CheckInputDelivery(Assembly assembly)
    {
        Type type = assembly.GetType("Rangbot.ActPlugin.InputDelivery", true)!;
        Queue<Action> dispatches = new();
        int delivered = 0;
        Action? request = null;
        using IDisposable delivery = (IDisposable)Activator.CreateInstance(type, BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic,
            null, [new Action<Action>(dispatches.Enqueue), new Action(() =>
            {
                delivered++;
                if (delivered == 1) { request!(); }
            })], null)!;
        MethodInfo method = type.GetMethod("Request", BindingFlags.Instance | BindingFlags.NonPublic)!;
        request = () => method.Invoke(delivery, null);
        request(); request(); request();
        if (dispatches.Count != 1 || delivered != 0) { throw new InvalidOperationException("Input notifications must coalesce without draining on the producer."); }
        dispatches.Dequeue()();
        if (dispatches.Count != 1 || delivered != 1) { throw new InvalidOperationException("Input arriving during a drain must schedule another pass."); }
        dispatches.Dequeue()();
        request();
        delivery.Dispose();
        dispatches.Dequeue()();
        request();
        if (dispatches.Count != 0 || delivered != 2) { throw new InvalidOperationException("Disposed input delivery must ignore queued and future callbacks."); }
    }

    private static void CheckDiagnosticPreparation(Assembly assembly)
    {
        Type inputType = assembly.GetType("Rangbot.ActPlugin.GameInputSession", true)!;
        using IDisposable input = (IDisposable)Activator.CreateInstance(inputType, BindingFlags.Instance | BindingFlags.NonPublic,
            null, [new Func<string, string, string, long>((_, _, _) => 0)], null)!;
        Type type = assembly.GetType("Rangbot.ActPlugin.HostDiagnostics", true)!;
        object diagnostics = Activator.CreateInstance(type, BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic,
            null, [input], null)!;
        MethodInfo prepare = type.GetMethod("PrepareAsync", BindingFlags.Instance | BindingFlags.NonPublic)!;
        MethodInfo post = type.GetMethod("PostLive", BindingFlags.Instance | BindingFlags.NonPublic)!;
        List<string> messages = new();
        object[] arguments = [(0L, 0L, 0L, 0L, 0L, 0L), new Action<string>(messages.Add)];
        post.Invoke(diagnostics, arguments);
        if (messages.Count != 0)
        {
            throw new InvalidOperationException("Polling must not initialize a cold capture serializer on the UI thread.");
        }
        // No WinForms context is pumped here: serializer preparation must complete on a worker.
        Task.Run(() => (Task)prepare.Invoke(diagnostics, null)!).GetAwaiter().GetResult();
        post.Invoke(diagnostics, arguments);
        if (!messages.Any(message => new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(message)["kind"] is "packetCaptureStatus"))
        {
            throw new InvalidOperationException("Capture diagnostics must resume after preparation.");
        }
        messages.Clear();
        post.Invoke(diagnostics, arguments);
        if (messages.Count != 1 || !messages[0].Contains("\"kind\":\"spikeCounts\""))
        {
            throw new InvalidOperationException("Unchanged optional status must leave only the counts heartbeat.");
        }
        type.GetMethod("RefreshCapture", BindingFlags.Instance | BindingFlags.NonPublic)!.Invoke(diagnostics, null);
        messages.Clear();
        post.Invoke(diagnostics, arguments);
        if (messages.Count != 3)
        {
            throw new InvalidOperationException("A newly opened panel must receive both status snapshots again.");
        }
    }

    private sealed class PreparationContext : SynchronizationContext
    {
        private readonly System.Collections.Concurrent.ConcurrentQueue<Action> continuations = new();
        public override void Post(SendOrPostCallback callback, object? state) => continuations.Enqueue(() => callback(state));

        internal void Complete(Task task)
        {
            Stopwatch timeout = Stopwatch.StartNew();
            while (!task.IsCompleted && timeout.ElapsedMilliseconds < 5000)
            {
                while (continuations.TryDequeue(out Action? continuation)) { continuation(); }
                Thread.Sleep(1);
            }
            if (!task.IsCompleted) { throw new TimeoutException("Page preparation did not complete."); }
            task.GetAwaiter().GetResult();
        }
    }

    private sealed class ConfigErrorCase
    {
        public object Rules { get; set; } = null!;
        public Dictionary<string, object> Expected { get; set; } = null!;
    }

    private static void CheckPagePreparation(Assembly assembly)
    {
        Type type = assembly.GetType("Rangbot.ActPlugin.GameInputSession", true)!;
        using IDisposable input = (IDisposable)Activator.CreateInstance(type, BindingFlags.Instance | BindingFlags.NonPublic,
            null, [new Func<string, string, string, long>((_, _, _) => 0)], null)!;
        MethodInfo start = type.GetMethod("StartPageAsync", BindingFlags.Instance | BindingFlags.NonPublic)!;
        SynchronizationContext? previous = SynchronizationContext.Current;
        PreparationContext context = new();
        SynchronizationContext.SetSynchronizationContext(context);
        try
        {
            int ownerThread = Environment.CurrentManagedThreadId;
            List<string> results = new();
            Action<string> started = _ =>
            {
                if (Environment.CurrentManagedThreadId != ownerThread)
                {
                    throw new InvalidOperationException("Page notifications must return to the UI thread.");
                }
                results.Add("started");
            };
            Task<bool> Start(string json) => (Task<bool>)start.Invoke(input, [json, started, new Action<string>(results.Add)])!;

            // Hold the worker queue to prove ACT can return before compilation, even during a retry.
            TaskCompletionSource<bool> gate = new();
            type.GetField("pagePreparation", BindingFlags.Instance | BindingFlags.NonPublic)!.SetValue(input, gate.Task);
            Task<bool> superseded = Start("[]");
            Task<bool> current = Start("""[{"code":"0038","mode":"regex","text":"^rangbot start$"}]""");
            if (superseded.IsCompleted || current.IsCompleted || results.Count != 0)
            {
                throw new InvalidOperationException("Page preparation must yield while its worker is busy.");
            }
            gate.SetResult(true);
            context.Complete(Task.WhenAll(superseded, current));
            if (superseded.Result || !current.Result || !results.SequenceEqual(["started"]))
            {
                throw new InvalidOperationException("Only the newest prepared page may start.");
            }
            JavaScriptSerializer serializer = new();
            string fixtures = File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "input-config-errors.json"));
            foreach (KeyValuePair<string, ConfigErrorCase> sample in serializer.Deserialize<Dictionary<string, ConfigErrorCase>>(fixtures))
            {
                results.Clear();
                Task<bool> invalid = Start(serializer.Serialize(sample.Value.Rules));
                context.Complete(invalid);
                if (invalid.Result || results.Count != 1)
                {
                    throw new InvalidOperationException($"Expected one config error for {sample.Key}.");
                }
                Dictionary<string, object> expected = sample.Value.Expected;
                Dictionary<string, object> actual = serializer.Deserialize<Dictionary<string, object>>(results[0]);
                if (actual.Count != expected.Count || expected.Any(pair => !Equals(actual[pair.Key], pair.Value)))
                {
                    throw new InvalidOperationException($"Unexpected {sample.Key} message: {results[0]}");
                }
            }
            results.Clear();
            Task<bool> disposed = Start("[]");
            input.Dispose();
            context.Complete(disposed);
            if (disposed.Result || results.Count != 0)
            {
                throw new InvalidOperationException("Disposal must invalidate in-flight preparation.");
            }
        }
        finally
        {
            SynchronizationContext.SetSynchronizationContext(previous);
        }
    }

    private static void CheckWebViewProfile(TabPage tab, string pluginPath)
    {
        // Byte-loaded assemblies have no location; the profile must follow ACT's registered DLL path.
        Control view = tab.Controls[0];
        object properties = view.GetType().GetProperty("CreationProperties")!.GetValue(view)!;
        object? folder = properties.GetType().GetProperty("UserDataFolder")!.GetValue(properties);
        if (!Equals(folder, Path.Combine(Path.GetDirectoryName(pluginPath)!, "Rangbot.WebView2")))
        {
            throw new InvalidOperationException("WebView2 must store its profile beside the registered plugin DLL.");
        }
    }

    private static void CheckPacketCapture(Assembly assembly)
    {
        // Exercise JSON serialization in the byte-loaded .NET Framework plugin.
        Type type = assembly.GetType("Rangbot.Host.PacketCapture", true)!;
        object capture = Activator.CreateInstance(type, ["KR", "2026.11.25.0000.0000", new Version(3, 0), 100L, false])!;
        byte[] packet = new byte[32 + 1080];
        BitConverter.GetBytes((uint)packet.Length).CopyTo(packet, 0);
        BitConverter.GetBytes((ushort)360).CopyTo(packet, 18);
        type.GetMethod("Add")!.Invoke(capture, [2_147_483_748L, packet]);
        type.GetMethod("Stop")!.Invoke(capture, null);
        using StringWriter writer = new();
        type.GetMethod("Write")!.Invoke(capture, [writer]);
        Dictionary<string, object> document = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(writer.ToString());
        if (!Equals(document["kind"], "packet_capture") || !Equals(document["format_version"], 1))
        {
            throw new InvalidOperationException("ACT must write the versioned capture JSON contract.");
        }
        using StringReader reader = new(writer.ToString());
        object evidence = type.GetMethod("Replay", BindingFlags.NonPublic | BindingFlags.Static)!
            .Invoke(null, [reader, Type.Missing, Type.Missing, Type.Missing, Type.Missing])!;
        if (!Equals(evidence.GetType().GetProperty("Packets")!.GetValue(evidence), 1)
            || !Equals(evidence.GetType().GetProperty("ElapsedMs")!.GetValue(evidence), 2_147_483_648L))
        {
            throw new InvalidOperationException("ACT must replay capture JSON without narrowing elapsed milliseconds.");
        }
    }

    private static void CheckWebViewLoader(Type host, string directory)
    {
        MethodInfo configure = host.GetMethod("ConfigureWebViewLoader", BindingFlags.NonPublic | BindingFlags.Static)!;
        string missing = Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString("N"));
        T Reject<T>(Architecture architecture) where T : Exception
        {
            try
            {
                configure.Invoke(null, [missing, architecture]);
            }
            catch (TargetInvocationException error) when (error.InnerException is T cause)
            {
                return cause;
            }
            throw new InvalidOperationException($"Expected {typeof(T).Name} for {architecture}.");
        }

        Reject<PlatformNotSupportedException>(Architecture.Arm);
        (Architecture, string)[] platforms =
        [
            (Architecture.X86, "win-x86"),
            (Architecture.X64, "win-x64"),
            (Architecture.Arm64, "win-arm64"),
        ];
        foreach ((Architecture architecture, string runtime) in platforms)
        {
            FileNotFoundException error = Reject<FileNotFoundException>(architecture);
            if (error.FileName != Path.Combine(missing, "runtimes", runtime, "native", "WebView2Loader.dll"))
            {
                throw new InvalidOperationException($"Wrong loader path for {architecture}: {error.FileName}");
            }
        }
        using IDisposable lifetime = (IDisposable)Activator.CreateInstance(host, [directory])!;
        configure.Invoke(null, [directory, RuntimeInformation.ProcessArchitecture]);
        Reject<InvalidOperationException>(RuntimeInformation.ProcessArchitecture);
    }

    private static void CheckMergedPlugin(Assembly assembly, string pluginPath)
    {
        // Run from the same byte-loaded DLL that ACT discovered, without a resolver.
        string directory = Path.GetDirectoryName(pluginPath)!;
        Type host = assembly.GetType("Rangbot.ActPlugin.Host", true)!;
        CheckWebViewLoader(host, directory);
        foreach (string name in new[] { "Jint.Engine", "Tomlyn.TomlSerializer", "System.Runtime.CompilerServices.Unsafe",
            "Microsoft.Web.WebView2.Core.CoreWebView2Environment", "Microsoft.Web.WebView2.WinForms.WebView2" })
        {
            if (assembly.GetType(name, true)!.Assembly != assembly)
            {
                throw new InvalidOperationException($"Expected a merged type: {name}");
            }
        }
        CheckFirstBow(assembly);
        CheckPagePreparation(assembly);
        CheckChatFilter(assembly);
        CheckEmbeddedOpcodeProfiles(assembly);
        CheckPacketCapture(assembly);
        CheckInputSerialization(assembly);
        Console.WriteLine("Merged ACT dependencies passed.");
    }

    private interface IRepository
    {
        public System.Diagnostics.Process? GetCurrentFFXIVProcess();
        public uint GetCurrentTerritoryID();
        public string GetGameVersion();
        public int GetSelectedLanguageID();
        public uint GetCurrentPlayerID();
        public IReadOnlyList<Combatant> GetCombatantList();
    }

    private sealed class Combatant(uint id, string name, float x, float y, int job = 21)
    {
        public uint ID { get; } = id;
        public string Name { get; } = name;
        public float PosX { get; } = x;
        public float PosY { get; } = y;
        public int Job { get; } = job;
    }

    private sealed class Repository : IRepository
    {
        public bool GameAttached { get; set; } = true;
        public string GameVersion { get; set; } = "2026.11.25.0000.0000";
        public uint Territory { get; set; } = 134;
        public int PlayerJob { get; set; } = 21;
        public Action? CombatantsRead { get; set; }
        System.Diagnostics.Process? IRepository.GetCurrentFFXIVProcess() => GameAttached ? System.Diagnostics.Process.GetCurrentProcess() : null;
        uint IRepository.GetCurrentTerritoryID() => Territory;
        string IRepository.GetGameVersion() => GameVersion;
        int IRepository.GetSelectedLanguageID() => 6;
        uint IRepository.GetCurrentPlayerID() => 1;
        IReadOnlyList<Combatant> IRepository.GetCombatantList()
        {
            Combatant[] actors = [new(1, "Player", 0, 0, PlayerJob), new(2, "Dummy", 3, 4)];
            CombatantsRead?.Invoke();
            return actors;
        }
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
        public void Raise(System.Diagnostics.Process? process = null) => changed?.Invoke(process);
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
        private readonly Repository repository = new();
        public bool PluginStarted { get; set; } = true;
        public bool GameAttached { set => repository.GameAttached = value; }
        public string GameVersion { set => repository.GameVersion = value; }
        public uint Territory { set => repository.Territory = value; }
        public int PlayerJob { set => repository.PlayerJob = value; }
        public Action? CombatantsRead { set => repository.CombatantsRead = value; }
        public IRepository DataRepository => repository;
        public ProcessEvents Events { get; } = new();
        public IProcessEvents DataSubscription => Events;
        public void InitPlugin(TabPage pluginScreenSpace, Label pluginStatusText) { }
        public void DeInitPlugin() { }
    }

    private static void CheckProcessSource(Assembly assembly)
    {
        Type hostType = assembly.GetType("Rangbot.ActPlugin.GameInputSession", true)!;
        object host = Activator.CreateInstance(hostType, BindingFlags.NonPublic | BindingFlags.Instance, null,
            [(Func<string, string, string, long>)((_, _, _) => 0)], null)!;
        FieldInfo field(string name) => hostType.GetField(name, BindingFlags.NonPublic | BindingFlags.Instance)!;
        FakePlugin plugin = new();
        FormActMain form = (FormActMain)FormatterServices.GetUninitializedObject(typeof(FormActMain));
        form.ActPlugins = [new ActPluginData { pluginFile = new FileInfo("FFXIV_ACT_Plugin.dll"), pluginObj = plugin }];
        Type bufferType = assembly.GetType("Rangbot.Host.InputBuffer", true)!;
        object buffer = Activator.CreateInstance(bufferType, "process", 10, 200, (Func<long>)(() => 0), null, null)!;
        field("act").SetValue(host, form);
        field("input").SetValue(host, buffer);
        field("inputSource").SetValue(host, "process");
        MethodInfo check = hostType.GetMethod("CheckProcessSubscription", BindingFlags.NonPublic | BindingFlags.Instance)!;
        plugin.Events.NetworkReady = false;
        check.Invoke(host, null);
        object processSubscription = field("processSubscription").GetValue(host)
            ?? throw new InvalidOperationException("The process handler should attach before the network handler is ready.");
        if (field("networkSubscription").GetValue(host) is not null)
        {
            throw new InvalidOperationException("An unavailable network callback must remain unsubscribed.");
        }
        // The repository can publish a build while the packet callback is still unavailable.
        const string publishedVersion = "2026.11.25.0000.0000";
        field("publishedGameVersion").SetValue(host, publishedVersion);
        plugin.Events.NetworkReady = true;
        field("nextSubscriptionAttempt").SetValue(host, 0L);
        check.Invoke(host, null);
        if (!ReferenceEquals(processSubscription, field("processSubscription").GetValue(host)))
        {
            throw new InvalidOperationException("Retrying the network callback must retain the process handler.");
        }
        MethodInfo profileStatus = hostType.GetMethod("GetPacketProfileStatus", BindingFlags.NonPublic | BindingFlags.Instance)!;
        if (!Equals(field("publishedGameVersion").GetValue(host), publishedVersion)
            || !Equals(profileStatus.Invoke(host, null)?.ToString(), "WaitingForBuild"))
        {
            throw new InvalidOperationException("A late packet subscription must preserve the published version while waiting for its own profile.");
        }
        MethodInfo countLine = hostType.GetMethod("CountLine", BindingFlags.NonPublic | BindingFlags.Instance)!;
        LogLineEventArgs callback = (LogLineEventArgs)FormatterServices.GetUninitializedObject(typeof(LogLineEventArgs));
        FieldInfo originalLine = typeof(LogLineEventArgs).GetField(nameof(LogLineEventArgs.originalLogLine))!;
        const string opaqueWorld = "32|2026-10-30T12:00:00.0000000+09:00|0";
        originalLine.SetValue(callback, opaqueWorld);
        countLine.Invoke(host, [false, callback]);
        long startupRevision = (long)field("zoneRevision").GetValue(host)!;
        plugin.Events.Raise();
        System.Collections.IEnumerable events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        object startupRecord = events.Cast<object>().Single();
        long newRevision = (long)field("zoneRevision").GetValue(host)!;
        if (!Equals(startupRecord.GetType().GetProperty("Line")!.GetValue(startupRecord), opaqueWorld)
            || newRevision <= startupRevision || (long)field("snapshotRevision").GetValue(host)! != newRevision)
        {
            throw new InvalidOperationException("An opaque startup record must reach the page and leave the initial snapshot eligible after a process change.");
        }
        byte[] packet = new byte[64];
        BitConverter.GetBytes(packet.Length).CopyTo(packet, 0);
        BitConverter.GetBytes((ushort)185).CopyTo(packet, 18);
        BitConverter.GetBytes(0x4001F001u).CopyTo(packet, 32);
        plugin.Events.Receive(packet);
        events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        if (events.Cast<object>().Any())
        {
            throw new InvalidOperationException("Packets must wait for a known build.");
        }
        Type decoderType = assembly.GetType("Rangbot.Host.FfxivPacketLogs", true)!;
        field("packetDecoder").SetValue(host, Activator.CreateInstance(decoderType, "2026.11.25.0000.0000", null, "Global"));
        plugin.Events.Receive(packet);
        events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        object observed = events.Cast<object>().Single();
        if (observed.GetType().GetProperty("Line")!.GetValue(observed) is not string line
            || !line.EndsWith("266 10A:4001F001:0000:0000", StringComparison.Ordinal))
        {
            throw new InvalidOperationException("The public packet callback must reach the ordered input buffer.");
        }
        using (System.Diagnostics.Process process = System.Diagnostics.Process.GetCurrentProcess())
        {
            field("observedGameProcess").SetValue(host, process);
            long revision = (long)field("zoneRevision").GetValue(host)!;
            plugin.Events.Raise(process);
            if ((long)field("zoneRevision").GetValue(host)! != revision)
            {
                throw new InvalidOperationException("The attached callback must pass through the process identity.");
            }
        }
        MethodInfo invalidate = hostType.GetMethod("InvalidateGameSource", BindingFlags.NonPublic | BindingFlags.Instance)!;
        // Exercise the poll detecting a replacement before the process notification arrives.
        invalidate.Invoke(host, [true]);
        PropertyInfo activeSource = hostType.GetProperty("InputSource", BindingFlags.NonPublic | BindingFlags.Instance)!;
        if (activeSource.GetValue(host) is not null)
        {
            throw new InvalidOperationException("The lost source must stop accepting overlay frames before its terminal record is delivered.");
        }
        plugin.Events.Raise();
        plugin.Events.Receive(packet);
        MethodInfo drain = hostType.GetMethod("Drain", BindingFlags.NonPublic | BindingFlags.Instance)!;
        List<object> delivered = [];
        InvalidOperationException postFailure = new("Simulated WebView post failure.");
        object? failedRecord = null;
        try
        {
            drain.Invoke(host, [(Action<object>)(item =>
            {
                failedRecord = item;
                throw postFailure;
            }), true]);
        }
        catch (TargetInvocationException error) when (ReferenceEquals(error.InnerException, postFailure))
        {
            // The next drain should retry this same terminal record.
        }
        drain.Invoke(host, [(Action<object>)delivered.Add, true]);
        originalLine.SetValue(callback, "01|time|86|Zone|hash");
        countLine.Invoke(host, [false, callback]);
        countLine.Invoke(host, [true, callback]);
        drain.Invoke(host, [(Action<object>)delivered.Add, true]);
        object loss = delivered.Single();
        if (!ReferenceEquals(failedRecord, loss) || (string?)loss.GetType().GetProperty("Kind")!.GetValue(loss) != "sourceLost"
            || (string?)field("gameSourceLost").GetValue(host) != "process")
        {
            throw new InvalidOperationException("A process change must invalidate packet input even before the first territory.");
        }
        object filter = assembly.GetType("Rangbot.Host.ChatFilter", true)!.GetMethod("Parse")!.Invoke(null, ["[]"])!;
        string? replacementSource = null;
        MethodInfo start = hostType.GetMethod("StartPage", BindingFlags.NonPublic | BindingFlags.Instance)!;
        start.Invoke(host, [filter, (Action<string>)(source => replacementSource = source)]);
        if (replacementSource is null || replacementSource == "process" || !Equals(activeSource.GetValue(host), replacementSource))
        {
            throw new InvalidOperationException("A reconnect must acknowledge and activate a fresh source.");
        }
        buffer = field("input").GetValue(host)!;
        field("packetDecoder").SetValue(host, Activator.CreateInstance(decoderType, "2026.11.25.0000.0000", null, "Global"));
        plugin.Events.Receive(packet);
        delivered.Clear();
        drain.Invoke(host, [(Action<object>)delivered.Add, true]);
        Type eventType = loss.GetType();
        PropertyInfo kind = eventType.GetProperty("Kind")!;
        PropertyInfo sourceId = eventType.GetProperty("SourceId")!;
        PropertyInfo sequence = eventType.GetProperty("Sequence")!;
        if (delivered.Count != 2
            || !Equals(kind.GetValue(delivered[0]), "log") || !Equals(kind.GetValue(delivered[1]), "tick")
            || delivered.Any(item => !Equals(sourceId.GetValue(item), replacementSource))
            || !Equals(sequence.GetValue(delivered[0]), 1L) || !Equals(sequence.GetValue(delivered[1]), 2L))
        {
            throw new InvalidOperationException("The replacement source must deliver its first packet before its heartbeat.");
        }
        form.ActPlugins = [];
        check.Invoke(host, null);
        events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        loss = events.Cast<object>().Single();
        if (!Equals(kind.GetValue(loss), "sourceLost") || !Equals(sourceId.GetValue(loss), replacementSource)
            || !Equals(sequence.GetValue(loss), 3L) || !Equals(field("gameSourceLost").GetValue(host), "process"))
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

    private static void CheckInitialPlayer(Assembly assembly)
    {
        Type type = assembly.GetType("Rangbot.ActPlugin.GameInputSession", true)!;
        object host = Activator.CreateInstance(type, BindingFlags.NonPublic | BindingFlags.Instance, null,
            [(Func<string, string, string, long>)((_, _, _) => 0)], null)!;
        FakePlugin plugin = new() { Territory = 0 };
        FormActMain form = (FormActMain)FormatterServices.GetUninitializedObject(typeof(FormActMain));
        form.ActPlugins = [new ActPluginData { pluginFile = new FileInfo("FFXIV_ACT_Plugin.dll"), pluginObj = plugin }];
        Type bufferType = assembly.GetType("Rangbot.Host.InputBuffer", true)!;
        object buffer = Activator.CreateInstance(bufferType, "startup", 20, 200, (Func<long>)(() => 0), null, null)!;
        type.GetField("act", BindingFlags.NonPublic | BindingFlags.Instance)!.SetValue(host, form);
        type.GetField("input", BindingFlags.NonPublic | BindingFlags.Instance)!.SetValue(host, buffer);
        MethodInfo read = type.GetMethod("AddRepositorySnapshotsAsync", BindingFlags.NonPublic | BindingFlags.Instance)!;
        ((Task)read.Invoke(host, [0L, 0L, true])!).GetAwaiter().GetResult();
        System.Collections.IEnumerable events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        Dictionary<string, object>[] records = events.Cast<object>().Select(item =>
            new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(
                (string)item.GetType().GetMethod("ToJson")!.Invoke(item, null)!)).ToArray();
        Dictionary<string, object>? player = records.SingleOrDefault(record => Equals(record["kind"], "playerSnapshot"));
        if (player is null || !Equals(player["playerId"], "00000001") || !Equals(player["job"], 21))
        {
            throw new InvalidOperationException("The first connection must publish the observed player and job without a territory change.");
        }
        // A later initial territory clears the engine world; unchanged player evidence must follow it again.
        plugin.Territory = 134;
        ((Task)read.Invoke(host, [0L, 0L, true])!).GetAwaiter().GetResult();
        events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        string[] kinds = events.Cast<object>().Select(item => (string)item.GetType().GetProperty("Kind")!.GetValue(item)!).ToArray();
        if (kinds.Length != 2 || kinds[0] != "zoneSnapshot" || kinds[1] != "playerSnapshot")
        {
            throw new InvalidOperationException("A delayed initial territory must republish the unchanged player snapshot after the zone.");
        }
        ((Task)read.Invoke(host, [0L, 1L, false])!).GetAwaiter().GetResult();
        events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        if (events.Cast<object>().Any())
        {
            throw new InvalidOperationException("Unchanged player snapshots must not flood the input queue.");
        }
        plugin.PlayerJob = 24;
        ((Task)read.Invoke(host, [0L, 1L, false])!).GetAwaiter().GetResult();
        events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        object changed = events.Cast<object>().Single();
        Dictionary<string, object> changedPlayer = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(
            (string)changed.GetType().GetMethod("ToJson")!.Invoke(changed, null)!);
        if (!Equals(changedPlayer["job"], 24))
        {
            throw new InvalidOperationException("A repository job change must publish without changing territory.");
        }
        plugin.PlayerJob = 256;
        ((Task)read.Invoke(host, [0L, 1L, false])!).GetAwaiter().GetResult();
        events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        if (events.Cast<object>().Any())
        {
            throw new InvalidOperationException("An invalid Int32 job must not wrap into a fabricated byte job.");
        }
        plugin.PlayerJob = 21;
        void deliverPlayerLog(string line)
        {
            LogLineEventArgs callback = (LogLineEventArgs)FormatterServices.GetUninitializedObject(typeof(LogLineEventArgs));
            typeof(LogLineEventArgs).GetField(nameof(LogLineEventArgs.originalLogLine))!.SetValue(callback, line);
            type.GetMethod("CountLine", BindingFlags.NonPublic | BindingFlags.Instance)!.Invoke(host, [false, callback]);
        }
        plugin.CombatantsRead = () => deliverPlayerLog("12|2026-11-07T12:00:00+09:00|24|5456|326|6259|135|186|340|5456|380|3863|135|186|2628|1530|380|1260|0");
        ((Task)read.Invoke(host, [0L, 1L, false])!).GetAwaiter().GetResult();
        events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        if (events.Cast<object>().Any(item => Equals(item.GetType().GetProperty("Kind")!.GetValue(item), "playerSnapshot")))
        {
            throw new InvalidOperationException("An in-flight repository read must not overwrite a newer job log.");
        }
        // A player log arriving during the repository read makes the in-flight player snapshot stale.
        plugin.CombatantsRead = () => deliverPlayerLog("02|2026-11-07T12:00:00+09:00|00000002|New Player|0");
        ((Task)read.Invoke(host, [0L, 1L, false])!).GetAwaiter().GetResult();
        events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        if (events.Cast<object>().Any(item => Equals(item.GetType().GetProperty("Kind")!.GetValue(item), "playerSnapshot")))
        {
            throw new InvalidOperationException("An in-flight repository read must not overwrite a newer player identity.");
        }
    }

    private static void CheckInitialZoneRetry(Assembly assembly)
    {
        Type hostType = assembly.GetType("Rangbot.ActPlugin.GameInputSession", true)!;
        object host = Activator.CreateInstance(hostType, BindingFlags.NonPublic | BindingFlags.Instance, null,
            [(Func<string, string, string, long>)((_, _, _) => 0)], null)!;
        System.Reflection.FieldInfo field(string name) => hostType.GetField(name, BindingFlags.NonPublic | BindingFlags.Instance)!;
        FakePlugin plugin = new() { PluginStarted = false };
        FormActMain form = (FormActMain)FormatterServices.GetUninitializedObject(typeof(FormActMain));
        form.ActPlugins = [new ActPluginData { pluginFile = new FileInfo("FFXIV_ACT_Plugin.dll"), pluginObj = plugin }];
        Type bufferType = assembly.GetType("Rangbot.Host.InputBuffer", true)!;
        object buffer = Activator.CreateInstance(bufferType, "retry", 10, 200, (Func<long>)(() => 0), null, null)!;
        field("act").SetValue(host, form);
        field("input").SetValue(host, buffer);
        field("inputSource").SetValue(host, "retry");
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
        if (!System.Threading.SpinWait.SpinUntil(() => field("publishedGameVersion").GetValue(host) is not null, 2000)
            || (bool)field("initialZoneResolved").GetValue(host)!)
        {
            throw new InvalidOperationException("A newer zone record must stop the territory retry while allowing the game version.");
        }
        MethodInfo logLanguage = hostType.GetMethod("ReadLogLanguage", BindingFlags.Instance | BindingFlags.NonPublic)!;
        if (!Equals(logLanguage.Invoke(host, null), "ko"))
        {
            throw new InvalidOperationException("The repository locale must remain available without a packet subscription.");
        }
        // The packet source may start before the initial territory is known.
        Type decoderType = assembly.GetType("Rangbot.Host.FfxivPacketLogs", true)!;
        object decoder = Activator.CreateInstance(decoderType, "2026.11.25.0000.0000", null, "Global")!;
        field("packetDecoder").SetValue(host, decoder);
        MethodInfo decode = decoderType.GetMethod("Decode", [typeof(long), typeof(byte[])])!;
        byte[] engagement = new byte[48];
        BitConverter.GetBytes(engagement.Length).CopyTo(engagement, 0);
        BitConverter.GetBytes((ushort)772).CopyTo(engagement, 18);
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
        // A late notification for the process that supplied the snapshot must preserve that snapshot.
        long revision = (long)field("zoneRevision").GetValue(host)!;
        MethodInfo notify = hostType.GetMethod("OnGameProcessChanged", BindingFlags.NonPublic | BindingFlags.Instance)!;
        using (System.Diagnostics.Process process = System.Diagnostics.Process.GetCurrentProcess())
        {
            notify.Invoke(host, [field("processSubscriptionRevision").GetValue(host), process]);
        }
        if ((long)field("zoneRevision").GetValue(host)! != revision)
        {
            throw new InvalidOperationException("A duplicate process notification invalidated a current snapshot.");
        }
        System.Collections.IEnumerable events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        // Player publication is checked separately; these assertions track metadata retry ordering.
        object[] observed = events.Cast<object>().Where(item =>
            !Equals(item.GetType().GetProperty("Kind")!.GetValue(item), "playerSnapshot")).ToArray();
        if (observed.Length != 5)
        {
            throw new InvalidOperationException("The version, three memory registrations and territory must each be queued once.");
        }
        string payload = (string)observed[0].GetType().GetProperty("Payload")!.GetValue(observed[0])!;
        Dictionary<string, object> version = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(payload);
        if ((string)version["type"] != "GameVersion" || (string)version["gameVersion"] != "2026.11.25.0000.0000")
        {
            throw new InvalidOperationException("The game version must reach the ordered queue as producer JSON.");
        }
        string[] memoryNames = ["260:rangbot:InCombat:1", "261:rangbot:CombatantMemory:1", "265:rangbot:ContentFinderSettings:1"];
        for (int index = 0; index < memoryNames.Length; index++)
        {
            object registration = observed[index + 1];
            if (registration.GetType().GetProperty("Line")!.GetValue(registration) is not string line
                || !line.EndsWith(memoryNames[index], StringComparison.Ordinal))
            {
                throw new InvalidOperationException("Memory registrations must reach the queue before any territory snapshot.");
            }
        }
        object snapshot = observed[4];
        if ((string?)snapshot.GetType().GetProperty("ZoneId")!.GetValue(snapshot) != "86")
        {
            throw new InvalidOperationException("The retry delivered an incorrect territory.");
        }
        plugin.Events.NetworkReady = false;
        hostType.GetMethod("CheckProcessSubscription", BindingFlags.NonPublic | BindingFlags.Instance)!.Invoke(host, null);
        if (field("processSubscription").GetValue(host) is null || field("networkSubscription").GetValue(host) is not null)
        {
            throw new InvalidOperationException("The test requires the process-only subscription.");
        }
        const string updatedVersion = "2026.10.17.0000.0000";
        plugin.GameVersion = updatedVersion;
        field("snapshotNextAttempt").SetValue(host, 0L);
        attempt.Invoke(host, null);
        if (!System.Threading.SpinWait.SpinUntil(
            () => Equals(field("publishedGameVersion").GetValue(host), updatedVersion), 2000))
        {
            throw new InvalidOperationException("A refreshed repository version must publish without a packet callback.");
        }
        events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        object update = events.Cast<object>().Single();
        payload = (string)update.GetType().GetProperty("Payload")!.GetValue(update)!;
        version = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(payload);
        if (!Equals(version["gameVersion"], updatedVersion))
        {
            throw new InvalidOperationException("The ordered version update must carry the refreshed build.");
        }
        plugin.GameAttached = false;
        field("snapshotNextAttempt").SetValue(host, 0L);
        attempt.Invoke(host, null);
        if (!System.Threading.SpinWait.SpinUntil(
            () => (bool)bufferType.GetProperty("HasLostInput")!.GetValue(buffer)!, 2000))
        {
            throw new InvalidOperationException("A confirmed repository detach must invalidate the established source.");
        }
        if ((string?)field("gameSourceLost").GetValue(host) != "retry")
        {
            throw new InvalidOperationException("Repository detach must identify the lost source for diagnostics.");
        }
        object latest = field("snapshotTask").GetValue(host)!;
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
        Type hostType = assembly.GetType("Rangbot.ActPlugin.GameInputSession", true)!;
        object host = Activator.CreateInstance(hostType, BindingFlags.NonPublic | BindingFlags.Instance, null,
            [(Func<string, string, string, long>)((_, _, _) => 0)], null)!;
        FieldInfo field(string name) => hostType.GetField(name, BindingFlags.NonPublic | BindingFlags.Instance)!;
        FormActMain form = (FormActMain)FormatterServices.GetUninitializedObject(typeof(FormActMain));
        form.ActPlugins = [new ActPluginData { pluginFile = new FileInfo("FFXIV_ACT_Plugin.dll"), pluginObj = new FakePlugin() }];
        Type bufferType = assembly.GetType("Rangbot.Host.InputBuffer", true)!;
        object buffer = Activator.CreateInstance(bufferType, source, 10, 200, (Func<long>)(() => 0), null, null)!;
        field("act").SetValue(host, form);
        field("input").SetValue(host, buffer);
        field("inputClock").SetValue(host, System.Diagnostics.Stopwatch.StartNew());
        field("inputSource").SetValue(host, source);
        field("lastSentSequence").SetValue(host, 2L);
        Type combatantRequestType = assembly.GetType("Rangbot.Host.PositionQueryRequest", true)!;
        object combatantRequest = combatantRequestType.GetMethod("Parse")!
            .Invoke(null, [source + "|2|2:0:1|1000|10000|0||name:86:Dummy"])!;
        Task combatantQuery = (Task)hostType.GetMethod("QueryCombatantsAsync", BindingFlags.NonPublic | BindingFlags.Instance)!
            .Invoke(host, [combatantRequest])!;
        if (!combatantQuery.Wait(2000))
        {
            throw new InvalidOperationException("The named combatant query did not finish.");
        }
        System.Collections.IEnumerable events = (System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!;
        object reply = events.Cast<object>().Single();
        string payload = (string)reply.GetType().GetProperty("Payload")!.GetValue(reply)!;
        Dictionary<string, object> envelope = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(payload);
        Dictionary<string, object> observation = (Dictionary<string, object>)envelope["result"];
        if (!Equals(envelope["requestId"], "2:0:1") || !Equals(observation["kind"], "distance")
            || Convert.ToDouble(observation["distance"], System.Globalization.CultureInfo.InvariantCulture) != 5
            || Convert.ToInt64(observation["sampledAtMs"], System.Globalization.CultureInfo.InvariantCulture) < 0)
        {
            throw new InvalidOperationException("The named combatant reply must correlate the measurement and sample time.");
        }
    }

    private static void CheckPositionQueryRefresh(Assembly assembly)
    {
        const string source = "0123456789abcdef0123456789abcdef";
        Type hostType = assembly.GetType("Rangbot.ActPlugin.GameInputSession", true)!;
        object host = Activator.CreateInstance(hostType, BindingFlags.NonPublic | BindingFlags.Instance, null,
            [(Func<string, string, string, long>)((_, _, _) => 0)], null)!;
        FieldInfo field(string name) => hostType.GetField(name, BindingFlags.NonPublic | BindingFlags.Instance)!;
        Type bufferType = assembly.GetType("Rangbot.Host.InputBuffer", true)!;
        object buffer = Activator.CreateInstance(bufferType, source, 10, 200, (Func<long>)(() => 0), null, null)!;
        Stopwatch clock = Stopwatch.StartNew();
        System.Threading.SpinWait.SpinUntil(() => clock.ElapsedMilliseconds > 0);
        clock.Stop();
        field("input").SetValue(host, buffer);
        field("inputClock").SetValue(host, clock);
        field("inputSource").SetValue(host, source);
        Type requestType = assembly.GetType("Rangbot.Host.PositionQueryRequest", true)!;
        Task query(string id, long deadline = 10000, string required = "")
        {
            object request = requestType.GetMethod("Parse")!.Invoke(null, [$"{source}|0|{id}|0|{deadline}|0|{required}|10FF0001"])!;
            return (Task)hostType.GetMethod("QueryCombatantsAsync", BindingFlags.NonPublic | BindingFlags.Instance)!
                .Invoke(host, [request])!;
        }
        void snapshot(long sampledAt, string? heading = null)
        {
            Dictionary<uint, Dictionary<string, string>> actors = new()
            {
                [0x10FF0001] = new() { ["PosX"] = "12", ["PosY"] = "34" },
            };
            if (heading is not null)
            {
                actors[0x10FF0001]["Heading"] = heading;
            }
            Type snapshotType = Nullable.GetUnderlyingType(field("positionSnapshot").FieldType)!;
            field("positionSnapshot").SetValue(host,
                Activator.CreateInstance(snapshotType, buffer, 0L, 0L, sampledAt, actors));
        }
        string[] drain() => ((System.Collections.IEnumerable)bufferType.GetMethod("Drain")!.Invoke(buffer, null)!)
            .Cast<object>().Select(item => (string)item.GetType().GetProperty("Payload")!.GetValue(item)!).ToArray();
        string[] receive(int count)
        {
            List<string> replies = new();
            if (!System.Threading.SpinWait.SpinUntil(() =>
            {
                replies.AddRange(drain());
                return replies.Count >= count;
            }, 2000))
            {
                throw new InvalidOperationException("Acquisition did not publish the expected replies.");
            }
            return replies.ToArray();
        }
        void cancel(string id, Task task)
        {
            hostType.GetMethod("CancelPositionQuery", BindingFlags.NonPublic | BindingFlags.Instance)!
                .Invoke(host, [source + "|" + id]);
            if (!task.Wait(2000))
            {
                throw new InvalidOperationException("Accepted acquisition did not stop after cancellation.");
            }
        }
        void published()
        {
            TaskCompletionSource<bool> updated = (TaskCompletionSource<bool>)field("memorySampleUpdated").GetValue(host)!;
            field("memorySampleUpdated").SetValue(host, new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously));
            updated.SetResult(true);
        }

        snapshot(0);
        TaskCompletionSource<bool> scan = new();
        field("memoryReadTask").SetValue(host, scan.Task);
        Task first = query("first");
        Task second = query("second");
        if (first.IsCompleted || second.IsCompleted || drain().Length != 0
            || !ReferenceEquals(field("memoryReadTask").GetValue(host), scan.Task))
        {
            throw new InvalidOperationException("Stale queries must share the pending scan without replying early.");
        }
        snapshot(clock.ElapsedMilliseconds);
        scan.SetResult(true);
        published();
        string[] replies = receive(2);
        if (replies.Length != 2 || replies.Any(reply => !reply.Contains("\"x\":12,\"y\":34"))
            || !replies.Any(reply => reply.Contains("\"requestId\":\"first\""))
            || !replies.Any(reply => reply.Contains("\"requestId\":\"second\"")))
        {
            throw new InvalidOperationException("Both queries must receive the refreshed coordinates with their own IDs.");
        }
        cancel("first", first);
        cancel("second", second);
        scan = new();
        field("memoryReadTask").SetValue(host, scan.Task);
        Task cached = query("cached");
        if (cached.IsCompleted || drain().Length != 1
            || !ReferenceEquals(field("memoryReadTask").GetValue(host), scan.Task))
        {
            throw new InvalidOperationException("A fresh cache must reply without waiting for another scan.");
        }
        snapshot(clock.ElapsedMilliseconds);
        published();
        if (receive(1).Length != 1 || cached.IsCompleted)
        {
            throw new InvalidOperationException("An unacknowledged reply must allow a newer sample with the same request ID.");
        }
        cancel("cached", cached);
        snapshot(0);
        Task invalidated = query("invalidated");
        field("zoneRevision").SetValue(host, 1L);
        scan.SetResult(true);
        published();
        if (!invalidated.Wait(2000))
        {
            throw new InvalidOperationException("Invalidated acquisition did not finish.");
        }
        if (drain().Length != 0)
        {
            throw new InvalidOperationException("A territory change must discard the pending query.");
        }
        field("zoneRevision").SetValue(host, 0L);
        Task missing = query("missing");
        if (missing.IsCompleted || drain().Length != 0)
        {
            throw new InvalidOperationException("A failed refresh must keep acquisition pending.");
        }
        hostType.GetMethod("CancelPositionQuery", BindingFlags.NonPublic | BindingFlags.Instance)!
            .Invoke(host, ["fedcba9876543210fedcba9876543210|missing"]);
        if (missing.IsCompleted)
        {
            throw new InvalidOperationException("A foreign source must not cancel acquisition.");
        }
        hostType.GetMethod("CancelPositionQuery", BindingFlags.NonPublic | BindingFlags.Instance)!
            .Invoke(host, [source + "|missing"]);
        if (!missing.Wait(2000) || drain().Length != 0)
        {
            throw new InvalidOperationException("Cancellation must end acquisition without a reply.");
        }
        Task later = query("later");
        snapshot(clock.ElapsedMilliseconds);
        published();
        if (receive(1).Length != 1 || later.IsCompleted)
        {
            throw new InvalidOperationException("A later periodic sample must satisfy a previously unsuitable cache.");
        }
        cancel("later", later);
        Task headingQuery = query("heading", required: "heading");
        if (headingQuery.IsCompleted || drain().Length != 0)
        {
            throw new InvalidOperationException("Fresh coordinates without a required heading must stay pending.");
        }
        snapshot(clock.ElapsedMilliseconds, "0");
        published();
        if (receive(1).Length != 1 || headingQuery.IsCompleted)
        {
            throw new InvalidOperationException("A later complete sample must satisfy required heading acquisition.");
        }
        cancel("heading", headingQuery);
        Task unacknowledged = query("unacknowledged", clock.ElapsedMilliseconds + 30);
        if (drain().Length != 1)
        {
            throw new InvalidOperationException("A fresh candidate must precede acknowledgement expiry.");
        }
        clock.Start();
        if (!unacknowledged.Wait(2000))
        {
            throw new InvalidOperationException("Acquisition must expire even after publishing an unacknowledged candidate.");
        }
        field("positionSnapshot").SetValue(host, null);
        Task expired = query("expired", clock.ElapsedMilliseconds + 30);
        if (!expired.Wait(2000) || drain().Length != 0)
        {
            throw new InvalidOperationException("Acquisition must expire even when no memory scan completes.");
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
        Type windowType = assembly.GetType("Rangbot.ActPlugin.OverlayWindow", true)!;
        using Form alerts = (Form)Activator.CreateInstance(windowType, BindingFlags.NonPublic | BindingFlags.Instance, null, [560], null)!;
        if (windowType.GetMethod("TrySetScale")!.Invoke(alerts, ["125"]) is not true || alerts.ClientSize.Width != 560)
        {
            throw new InvalidOperationException("Text scale must preserve the independently chosen alert width.");
        }
    }

    private static void CheckFirstBow(Assembly assembly)
    {
        // Exercise the first real emote before any other regex match warms the interpreter.
        Type type = assembly.GetType("Rangbot.Host.ChatFilter", true)!;
        object filter = type.GetMethod("Parse")!.Invoke(null,
            ["""[{"code":"001D","mode":"regex","text":".*You bow courteously to the striking dummy\\.?"},{"code":"001D","mode":"regex","text":".*나무인형에게 공손하게 인사합니다\\.?"}]"""])!;
        using IDisposable lifetime = (IDisposable)filter;
        if (type.GetMethod("Matches")!.Invoke(filter, ["001D", "테스트 참가자가 나무인형에게 공손하게 인사합니다."]) is not true)
        {
            throw new InvalidOperationException("The first bow after a cold .NET Framework startup must match.");
        }
    }

    private static void CheckChatFilter(Assembly assembly)
    {
        Type type = assembly.GetType("Rangbot.Host.ChatFilter", true)!;
        MethodInfo parse = type.GetMethod("Parse")!;
        object filter = parse.Invoke(null, ["[{\"code\":\"001D\",\"mode\":\"suffix\",\"text\":\"나무인형.\"},{\"code\":\"0038\",\"mode\":\"prefix\",\"text\":\"rangbot probe\"}]"])
            ?? throw new InvalidOperationException("The framework chat filter was rejected.");
        MethodInfo matches = type.GetMethod("Matches")!;
        if (matches.Invoke(filter, ["001D", "Player 나무인형."]) is not true
            || matches.Invoke(filter, ["001D", "private"]) is not false
            || matches.Invoke(filter, ["0038", "rangbot probe extra"]) is not true
            || matches.Invoke(filter, ["0038", "other rangbot probe"]) is not false
            || parse.Invoke(null, ["[{\"code\":1234,\"mode\":\"exact\",\"text\":\"value\"}]"]) is not null)
        {
            throw new InvalidOperationException("The framework chat filter did not enforce its rules.");
        }
        object regexFilter = parse.Invoke(null, ["""[{"code":"001D","mode":"regex","text":"a\\sb|c.d|\\b(?i:wave)\\b"}]"""])
            ?? throw new InvalidOperationException("The framework regex filter was rejected.");
        if (matches.Invoke(regexFilter, ["001D", "a\u00A0b"]) is not true
            || matches.Invoke(regexFilter, ["001D", "c\u2028d"]) is not false
            || matches.Invoke(regexFilter, ["001D", "c\u0085d"]) is not true
            || matches.Invoke(regexFilter, ["001D", "WAVE"]) is not true)
        {
            throw new InvalidOperationException("The framework regex filter did not preserve ECMAScript matching.");
        }
        // A larger preparation budget must never become the ACT callback's matching budget.
        using IDisposable slowFilter = (IDisposable)(parse.Invoke(null, ["""[{"code":"001D","mode":"regex","text":"(a+)+b"}]"""])
            ?? throw new InvalidOperationException("The framework slow regex filter was rejected."));
        System.Diagnostics.Stopwatch timer = System.Diagnostics.Stopwatch.StartNew();
        if (matches.Invoke(slowFilter, ["001D", new string('a', 4000) + "bx"]) is not false
            || timer.Elapsed >= TimeSpan.FromMilliseconds(500)
            || matches.Invoke(slowFilter, ["001D", "aab"]) is not true)
        {
            throw new InvalidOperationException("The framework regex must time out promptly and remain reusable.");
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
        System.Drawing.Point original = window.Location;
        System.Drawing.Size originalSize = window.ClientSize;
        setPositioning.Invoke(window, [true]);
        if ((style() & 0x20) != 0)
        {
            throw new InvalidOperationException("The overlay must accept clicks while positioning.");
        }
        window.Location = new System.Drawing.Point(original.X + 10, original.Y + 10);
        window.ClientSize = new System.Drawing.Size(640, 520);
        type.GetMethod("CancelPositioning", BindingFlags.Instance | BindingFlags.NonPublic)!.Invoke(window, null);
        if (window.Location != original || window.ClientSize != originalSize || (style() & 0x20) == 0)
        {
            throw new InvalidOperationException("Cancel must restore the position and click-through.");
        }
        setPositioning.Invoke(window, [true]);
        setPositioning.Invoke(window, [false]);
        if ((style() & 0x20) == 0)
        {
            throw new InvalidOperationException("The overlay must pass clicks through after positioning.");
        }
    }

    private static void CheckSurfacePositionCommands(IActPluginV1 plugin)
    {
        const BindingFlags instance = BindingFlags.Instance | BindingFlags.NonPublic;
        object host = plugin.GetType().GetField("host", instance)!.GetValue(plugin)!;
        object bridge = host.GetType().GetField("webView", instance)!.GetValue(host)!;
        MethodInfo dispatch = bridge.GetType().GetMethod("PositionSurface", instance)!;
        foreach (string surface in new[] { "timeline", "alerts" })
        {
            FieldInfo windowField = host.GetType().GetField(surface == "timeline" ? "overlay" : "alertsOverlay", instance)!;
            Form window = (Form)windowField.GetValue(host)!;
            System.Drawing.Point original = window.Location;
            List<string> replies = [];
            Dictionary<string, object> command(string action)
            {
                replies.Clear();
                dispatch.Invoke(bridge, [surface, action, (Action<string>)replies.Add]);
                Dictionary<string, object> response = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(replies.Single());
                if (!Equals(response["surface"], surface))
                {
                    throw new InvalidOperationException("Geometry responses must identify the selected surface.");
                }
                return response;
            }
            try
            {
                windowField.SetValue(host, null);
                dispatch.Invoke(bridge, [surface, "on", (Action<string>)replies.Add]);
                Dictionary<string, object> unavailable = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(replies[0]);
                if (replies.Count != 2 || !Equals(unavailable["surface"], surface) || unavailable["enabled"] is not false
                    || !Equals(unavailable["kind"], "positionStatus") || replies[1] != "{\"kind\":\"overlayStatus\",\"ok\":false}")
                {
                    throw new InvalidOperationException("An unavailable surface must end the pending edit and report a failure.");
                }
            }
            finally
            {
                windowField.SetValue(host, window);
            }
            Dictionary<string, object> enabled = command("on");
            if ((string)enabled["kind"] != "positionStatus" || enabled["enabled"] is not true
                || command("set:30,30")["ok"] is not false)
            {
                throw new InvalidOperationException("Both surfaces must enable dragging and reject restores while moving.");
            }
            window.Location = new System.Drawing.Point(original.X + 10, original.Y + 10);
            Dictionary<string, object> cancelled = command("cancel");
            if ((string)cancelled["kind"] != "positionStatus" || cancelled["enabled"] is not false
                || cancelled.ContainsKey("position") || window.Location != original)
            {
                throw new InvalidOperationException("Cancel must restore the original position without saving it.");
            }
            command("on");
            window.Location = new System.Drawing.Point(original.X + 10, original.Y + 10);
            window.ClientSize = new System.Drawing.Size(640, 520);
            Dictionary<string, object> finished = command("off");
            Dictionary<string, object> position = (Dictionary<string, object>)finished["position"];
            Dictionary<string, object> size = (Dictionary<string, object>)finished["size"];
            if ((string)finished["kind"] != "positionStatus" || finished["enabled"] is not false
                || (int)position["left"] != window.Left || (int)position["top"] != window.Top
                || (int)size["width"] != 640 || (int)size["height"] != 520)
            {
                throw new InvalidOperationException("Finish must report the selected surface's actual position.");
            }
            Dictionary<string, object> invalid = command("set:not-an-integer,45");
            if (command("set:30,30,901,520")["ok"] is not false)
            {
                throw new InvalidOperationException("Invalid dimensions must be rejected before changing the window.");
            }
            Dictionary<string, object> restored = command(FormattableString.Invariant($"set:{original.X},{original.Y},560,300"));
            if ((string)invalid["kind"] != "positionRestore" || invalid["ok"] is not false
                || (string)restored["kind"] != "positionRestore" || restored["ok"] is not true || window.Location != original
                || window.ClientSize != new System.Drawing.Size(560, 300))
            {
                throw new InvalidOperationException("Both surfaces must validate coordinates and preserve their reply kinds.");
            }
        }
    }

    private static void CheckSurfaceReachability(Assembly assembly)
    {
        Type type = assembly.GetType("Rangbot.ActPlugin.OverlayWindow", true)!;
        using Form window = (Form)Activator.CreateInstance(type)!;
        System.Drawing.Rectangle area = Screen.AllScreens.OrderBy(screen => screen.WorkingArea.Top).First().WorkingArea;
        // Display removal can leave even a previously saved window entirely outside the desktop.
        window.Location = new System.Drawing.Point(area.Left + 40, area.Top - 500);
        MethodInfo update = type.GetMethod("UpdatePixels", BindingFlags.Instance | BindingFlags.NonPublic)!;
        if (update.Invoke(window, [new byte[380 * 120 * 4], 380, 120]) is not true
            || type.GetProperty("IsPositionVisible", BindingFlags.Instance | BindingFlags.NonPublic)!.GetValue(window) is not true
            || window.ClientSize != new System.Drawing.Size(380, 120))
        {
            throw new InvalidOperationException("An unreachable live window must recover onto an available monitor without changing its chosen size.");
        }
        System.Drawing.Point original = window.Location;
        type.GetMethod("SetPositioning")!.Invoke(window, [true]);
        if (update.Invoke(window, [new byte[380 * 120 * 4], 380, 120]) is not true
            || type.GetProperty("IsPositionVisible", BindingFlags.Instance | BindingFlags.NonPublic)!.GetValue(window) is not true)
        {
            throw new InvalidOperationException("An unreachable positioning sample must become draggable.");
        }
        type.GetMethod("CancelPositioning", BindingFlags.Instance | BindingFlags.NonPublic)!.Invoke(window, null);
        if (window.Location != original) { throw new InvalidOperationException("Cancel must retain the original saved position."); }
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

        reply.Invoke(diagnostics, ["invalid", null, null, post]);
        reply.Invoke(diagnostics, [request, null, null, post]);
        Dictionary<string, object> message = new JavaScriptSerializer()
            .Deserialize<Dictionary<string, object>>(messages.Single());
        if (!Equals(message["kind"], "hostDiagnostics") || !Equals(message["requestId"], request)
            || !Equals(message["packetProfile"], "Unavailable") || !Equals(message["captureStatus"], "Idle")
            || message["inputSource"] is not null || message.ContainsKey("preview"))
        {
            throw new InvalidOperationException("The diagnostic reply must describe the idle input without changing it.");
        }
    }

    private static void CheckEmbeddedOpcodeProfiles(Assembly assembly)
    {
        Type profiles = assembly.GetType("Rangbot.Host.FfxivOpcodeProfiles", throwOnError: true)!;
        MethodInfo forBuild = profiles.GetMethod("ForBuild", BindingFlags.Static | BindingFlags.NonPublic)!;
        object? profile = forBuild.Invoke(null, ["2026.11.25.0000.0000", "Global"]);
        if (profile is null)
        {
            throw new InvalidOperationException("Expected the plugin to read its embedded opcode profile.");
        }
    }

    private static void CheckInputSerialization(Assembly assembly)
    {
        Type bufferType = assembly.GetType("Rangbot.Host.InputBuffer", true)!;
        object buffer = Activator.CreateInstance(bufferType, "smoke", 2, 200, (Func<long>)(() => 0), null, null)!;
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

    private static void CheckSurfaceDescriptors(Assembly assembly)
    {
        Type surfaceType = assembly.GetType("Rangbot.Host.SurfaceUpdate", true)!;
        MethodInfo read = surfaceType.GetMethod("Parse")!, present = surfaceType.GetMethod("CanPresent")!;
        const string descriptor = "{\"surface\":\"alerts\",\"sourceId\":\"smoke\",\"sequence\":2,\"frameId\":3,\"width\":560,\"height\":240,\"expiresMs\":3000,\"preview\":false}";
        object surface = read.Invoke(null, [descriptor]) ?? throw new InvalidOperationException("Surface descriptor rejected.");
        const string diagnostic = """{"surface":"diagnostic","sourceId":"diagnostic","sequence":0,"frameId":1,"width":560,"height":520,"expiresMs":null,"preview":true}""";
        if (read.Invoke(null, [diagnostic]) is not object preview
            || surfaceType.GetProperty("Diagnostic")!.GetValue(preview) is not true
            || read.Invoke(null, [diagnostic.Replace("true", "false")]) is not null
            || read.Invoke(null, [diagnostic.Replace("520", "2")]) is not null)
        {
            throw new InvalidOperationException("Shared diagnostic descriptor validation failed.");
        }
        // Late work, including expiry and source loss, cannot permanently disable the producer.
        if (present.Invoke(surface, ["smoke", 1L, 2L, 2L, 0L]) is not true
            || present.Invoke(surface, ["replacement", 1L, 2L, 2L, 0L]) is not null
            || present.Invoke(surface, ["smoke", 1L, 2L, 3L, 0L]) is not null
            || present.Invoke(surface, ["smoke", 1L, 1L, 2L, 0L]) is not false
            || present.Invoke(surface, ["smoke", 1L, 2L, 2L, 3000L]) is not null
            || present.Invoke(surface, [null, 1L, 2L, 2L, 0L]) is not null
            || read.Invoke(null, [descriptor.Replace("560", "901")]) is not null
            || read.Invoke(null, ["{invalid"]) is not null)
        {
            throw new InvalidOperationException("Surface validation failed.");
        }
        byte[] pixels = [255, 100, 50, 128, 250, 240, 230, 0, 5, 10, 15, 255];
        surfaceType.GetMethod("Premultiply")!.Invoke(null, [pixels]);
        if (!pixels.SequenceEqual(new byte[] { 25, 50, 128, 128, 0, 0, 0, 0, 15, 10, 5, 255 }))
        {
            throw new InvalidOperationException("Canvas alpha conversion failed.");
        }
    }
}
