using System.Runtime.CompilerServices;
using Blobkin.Tests;

// A small test runner of our own, so the tests need no extra packages: dotnet run --project Blobkin.Tests
var failed = 0;
foreach (var (name, test) in CoreTests.All)
{
    using var t = new CoreTests();
    try { test(t); Console.WriteLine($"ok      {name}"); }
    catch (Exception e) { failed++; Console.WriteLine($"FAILED  {name}\n        {e.Message}\n{(e is Failure ? "" : e.StackTrace)}"); }
}
Console.WriteLine($"{CoreTests.All.Length - failed} of {CoreTests.All.Length} tests passed");
return failed == 0 ? 0 : 1;

sealed class Failure(string message) : Exception(message);

static class Check
{
    static string Show(object? x) => x is System.Collections.IEnumerable all and not string ? $"[{string.Join(", ", all.Cast<object?>().Select(Show))}]" : x?.ToString() ?? "null";
    public static void Same<T>(T got, T want, [CallerLineNumber] int line = 0) { if (!EqualityComparer<T>.Default.Equals(got, want)) throw new Failure($"line {line}: got {Show(got)}, want {Show(want)}"); }
    public static void SameAll<T>(IEnumerable<T> got, T[] want, [CallerLineNumber] int line = 0) { var g = got.ToArray(); if (!g.SequenceEqual(want)) throw new Failure($"line {line}: got {Show(g)}, want {Show(want)}"); }
    public static void Near(double got, double want, [CallerLineNumber] int line = 0) { if (!(Math.Abs(got - want) < 0.001)) throw new Failure($"line {line}: got {got}, want {want}"); }
    public static void Yes(bool ok, [CallerLineNumber] int line = 0) { if (!ok) throw new Failure($"line {line}: expected true"); }
    public static void No(bool ok, [CallerLineNumber] int line = 0) { if (ok) throw new Failure($"line {line}: expected false"); }
}
