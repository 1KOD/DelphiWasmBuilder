// .NET WebAssembly çalışma zamanını başlatır ve C# metotlarını sayfaya bağlar.
import { dotnet } from '../_framework/dotnet.js';

const { setModuleImports, getAssemblyExports, getConfig, runMain, localHeapViewU8 } = await dotnet
    .withApplicationArguments()
    .create();

// C# tarafındaki [JSImport] fonksiyonlarının karşılıkları
setModuleImports('main.js', {
    dom: {
        setText: (id, text) => {
            const el = document.getElementById(id);
            if (el) el.textContent = text;
        }
    }
});

const config = getConfig();
const exports = await getAssemblyExports(config.mainAssemblyName);

// Program.cs'deki üst düzey kodu çalıştır (konsola log yazar)
await runMain();

// Input değerini double'a çevirir (virgül de kabul edilir); geçersizse NaN döner.
function readNumber(inputId) {
    const raw = (document.getElementById(inputId)?.value ?? '').trim().replace(',', '.');
    return raw === '' ? NaN : Number(raw);
}

// Sayfadaki elemanlara bağla: data-wasm-calc özniteliği olan butonlar
document.querySelectorAll('[data-wasm-calc]').forEach((button) => {
    button.disabled = false;
    button.addEventListener('click', () => {
        const a = readNumber(button.dataset.first);
        const b = readNumber(button.dataset.second);

        if (Number.isNaN(a) || Number.isNaN(b)) {
            document.getElementById(button.dataset.result).textContent = 'Lütfen iki geçerli sayı girin.';
            return;
        }

        // C#: Calculate(double a, double b, string resultDivId)
        exports.Calculator.Calculate(a, b, button.dataset.result);
    });
});

// Sayfa açılışından WASM'ın hazır olmasına kadar geçen süre (ms)
const readyMs = performance.now();

const status = document.getElementById('wasm-status');
if (status) status.textContent = `C# WASM hazır ✔ (${Math.round(readyMs)} ms)`;

// Doğrudan / hız testinden kullanılabilsin: window.wasmCalculator.add(2, 3)
window.wasmCalculator = {
    add: exports.Calculator.Add,
    countPrimes: exports.Calculator.CountPrimes,
    // Canvas çizimi: pikseller WASM belleğinde, heapU8() ile kopyalamadan okunur
    renderMandelbrot: exports.Renderer.RenderMandelbrot,
    getPixels: exports.Renderer.GetPixels,
    heapU8: localHeapViewU8,
    readyMs
};
window.dispatchEvent(new Event('csharp-wasm-ready'));
