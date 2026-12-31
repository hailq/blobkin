using Avalonia;
using Avalonia.Controls;
using Avalonia.Threading;
using Blobkin.Core;

namespace Blobkin;

/// <summary>The tap on the shoulder: a sound, and a card in the corner unless Pip is out on the desktop and says it anyway.</summary>
sealed class Shoulder
{
    readonly Store store;
    readonly DispatcherTimer end = new() { Interval = TimeSpan.FromSeconds(10) };
    readonly List<Session> waiting = [];
    FocusTimer? done;

    public Floating? Card { get; private set; }
    /// <summary>The question on the card.</summary>
    public Session? Asks { get; private set; }

    public Shoulder(Store store)
    {
        this.store = store;
        store.Asked += Ask;
        store.Answered += k => { waiting.RemoveAll(s => Desk.Key(s) == k); if (Asks is { } s && Desk.Key(s) == k) Next(); };
        store.FocusDone += t =>
        {
            if (!store.Settings.Quiet) Here.Ding();
            // Without the pet there is no bubble, so say it on a card.
            if (store.Settings.Pet || !store.Settings.Notify) return;
            done = t;
            if (Card is null) Next();
        };
        end.Tick += (_, _) => Next();
    }

    void Ask(Session s)
    {
        // Not over a presentation or a game. The question stays in the window and on the tray icon.
        if (Here.Busy) return;
        if (!store.Settings.Quiet) Here.Ding();
        if (store.Settings.Pet) return;
        waiting.Add(s);
        if (Card is null) Next();
    }

    void Next()
    {
        end.Stop();
        Card?.Close();
        Card = null; Asks = null;
        if (waiting.Count == 0)
        {
            if (done is { } t) { done = null; Show(Focus.DoneTitle, Focus.Done(t), null, "Got it", () => { store.PutFocusAway(); Next(); }); }
            return;
        }
        var s = Asks = waiting[0];
        waiting.RemoveAt(0);
        var can = store.CanShow(s);
        Show($"{s.Name} needs you", s.Detail, s.Provider, can ? "Show me" : "Got it", () => { if (can) store.Show(s); else store.Dismiss(s); Next(); });
    }

    void Show(string title, string text, Provider? from, string button, Action act)
    {
        var words = Look.Down(1, Look.Text(title, 14, Avalonia.Media.FontWeight.SemiBold), Look.Text(text, 12, wrap: true, lines: 2));
        var c = new Floating(true) { Content = Pet.Paper(Look.Row(10, from is { } p ? Look.Badge(p, 26) : null, words, Look.Pill(button, act, button == "Show me")), new(14, 12), 312) };
        void Fit() { var m = c.MainScreen; c.MoveTo(Spots.Tray(c.ClientSize.Width * c.Dots, c.ClientSize.Height * c.Dots, m.All, m.Free, 8 * c.Dots)); }
        c.SizeChanged += (_, _) => Fit();
        Card = c;
        c.Show();
        Fit();
        end.Start();
    }
}
