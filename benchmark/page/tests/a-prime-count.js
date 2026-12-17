// Saf hesaplama: döngü, tamsayı bölme ve karşılaştırma.
Bench.testEkle({
    kimlik: 'prime-count',
    ad: 'Prime count',
    baslik: 'Prime count: pure calculation speed',
    aciklama: 'Every number up to the limit is tested by division. No memory or screen is used, so only the speed of the compiled code is measured.',
    ayarlar: [
        { id: 'sinir', etiket: 'Upper limit', deger: 1000000, en_az: 1000, en_cok: 10000000, adim: 1000 },
        { id: 'tur', etiket: 'Rounds', deger: 5, en_az: 1, en_cok: 30 }
    ],
    olc: (api, ayar) => api.countPrimes(ayar.sinir),
    sonucYazisi: (adet) => `Primes found: ${Bench.sayi(adet, 0)}`
});
