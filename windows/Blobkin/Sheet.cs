using System.Globalization;
using Avalonia;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Blobkin.Core;

namespace Blobkin;

/// <summary>Draws the pictures of a list, for comparing them with the Mac's. The lists come from compare/make-pictures.py.</summary>
static class Sheet
{
    public static void Draw(string list, string picture)
    {
        var lines = File.ReadAllLines(list).Where(l => l.Length > 0).Select(l => l.Split(' ')).ToList();
        static double N(string s) => double.Parse(s, CultureInfo.InvariantCulture);
        static T Of<T>(string s) where T : struct, Enum => Enum.Parse<T>(s, true);
        using var sheet = new RenderTargetBitmap(new PixelSize((int)N(lines[0][0]), (int)N(lines[0][1])));
        using (var g = sheet.CreateDrawingContext())
        {
            g.FillRectangle(new SolidColorBrush(Color.FromUInt32(0xffe9e4f0)), new Rect(sheet.Size));
            foreach (var l in lines.Skip(1))
            {
                var place = new Rect(N(l[0]), N(l[1]), N(l[2]), N(l[3]));
                using var edge = g.PushClip(place);
                double? Maybe(int i) => l[i] == "-" ? null : N(l[i]);
                T? Any<T>(int i) where T : struct, Enum => l[i] == "-" ? null : Of<T>(l[i]);
                switch (l[4])
                {
                    case "scene":
                        // scene night time kind felt cover humidity wind aqi strength
                        var sky = Any<WeatherKind>(7) is { } kind ? new Weather(kind, N(l[8]), l[5] == "0", 0) { Feels = N(l[8]), Cover = Maybe(9), Humidity = N(l[10]), Wind = N(l[11]), Air = new((int)N(l[12]), 0), Strength = N(l[13]) } : null;
                        using (g.PushTransform(Matrix.CreateTranslation(place.X, place.Y))) Scene.Draw(g, place.Size, l[5] == "1", sky, Maybe(6));
                        break;
                    case "sticker": StickerArt.Draw(g, place, Of<Sticker>(l[5]), l[8] == "1", Of<Friend>(l[6]), Of<Coat>(l[7])); break;
                    default:
                        new Blob
                        {
                            Friend = Of<Friend>(l[4]), Mood = Of<Mood>(l[5]), Coat = Of<Coat>(l[6]), Hat = Of<Hat>(l[7]), Tiny = l[8] == "1", Time = Maybe(9),
                            Hop = N(l[10]), Blink = l[11] == "-" ? null : l[11] == "1", Aloft = l[12] == "1",
                            Build = Of<Build>(l[13]), Workout = Any<Workout>(14), Flex = l[15] == "1", Pastime = Any<Pastime>(16), Dizzy = l[17] == "1", Mouth = Any<Mouth>(18), Lean = N(l[19]),
                            Wears = l[20] == "-" ? null : new(l[20].Contains('s'), l[20].Contains('u'), l[20].Contains('g'), l[20].Contains('m')),
                        }.Draw(g, place);
                        break;
                }
            }
        }
        sheet.Save(picture, PngBitmapEncoderOptions.Default);
    }
}
