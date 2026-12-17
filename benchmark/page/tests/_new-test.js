// YENİ TEST ŞABLONU. Sayfada görünen metinler İngilizce yazılır. Adı "_" ile başlayan dosyalar sayfaya girmez.
//
// 1. Bu dosyayı kopyalayıp adlandırın: e-sort.js. Sekmeler dosya adına göre sıralanır,
//    harfler (Test A, B, C…) kendiliğinden verilir. z-demo.js hep sonda kalır.
// 2. Fonksiyonu dört dilde, aynı adla yazın:
//      engines\delphi\calculator.dpr      exports bölümüne: Sort name 'sort'
//      engines\cpp\calculator.cpp         WASM_EXPORT("sort")
//      engines\csharp\Program.cs      [JSExport] public static … Sort(…)
//      page\js\js-engine.js           sort(n) { … }
// 3. Motorları derleyip sayfayı oluşturun: .\build.ps1 -Delphi -Cpp -CSharp
Bench.testEkle({
    kimlik: 'sort',                     // adres çubuğunda görünür: index.html#sort
    ad: 'Sorting',                      // sekmede "Test E" altında görünür
    baslik: 'Sorting: reading and writing memory',
    aciklama: 'What the test does and what it measures.',
    ayarlar: [
        { id: 'adet', etiket: 'Elements', deger: 100000, en_az: 1000, en_cok: 5000000, adim: 1000 },
        { id: 'tur', etiket: 'Rounds', deger: 5, en_az: 1, en_cok: 30 }
    ],
    // Süresi ölçülen kısım. Döndürdüğü değer motorlar arasında karşılaştırılır; farklıysa sayfa uyarır.
    olc: (api, ayar) => api.sort(ayar.adet),
    sonucYazisi: (v) => `Checksum: ${v}`
    // Süre dışında bir şey ölçülecekse olc yerine: async calistir(ctx) { … }  (örnek: d-mandelbrot.js)
});
