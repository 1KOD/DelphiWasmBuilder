using System.Runtime.InteropServices;
using System.Runtime.InteropServices.JavaScript;

/// <summary>
/// Canvas için Mandelbrot çizici. C++ sürümü (engines/cpp/calculator.cpp) ile birebir aynı algoritma.
/// Pikseller WASM belleğinde sabit bir tampona yazılır; JS bu adresi okuyup kopyalamadan canvas'a basar.
/// </summary>
public static unsafe partial class Renderer
{
    private const int MaxPixels = 1920 * 1080;

    // GC'nin taşımadığı yerel bellek (C++'taki static dizi gibi)
    private static readonly uint* Pixels = (uint*)NativeMemory.AllocZeroed(MaxPixels, sizeof(uint));

    /// <summary>Piksel tamponunun WASM belleğindeki adresi.</summary>
    [JSExport]
    public static int GetPixels() => (int)(nint)Pixels;

    // Yinelenme sayısını renge çevirir. Bellekte R,G,B,A sırası.
    private static uint Palette(int k)
    {
        double t = (k & 255) / 255.0;
        double u = 1.0 - t;
        int r = (int)(9.0 * u * t * t * t * 255.0);
        int g = (int)(15.0 * u * u * t * t * 255.0);
        int b = (int)(8.5 * u * u * u * t * 255.0);
        return 0xFF000000u | ((uint)b << 16) | ((uint)g << 8) | (uint)r;
    }

    [JSExport]
    public static void RenderMandelbrot(int width, int height, double centerX, double centerY,
                                        double scale, int maxIter, int colorOffset)
    {
        if (width * height > MaxPixels) return;

        double halfW = width * 0.5, halfH = height * 0.5;
        for (int y = 0; y < height; y++)
        {
            double ci = centerY + (y - halfH) * scale;
            uint* row = Pixels + y * width;
            for (int x = 0; x < width; x++)
            {
                double cr = centerX + (x - halfW) * scale;
                double zr = 0, zi = 0, zr2 = 0, zi2 = 0;
                int i = 0;
                while (i < maxIter && zr2 + zi2 <= 4.0)
                {
                    zi = 2.0 * zr * zi + ci;
                    zr = zr2 - zi2 + cr;
                    zr2 = zr * zr;
                    zi2 = zi * zi;
                    i++;
                }
                row[x] = i == maxIter ? 0xFF000000u : Palette(i + colorOffset);
            }
        }
    }
}
