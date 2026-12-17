using System.Globalization;
using System.Runtime.InteropServices.JavaScript;
using System.Runtime.Versioning;

[assembly: SupportedOSPlatform("browser")]

Console.WriteLine("Wasm.Calculator WebAssembly modülü yüklendi.");

public static partial class Calculator
{
    // ---- JavaScript'ten C#'a açılan (export) metotlar ----

    /// <summary>İki sayıyı toplar (saf hesaplama, WASM içinde çalışır).</summary>
    [JSExport]
    public static double Add(double a, double b) => a + b;

    /// <summary>Hız testi: 2..n arasındaki asal sayıları sayar (C++ ve JS ile aynı algoritma).</summary>
    [JSExport]
    public static int CountPrimes(int n)
    {
        var count = 0;
        for (var i = 2; i <= n; i++)
        {
            var prime = true;
            for (var d = 2; d * d <= i; d++)
            {
                if (i % d == 0)
                {
                    prime = false;
                    break;
                }
            }
            if (prime) count++;
        }
        return count;
    }

    // ---- İkili ağaçlar: bellek ayırma (Benchmarks Game'deki binary-trees) ----
    // C++ ve Delphi düğümleri elle bırakır; burada bırakma işini çöp toplayıcı yapar.

    private sealed class Node
    {
        public Node? Left, Right;
    }

    private static Node BuildTree(int depth)
    {
        var node = new Node();
        if (depth > 0)
        {
            node.Left = BuildTree(depth - 1);
            node.Right = BuildTree(depth - 1);
        }
        return node;
    }

    /// <summary>Ağaçtaki düğümleri sayar.</summary>
    private static int CheckTree(Node node) =>
        node.Left is null ? 1 : 1 + CheckTree(node.Left) + CheckTree(node.Right!);

    /// <summary>Oluşturulan bütün ağaçlardaki toplam düğüm sayısını döndürür.</summary>
    [JSExport]
    public static int BinaryTrees(int maxDepth)
    {
        var total = CheckTree(BuildTree(maxDepth + 1));

        var longLived = BuildTree(maxDepth);
        for (var depth = 4; depth <= maxDepth; depth += 2)
        {
            var count = 1 << (maxDepth - depth + 4);
            for (var i = 1; i <= count; i++)
                total += CheckTree(BuildTree(depth));
        }
        return total + CheckTree(longLived);
    }

    /// <summary>
    /// İki sayıyı WASM içinde toplar ve sonucu verilen div'e yazar.
    /// Sayılar JavaScript tarafında input'lardan okunup double olarak gelir.
    /// </summary>
    [JSExport]
    public static void Calculate(double a, double b, string resultDivId)
    {
        var sum = Add(a, b);
        SetText(resultDivId, $"Sonuç (C# WASM): {a.ToString(CultureInfo.InvariantCulture)} + {b.ToString(CultureInfo.InvariantCulture)} = {sum.ToString(CultureInfo.InvariantCulture)}");
    }

    // ---- C#'tan JavaScript'e çağrılan (import) fonksiyon (calc/main.js içinde tanımlı) ----

    [JSImport("dom.setText", "main.js")]
    internal static partial void SetText(string elementId, string text);
}
