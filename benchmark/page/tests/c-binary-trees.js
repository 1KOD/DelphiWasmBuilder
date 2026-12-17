// Bellek: milyonlarca küçük nesne oluşturulur, gezilir ve bırakılır (Benchmarks Game'deki binary-trees).
Bench.testEkle({
    kimlik: 'binary-trees',
    ad: 'Binary trees',
    baslik: 'Binary trees: allocating and freeing memory',
    aciklama: "Many binary trees are built, counted and deleted. Each node is allocated separately, so the test measures the memory manager of the language more than its calculations. C++ and Delphi free the nodes one by one; in C# and JavaScript the garbage collector does it.",
    ayarlar: [
        { id: 'derinlik', etiket: 'Tree depth', deger: 16, en_az: 6, en_cok: 20 },
        { id: 'tur', etiket: 'Rounds', deger: 5, en_az: 1, en_cok: 30 }
    ],
    olc: (api, ayar) => api.binaryTrees(ayar.derinlik),
    sonucYazisi: (adet) => `Nodes created: ${Bench.sayi(adet, 0)}`
});
