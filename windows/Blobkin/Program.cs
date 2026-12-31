using System.Reflection;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Threading;
using Blobkin.Core;

namespace Blobkin;

static class Program
{
    [STAThread]
    static void Main(string[] args)
    {
        if (args.FirstOrDefault() == "--dump")
        {
            // Prints what Blobkin sees, for checking it against the Mac app. With times after it, one line for each.
            var engine = new Engine();
            var times = args.Skip(1).Select(double.Parse).ToList();
            foreach (var now in times.Count > 0 ? times : [Time.Now]) Console.WriteLine(Dump.Json(engine.Collect(now), now));
            return;
        }
        if (args is ["--draw", var list, var picture])
        {
            // No windows, so this also works while the screen sleeps.
            AppBuilder.Configure<App>().UseStandardRuntimePlatformSubsystem().UseWindowingSubsystem(() => { }, "None").UseSkia().UseHarfBuzz().SetupWithoutStarting();
            Sheet.Draw(list, picture);
            return;
        }
        if (!Here.First(() => Dispatcher.UIThread.Post(() => (Application.Current as App)?.OpenAtTray()))) return;
        // In test versions, like 0.15.0-test, every build is open, and Pip's menu can start each workout and pastime.
        Gym.Preview = typeof(Program).Assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion.Contains('-') == true;
        App.NewStore = () =>
        {
            // Made-up data, to try a mood: Blobkin --demo wave
            if (args.SkipWhile(a => a != "--demo").Skip(1).FirstOrDefault() is { } mood && Enum.TryParse<Mood>(mood, true, out var m))
                return new Store(new Settings { Pet = true, AskedPet = true, Notify = true }, Demo.Of(m, Time.Now)) { CanShow = _ => true, Bring = _ => { } };
            // Tried out on a Mac, this folder could belong to the Mac's Blobkin. Nothing is saved there unless a folder is given.
            var own = OperatingSystem.IsWindows() || Environment.GetEnvironmentVariable("BLOBKIN_HOME") is { Length: > 0 };
            return new Store(new Settings(own ? Path.Combine(new Places().Own, "settings.json") : null));
        };
        AppBuilder.Configure<App>()
            .UsePlatformDetect()
            // Only for trying it on a Mac: live in the menu bar, not in the Dock.
            .With(new MacOSPlatformOptions { ShowInDock = false })
            .StartWithClassicDesktopLifetime(args, ShutdownMode.OnExplicitShutdown);
    }
}
