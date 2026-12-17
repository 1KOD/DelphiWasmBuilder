// JavaScript'ten WASM'a geçişin maliyeti: içi neredeyse boş bir fonksiyon çok kez çağrılır.
Bench.testEkle({
    kimlik: 'call-cost',
    ad: 'Call cost',
    baslik: 'Call cost: from JavaScript to WASM',
    aciklama: "JavaScript calls add(), which adds two numbers, again and again. The work is so small that the test measures the cost of crossing the border, not the addition. JavaScript calls its own function, so it never crosses that border.",
    ayarlar: [
        { id: 'cagri', etiket: 'Calls', deger: 1000000, en_az: 10000, en_cok: 50000000, adim: 10000 },
        { id: 'tur', etiket: 'Rounds', deger: 5, en_az: 1, en_cok: 30 }
    ],
    olc(api, ayar) {
        const add = api.add, n = ayar.cagri;
        let s = 0;
        for (let i = 0; i < n; i++) s = add(s, 1);
        return s;
    },
    sonucYazisi: (s) => `Sum: ${Bench.sayi(s, 0)}`
});
