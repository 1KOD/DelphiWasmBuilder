// Canvas: her karede Mandelbrot fraktalı baştan hesaplanıp çizilir.
{
    const { el, sayi } = Bench;
    // Sınır bölgesi: çok yineleme gerektiren, yoğun bir yer
    const X = -0.7453, Y = 0.1127, GENISLIK = 0.012;
    const ISINMA = 1000; // ms, motor başına
    let tuval, ctx2d, grafik, kosular = [];

    /** Motorun bir karesini hesaplayıp çizer, süresini (ms) döndürür */
    function kareCiz({ api }, ayar, kare) {
        const w = tuval.width, h = tuval.height;
        const t = performance.now();
        api.renderMandelbrot(w, h, X, Y, GENISLIK / w, ayar.yineleme, kare * 2);
        // Bellek büyüyebileceği için her karede güncel görünüm alınır (kopyalama yok)
        const bellek = api.heapU8();
        ctx2d.putImageData(new ImageData(new Uint8ClampedArray(bellek.buffer, bellek.byteOffset + api.getPixels(), w * h * 4), w, h), 0, 0);
        return performance.now() - t;
    }

    function ozet(kareler) {
        const topla = (d) => d.reduce((s, v) => s + v, 0);
        const n = kareler.length, sirali = [...kareler].sort((a, b) => a - b), ort = topla(kareler) / n;
        return {
            n, ort, enAz: sirali[0], p95: sirali[Math.floor(0.95 * (n - 1))], enCok: sirali[n - 1],
            sapma: Math.sqrt(topla(kareler.map((v) => (v - ort) ** 2)) / n)
        };
    }

    function sonuclariCiz(yer) {
        const dolu = kosular.filter((k) => k.kareler.length > 1).map((k) => ({ motor: k.motor, o: ozet(k.kareler) }));
        yer.replaceChildren();
        if (!dolu.length) return;
        Bench.cubukCiz(yer, {
            baslik: 'Frames per second (FPS)', aciklama: 'from the average frame time, longer is better', buyukIyi: true,
            satirlar: dolu.map(({ motor, o }) => ({ motor, deger: 1000 / o.ort, yazi: sayi(1000 / o.ort, 2) }))
        });
        const basliklar = ['Engine', 'Average', 'Shortest', '95th percentile', 'Longest', 'Variation', 'Frames'];
        const degerler = (o) => [...[o.ort, o.enAz, o.p95, o.enCok].map((v) => `${sayi(v)} ms`), `${sayi(o.sapma / o.ort * 100)}%`, sayi(o.n, 0)];
        grafik = el('canvas', { className: 'grafik', role: 'img', 'aria-label': 'Frame times of the engines' });
        yer.append(
            el('div', { className: 'kaydir' }, el('table', {},
                el('thead', {}, el('tr', {}, ...basliklar.map((b) => el('th', {}, b)))),
                el('tbody', {}, ...dolu.map(({ motor, o }) =>
                    el('tr', {}, el('td', {}, el('b', {}, motor.ad)), ...degerler(o).map((v) => el('td', {}, v))))))),
            el('p', { className: 'not' }, 'Times are per frame; 95% of the frames are faster than the 95th percentile. Variation shows how far the frame times are from the average. FPS is the speed an engine would reach if it drew alone, ignoring the refresh rate of the screen.'),
            el('h3', { className: 'grafik-baslik' }, 'Frame times ', el('small', {}, 'ms, low and flat is better')),
            grafik);
        grafikCiz();
    }

    function grafikCiz() {
        const en = grafik?.clientWidth;
        const egri = kosular.filter((k) => k.kareler.length > 1);
        if (!en || !egri.length) return; // sonuç yok veya sekme gizli
        const boy = 200, oran = devicePixelRatio || 1, sol = 40, sag = 84, alt = 8, ust = 12;
        grafik.width = en * oran;
        grafik.height = boy * oran;
        const c = grafik.getContext('2d');
        c.scale(oran, oran);
        c.font = '13px "Segoe UI",system-ui,sans-serif';
        const renk = (ad) => { grafik.style.color = `var(--${ad})`; return getComputedStyle(grafik).color; };
        const enCok = Math.max(...egri.flatMap((k) => k.kareler)) * 1.1;
        const py = (v) => boy - alt - (boy - alt - ust) * v / enCok;
        c.fillStyle = renk('soluk');
        c.strokeStyle = renk('cizgi');
        for (let i = 0; i <= 4; i++) {
            const v = enCok * i / 4, y = Math.round(py(v)) + 0.5;
            c.beginPath(); c.moveTo(sol, y); c.lineTo(en - sag, y); c.stroke();
            c.fillText(sayi(v, 0), 4, y + 4);
        }
        // Adlar çizgilerin sonuna yazılır; üst üste gelenler aralanır
        const adlar = egri.map((k) => ({ k, y: py(k.kareler.at(-1)) })).sort((a, b) => a.y - b.y);
        adlar.forEach((a, i) => { if (i) a.y = Math.max(a.y, adlar[i - 1].y + 16); });
        const tasma = Math.max(0, adlar.at(-1).y - (boy - 8));
        for (const { k, y } of adlar) {
            c.strokeStyle = c.fillStyle = renk(k.motor.id);
            c.lineWidth = 2;
            c.beginPath();
            k.kareler.forEach((v, i) => c.lineTo(sol + (en - sol - sag) * i / (k.kareler.length - 1), py(v)));
            c.stroke();
            c.fillText(k.motor.ad, en - sag + 8, y - tasma + 4);
        }
    }
    addEventListener('resize', grafikCiz);
    matchMedia('(prefers-color-scheme: dark)').addEventListener('change', grafikCiz);

    Bench.testEkle({
        kimlik: 'mandelbrot',
        ad: 'Mandelbrot',
        baslik: 'Mandelbrot: floating point and canvas',
        aciklama: 'The fractal is calculated again for every frame. The pixels are written to the memory of the engine and shown without copying. The engines draw one frame each in turn, so a slowdown of the computer affects all of them equally.',
        ayarlar: [
            { id: 'boyut', etiket: 'Resolution', deger: '800x450', secenekler: [['640x360', '640 × 360'], ['800x450', '800 × 450'], ['1280x720', '1280 × 720'], ['1920x1080', '1920 × 1080']] },
            { id: 'yineleme', etiket: 'Maximum iterations', deger: 300, en_az: 10, en_cok: 5000, adim: 10 },
            { id: 'sure', etiket: 'Seconds per engine', deger: 8, en_az: 2, en_cok: 60 }
        ],
        kur(panel) {
            tuval = el('canvas', { width: 800, height: 450, role: 'img', 'aria-label': 'Mandelbrot fractal' });
            ctx2d = tuval.getContext('2d');
            panel.append(el('div', { className: 'sahne' }, tuval));
        },
        gorunce: grafikCiz,
        async calistir(ctx) {
            [tuval.width, tuval.height] = ctx.ayar.boyut.split('x').map(Number);
            kosular = ctx.motorlar.map((motor) => ({ motor, kareler: [] }));
            const n = kosular.length, toplam = ctx.ayar.sure * 1000 * n;
            let gecen = -ISINMA * n; // eksiyken ısınma
            for (let kare = 0; gecen < toplam && !ctx.durduMu(); kare++) {
                const olc = gecen >= 0;
                ctx.durum(olc ? `Measuring: ${sayi(gecen / toplam * 100, 0)}%` : 'Warming up');
                for (let i = 0; i < n && !ctx.durduMu(); i++) {
                    await new Promise(requestAnimationFrame);
                    const k = kosular[(i + kare) % n]; // her tura başka motor başlar
                    const ms = kareCiz(k.motor, ctx.ayar, kare);
                    if (olc) k.kareler.push(ms);
                    gecen += ms;
                }
            }
            sonuclariCiz(ctx.sonuc);
        }
    });
}
