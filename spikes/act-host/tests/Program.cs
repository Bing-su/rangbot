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
        CheckOverlayMessage(assembly);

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
