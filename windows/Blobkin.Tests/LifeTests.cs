using System.Text;
using Blobkin.Core;
using static Blobkin.Core.Time;

namespace Blobkin.Tests;

/// <summary>What the Mac app keeps in its stores: here it lives without any window, so it can be tested.</summary>
sealed partial class CoreTests
{
    static Session Done(string id, double ended, double minutes) => new(id, Provider.Claude, "shop", State.Finished, "Finished", ended, ended) { Took = minutes * Minute };
    static Snapshot With(double at, params Session[] all) => Demo.Of(Mood.Happy, at) with { Sessions = all };

    void NewSettingsStay()
    {
        var file = At("own/settings.json");
        var a = new Settings(file, T0);
        Check.Same((a.DressUp, a.Welcome, a.Welcomed, a.Build), (true, 1, false, null));
        var changes = 0; a.Changed += () => changes++;
        a.Build = Build.Toned; a.DressUp = false; a.City = new("Hội An", "Quảng Nam", 15.88, 108.33); a.Timer = new(25, T0 + 5); a.Drags = 2; a.Welcome = 5;
        Check.Same(changes, 6);
        a.Muscle = "{\"workouts\":4}"; a.Album = "{}"; a.Greeted = "Halloween 2026"; a.Hinted = T0; a.Edge = Edge.Left; a.FriendsMet = [Friend.Cat];
        Check.Same(changes, 6); // these are only remembered
        var b = new Settings(file, T0);
        Check.Same((b.Build, b.DressUp, b.City, b.Timer, b.Drags, b.Welcomed, b.Edge), (Build.Toned, false, a.City, a.Timer, 2, true, Edge.Left));
        Check.Same((b.Muscle, b.Album, b.Greeted, b.Hinted), (a.Muscle, a.Album, a.Greeted, a.Hinted));
        Check.SameAll(b.FriendsMet, [Friend.Cat]);
        File.WriteAllText(file, """{"build":"huge","edge":7,"city":"{\"name\":\"X\"}","focusMinutes":-1,"focusEnd":5,"welcome":99,"drags":-4,"friendsMet":["cat",3,"dragon","cat"],"muscle":7}""");
        var c = new Settings(file, T0);
        Check.Same((c.Build, c.Edge, c.City, c.Timer, c.Drags, c.Welcomed, c.DressUp, c.Muscle), (null, null, null, null, 0, true, true, null));
        Check.SameAll(c.FriendsMet, [Friend.Cat]);
    }

    void TrainingInTheApp()
    {
        var s = new Settings(null, T0 - Day);
        var d = new Desk(s, T0);
        void Look(double at) => d.Look(at, at, 12);
        d.Snapshot = With(T0, new Session("a", Provider.Claude, "shop", State.Working, "Running commands", T0, T0)); Look(T0);
        Check.Same((d.Mood(T0), d.Workout(T0)), (Mood.Focus, Workout.Run));
        // Muted work trains nobody.
        s.Muted = ["shop"]; d.Snapshot = With(T0, Done("b", T0, 15)); Look(T0);
        Check.Same(d.Gym.Muscle.Workouts, 0);
        s.Muted = []; Look(T0);
        Check.Same(d.Gym.Muscle.Workouts, 1);
        Check.Yes(d.Victory(T0)); Check.No(d.Victory(T0 + 2 * Minute));
        Check.Yes(d.Gym.Words(T0).EndsWith("workout: 2 more until I’m toned. A day off costs one."));
        // Put away it still counts, and a new start remembers it.
        Check.Same(new Desk(s, T0).Gym.Muscle.Workouts, 1);
        d.Snapshot = With(T0, Done("b", T0, 15), Done("c", T0, 15), Done("d", T0, 15), Done("e", T0, 15)); Look(T0);
        Check.Same((d.Gym.Muscle.Workouts, d.Gym.Build, d.Gym.Muscle.News), (3, Build.Toned, Build.Toned));
        Check.Yes(d.Gym.Words(T0).EndsWith("Three today, that’s enough for me!"));
        d.Gym.Shown(); Check.Same(d.Gym.Muscle.News, null);
        d.Gym.Choose(Build.Soft); Check.Same((d.Gym.Build, s.Build), (Build.Soft, Build.Soft));
        d.Gym.Choose(Build.Mighty); Check.Same(d.Gym.Build, Build.Soft); // still locked
        d.Gym.Choose(Build.Toned); Check.Same((d.Gym.Build, s.Build), (Build.Toned, null)); // grows along again
        Check.Yes(d.Gym.Words(T0 + Day).EndsWith("One today, or I’m only soft tomorrow."));
        // Trying one out
        d.Snapshot = With(T0); d.Gym.Try(Workout.Bike, T0); Look(T0);
        Check.Same((d.Mood(T0), d.Workout(T0)), (Mood.Focus, Workout.Bike));
        Check.Same(d.Album.Stickers.Date(Sticker.Bike), null);
        Look(T0 + 61_000); Check.Same((d.Mood(T0), d.Workout(T0)), (Mood.Happy, null));
    }

    void FreeTimeInTheApp()
    {
        var d = new Desk(new Settings(null, T0), T0) { Snapshot = With(T0) };
        d.Look(T0, T0, 12); Check.Same(d.Pastime(T0), null);
        d.Look(T0, T0 + 61_000, 12); Check.Yes(d.Pastime(T0) is not null);
        d.Focus.Start(15, T0); Check.Same((d.Mood(T0), d.Pastime(T0), d.Workout(T0)), (Mood.Focus, null, null));
        d.Focus.Stop();
        d.Snapshot = With(T0, Done("a", T0 - 2 * Minute, 15)); d.Look(T0, T0, 12);
        Check.Same((d.Mood(T0), d.Pastime(T0)), (Mood.Cheer, Pastime.Rest));
    }

