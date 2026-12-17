// WASM motorlarını sayfaya gömülü verilerden yükler. Hiçbir dosya veya sunucu isteği yapılmaz,
// bu yüzden sayfa çift tıklanarak da (file://) açılabilir.
//
// Motorların dışa açtığı bütün fonksiyonlar testlere kendiliğinden geçer; yeni fonksiyon için
// burada değişiklik gerekmez. C# metotlarının ilk harfi küçültülür (CountPrimes -> countPrimes).

let bayt = 0; // yüklenmekte olan motorun toplam dosya boyutu
function gomulu(ad) {
    const el = document.querySelector(`script[data-dosya="${ad}"]`);
    if (!el) throw new Error(`Embedded file not found: ${ad}`);
    const metin = atob(el.textContent.trim());
    const veri = new Uint8Array(metin.length);
    for (let i = 0; i < metin.length; i++) veri[i] = metin.charCodeAt(i);
    el.textContent = ''; // metin kopyasını bellekte tutma
    bayt += veri.length;
    return veri;
}

async function yukle(id, fn) {
    const bas = performance.now();
    bayt = 0;
    try {
        const api = await fn();
        Bench.motorHazir(id, { api, ms: performance.now() - bas, bayt });
    } catch (e) {
        console.error(e);
        Bench.motorHazir(id, { hata: e.message });
    }
}

await yukle('cpp', async () => {
    const { instance: { exports } } = await WebAssembly.instantiate(gomulu('cpp/calculator.wasm'), {});
    return { ...exports, heapU8: () => new Uint8Array(exports.memory.buffer) };
});

// WasmBuilder'ın ürettiği calculator.wasm.js ile; .wasm onun içinde gömülüdür.
// Yükleme süresi de ölçülsün diye betik burada çalıştırılır.
await yukle('delphi', async () => {
    const betik = document.createElement('script');
    betik.textContent = document.getElementById('delphi-yukleyici').textContent;
    document.head.append(betik);
    await wasm.ready();
    const base64 = betik.textContent.match(/"([A-Za-z0-9+/]{100,}=*)"/)[1];
    bayt += new TextEncoder().encode(betik.textContent).length - base64.length + atob(base64).length;
    const { memory } = wasm.$libraries.calculator;
    return { ...wasm.methods, heapU8: () => new Uint8Array(memory.buffer) };
});

await yukle('cs', async () => {
    // .NET kendi dosyalarını ağdan ister; withResourceLoader ile gömülü olanlar verilir.
    // Kendi adresini de (import.meta.url) sorar, blob adresi işine yaramadığı için sabit bir adres konur.
    const modul = (ad) => {
        const kod = new TextDecoder().decode(gomulu('csharp/' + ad))
            .replaceAll('import.meta.url', '"https://gomulu.invalid/_framework/dotnet.js"');
        return URL.createObjectURL(new Blob([kod], { type: 'text/javascript' }));
    };
    const { dotnet } = await import(modul('dotnet.js'));
    const { setModuleImports, getAssemblyExports, getConfig, runMain, localHeapViewU8 } = await dotnet
        .withResourceLoader((tur, ad) => {
            if (tur === 'dotnetjs') return modul(ad);
            return Promise.resolve(new Response(gomulu('csharp/' + ad), { headers: { 'Content-Type': 'application/wasm' } }));
        })
        .create();
    setModuleImports('main.js', { dom: { setText: () => {} } });
    const siniflar = await getAssemblyExports(getConfig().mainAssemblyName);
    await runMain();
    const api = { heapU8: localHeapViewU8 };
    for (const sinif of Object.values(siniflar))
        for (const [ad, f] of Object.entries(sinif ?? {}))
            if (typeof f === 'function') api[ad[0].toLowerCase() + ad.slice(1)] = f;
    return api;
});
