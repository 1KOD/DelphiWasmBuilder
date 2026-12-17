// JavaScript motoru: C++, C# ve Delphi sürümleriyle birebir aynı algoritmalar.
{
    const pikseller = new Uint32Array(1920 * 1080);

    function palet(k) {
        const t = (k & 255) / 255, u = 1 - t;
        const r = (9 * u * t * t * t * 255) | 0;
        const g = (15 * u * u * t * t * 255) | 0;
        const b = (8.5 * u * u * u * t * 255) | 0;
        return (0xFF000000 | (b << 16) | (g << 8) | r) >>> 0;
    }

    // İkili ağaçlar: düğümleri çöp toplayıcı bırakır
    function agacKur(derinlik) {
        return derinlik > 0
            ? { left: agacKur(derinlik - 1), right: agacKur(derinlik - 1) }
            : { left: null, right: null };
    }
    const agacSay = (d) => d.left === null ? 1 : 1 + agacSay(d.left) + agacSay(d.right);

    Bench.motorHazir('js', { api: {
        add: (a, b) => a + b,

        countPrimes(n) {
            let adet = 0;
            for (let i = 2; i <= n; i++) {
                let asal = true;
                for (let d = 2; d * d <= i; d++) {
                    if (i % d === 0) { asal = false; break; }
                }
                if (asal) adet++;
            }
            return adet;
        },

        binaryTrees(maxDepth) {
            let toplam = agacSay(agacKur(maxDepth + 1));
            const uzunOmurlu = agacKur(maxDepth);
            for (let derinlik = 4; derinlik <= maxDepth; derinlik += 2) {
                const adet = 1 << (maxDepth - derinlik + 4);
                for (let i = 1; i <= adet; i++) toplam += agacSay(agacKur(derinlik));
            }
            return toplam + agacSay(uzunOmurlu);
        },

        renderMandelbrot(width, height, centerX, centerY, scale, maxIter, colorOffset) {
            const halfW = width * 0.5, halfH = height * 0.5;
            for (let y = 0; y < height; y++) {
                const ci = centerY + (y - halfH) * scale;
                const row = y * width;
                for (let x = 0; x < width; x++) {
                    const cr = centerX + (x - halfW) * scale;
                    let zr = 0, zi = 0, zr2 = 0, zi2 = 0, i = 0;
                    while (i < maxIter && zr2 + zi2 <= 4) {
                        zi = 2 * zr * zi + ci;
                        zr = zr2 - zi2 + cr;
                        zr2 = zr * zr;
                        zi2 = zi * zi;
                        i++;
                    }
                    pikseller[row + x] = i === maxIter ? 0xFF000000 : palet(i + colorOffset);
                }
            }
        },
        getPixels: () => 0,
        heapU8: () => new Uint8Array(pikseller.buffer)
    } });
}