    void FocusInTheApp()
    {
        var s = new Settings(null, T0);
        var d = new Desk(s, T0) { Snapshot = Demo.Of(Mood.Cheer, T0) };
        d.Focus.Start(25, T0);
        Check.Same((d.Mood(T0), d.Focus.LeftWords(T0 + 1), d.Words(T0, _ => true)), (Mood.Focus, "25 min left", null));
        d.Snapshot = Demo.Of(Mood.Wave, T0); Check.Same((d.Mood(T0), d.Words(T0, _ => true)?.Title), (Mood.Wave, "storefront")); // questions always win
        Check.Same(d.Focus.Check(T0 + 24.5 * Minute), (false, 30_000.0));
        d.Snapshot = Demo.Of(Mood.Hungry, T0);
        // A new start goes on with it, and the cheer comes once.
        Check.Same(new Desk(s, T0).Focus.Timer, d.Focus.Timer);
        Check.Same(d.Focus.Check(T0 + 25 * Minute), (true, Minute));
        Check.Same(d.Focus.Check(T0 + 25 * Minute + 1).Done, false);
        Check.Same((d.Mood(T0), d.Words(T0, _ => true)), (Mood.Cheer, new Say("25 minutes of focus done. Stretch a little!", "Time’s up!", "Got it")));
        d.Look(T0, T0 + 25 * Minute, 12); Check.Yes(d.Album.Stickers.Date(Sticker.Focus) is not null);
        Check.Same((d.Focus.Check(T0 + 26 * Minute), d.Focus.Finished), ((false, null), null));
        // The computer slept through the end.
        d.Focus.Start(15, T0); Check.Same(d.Focus.Check(T0 + Hour).Done, false); Check.Same(d.Focus.Timer, null);
    }

    void NewsAtTheDesk()
    {
        var s = new Settings(null, T0);
        var d = new Desk(s, T0) { Snapshot = Demo.Of(Mood.Cheer, T0) };
        Check.Same(d.Words(T0, _ => true, hiding: true), null);
        d.Told(d.Visible(T0)); Check.Same(d.Words(T0, _ => true), null); // was part of "Welcome back"
        Check.Same(d.LowWords(T0), null);
        d.Snapshot = Demo.Of(Mood.Hungry, T0); Check.Same(d.LowWords(T0), "Only a few Claude cookies left.");
        var news = 0; d.Album.Changed += () => news++;
        d.Look(T0, T0, 12); d.Look(T0, T0, 12);
        Check.Same((news, d.Album.News?.Title), (1, "I made a sticker album!"));
        d.Album.Told(); Check.Same((d.Album.News, new Desk(s, T0).Album.News), (null, null));
        foreach (var f in Enum.GetValues<Friend>()) { s.Friend = f; d.Look(T0, T0, 12); }
        Check.Yes(d.Album.Stickers.Date(Sticker.Friends) is not null);
        var still = new Desk(new Settings(null, T0), T0) { Snapshot = d.Snapshot }; still.Album.Still = true;
        still.Look(T0, T0, 12); still.Album.Add(Sticker.Boop, T0); Check.Same(still.Album.Stickers.Count, 0);
    }

    void SkyKeepsToItself()
    {
        var asked = new List<string>();
        var now = T0;
        var works = true;
        Task<byte[]?> Load(string url)
        {
            asked.Add(url);
            return Task.FromResult(!works ? null : Encoding.UTF8.GetBytes(url.Contains("geocoding") ? """{"results":[{"name":"London","latitude":51.5,"longitude":-0.1,"country":"UK"}]}"""
                : url.Contains("air-quality") ? """{"current":{"us_aqi":40}}""" : """{"current":{"temperature_2m":11,"weather_code":61,"is_day":1}}"""));
        }
        var s = new Settings(null, T0);
        var sky = new Sky(s, Load, () => now);
        sky.Tick().Wait(); sky.Search(" x ").Wait();
        Check.Same((asked.Count, sky.Now), (0, null)); // never online without a city
        sky.Search("London").Wait(); Check.Same((asked.Count, sky.Results.Count, sky.Message), (1, 1, null));
        sky.Pick(sky.Results[0]).Wait();
        Check.Same((asked.Count, sky.Results.Count, sky.Now?.Kind, sky.Now?.Air?.Aqi, s.City?.Name), (3, 0, WeatherKind.Rain, 40, "London"));
        now += 10 * Minute; sky.Tick().Wait(); Check.Same(asked.Count, 3);
        works = false; now += 25 * Minute; sky.Tick().Wait(); Check.Same((asked.Count, sky.Now?.Kind), (5, WeatherKind.Rain));
        sky.Tick().Wait(); Check.Same(asked.Count, 5); // not at once again
        now += 3 * Hour; Check.Same(sky.Now, null); // too old
        sky.Search("London").Wait(); Check.Same(sky.Message, "The weather service did not answer. Please try again");
        asked.Clear(); sky.Forget(); now += Hour; sky.Tick().Wait(); Check.Same((asked.Count, s.City, sky.Message), (0, null, null));
    }
}
