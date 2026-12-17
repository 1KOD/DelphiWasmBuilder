// Sayfanın ortak bölümü: motor listesi, sekmeler, ayarlar, ölçüm ve sonuç çizimi.
// Testler page/tests klasöründedir; yeni test eklemek için oradaki _new-test.js'e bakın.
const Bench = (() => {
    const FARK_YOK = 1.03; // bundan yakın sonuçlar başa baş sayılır

    const motorlar = [
        { id: 'cpp', ad: 'C++' },
        { id: 'cs', ad: 'C#' },
        { id: 'delphi', ad: 'Delphi' },
        { id: 'js', ad: 'JavaScript' }
    ];
    const testler = [];
    let calisan = null, dur = false;

    // ---------- Yardımcılar ----------
    const $ = (id) => document.getElementById(id);
    function el(etiket, ozellik = {}, ...cocuklar) {
        const e = document.createElement(etiket);
        for (const [k, v] of Object.entries(ozellik)) {
            if (k in e && k !== 'role') e[k] = v; else e.setAttribute(k, v);
        }
        e.append(...cocuklar);
        return e;
    }
    const sayi = (v, hane = 1) => v.toLocaleString('en-US', { minimumFractionDigits: hane, maximumFractionDigits: hane });
    const bekle = (ms = 0) => new Promise((r) => setTimeout(r, ms));
    const boyut = (b) => b < 1048576 ? `${sayi(b / 1024)} KB` : `${sayi(b / 1048576)} MB`;

    // ---------- Motorlar ----------
    function motorCiz(m) {
        const [sure, dosya] = m.yer.querySelectorAll('span');
        sure.textContent = m.hata ? 'Could not be loaded' : !m.api ? 'Loading…' : m.ms == null ? 'Built into the browser' : `Loaded in ${sayi(m.ms, 0)} ms`;
        dosya.textContent = m.hata ?? (m.bayt ? boyut(m.bayt) : m.api ? 'No extra files' : '');
        dosya.className = m.hata ? 'hata' : '';
    }
    /** Motor yüklenince engines.js çağırır. bilgi: { api, ms, bayt } veya { hata } */
    function motorHazir(id, bilgi) {
        const m = motorlar.find((x) => x.id === id);
        Object.assign(m, bilgi);
        if (m.yer) motorCiz(m);
        testler.forEach(guncelle);
    }

    // ---------- Sekmeler ----------
    function testEkle(t) { testler.push(t); }

    function sec(i, odakla) {
        testler.forEach((t, k) => {
            t.sekme.setAttribute('aria-selected', k === i);
            t.sekme.tabIndex = k === i ? 0 : -1;
            t.panel.hidden = k !== i;
        });
        const t = testler[i], cubuk = $('sekmeler');
        if (odakla) t.sekme.focus();
        cubuk.scrollLeft = t.sekme.offsetLeft - cubuk.offsetLeft - 16; // yalnızca sekme çubuğu kayar
        t.gorunce?.();
    }
    function gec(i, odakla) {
        sec(i, odakla);
        history.replaceState(null, '', '#' + testler[i].kimlik);
    }
    const adrestekiTest = () => Math.max(0, testler.findIndex((t) => '#' + t.kimlik === location.hash));

    /** Ölçüm yerine başka bir sayfa gösteren sekme; sayfa, sekme ilk açılınca yüklenir */
    function cerceveKur(t) {
        const sayfa = el('iframe', { className: 'cerceve', title: t.baslik });
        t.panel = el('section', { className: 'panel', role: 'tabpanel', id: `panel-${t.kimlik}`, 'aria-labelledby': t.sekme.id },
            el('h2', {}, t.baslik), el('p', {}, t.aciklama),
            el('p', {}, el('a', { href: t.cerceve, target: '_blank', rel: 'noopener' }, 'Open in a new tab')), sayfa);
        t.gorunce = () => { if (!sayfa.getAttribute('src')) sayfa.src = t.cerceve; };
        $('sekmeler').append(t.sekme);
        $('paneller').append(t.panel);
    }

    function panelKur(t, i) {
        t.sekme = el('button', { type: 'button', role: 'tab', id: `sekme-${t.kimlik}`, 'aria-controls': `panel-${t.kimlik}`, onclick: () => gec(i) },
            el('b', {}, t.etiket ?? `Test ${String.fromCharCode(65 + i)}`), t.ad);
        if (t.cerceve) { cerceveKur(t); return; }

        const ayarlar = el('div', { className: 'ayarlar' });
        t.alanlar = {};
        for (const a of t.ayarlar ?? []) {
            const alan = a.secenekler
                ? el('select', {}, ...a.secenekler.map(([deger, yazi]) => el('option', { value: deger }, yazi)))
                : el('input', { type: 'number', min: a.en_az, max: a.en_cok, step: a.adim ?? 1 });
            alan.value = a.deger;
            alan.id = `${t.kimlik}-${a.id}`;
            t.alanlar[a.id] = { alan, a };
            ayarlar.append(el('label', { htmlFor: alan.id }, a.etiket, alan));
        }
        t.kutular = motorlar.map((m) => el('input', { type: 'checkbox', checked: true, id: `${t.kimlik}-motor-${m.id}`, onchange: () => guncelle(t) }));
        ayarlar.append(el('fieldset', {}, el('legend', {}, 'Engines'),
            ...motorlar.map((m, k) => el('label', {}, t.kutular[k], m.ad))));

        t.baslat = el('button', { type: 'button', className: 'dugme ana', disabled: true, onclick: () => calistir(t) }, 'Start test');
        t.durdur = el('button', { type: 'button', className: 'dugme', hidden: true, onclick: () => { dur = true; } }, 'Stop');
        t.durum = el('span', { className: 'durum', role: 'status' });
        t.sonuc = el('div', { className: 'sonuc' });
        t.panel = el('section', { className: 'panel', role: 'tabpanel', id: `panel-${t.kimlik}`, 'aria-labelledby': t.sekme.id },
            el('h2', {}, t.baslik), el('p', {}, t.aciklama), ayarlar,
            el('div', { className: 'eylem' }, t.baslat, t.durdur, t.durum));
        t.kur?.(t.panel);
        t.panel.append(t.sonuc);
        $('sekmeler').append(t.sekme);
        $('paneller').append(t.panel);
    }

    // ---------- Çalıştırma ----------
    const secili = (t) => motorlar.filter((m, k) => t.kutular[k].checked && m.api);

    function guncelle(t) {
        if (!t.baslat) return; // sayfa henüz kurulmadı
        const yukleniyor = motorlar.some((m) => !m.api && !m.hata);
        t.kutular.forEach((k, i) => { k.disabled = calisan === t || !!motorlar[i].hata; });
        t.baslat.disabled = !!calisan || yukleniyor || !secili(t).length;
        if (!calisan && yukleniyor !== !!t.bekliyor) {
            t.bekliyor = yukleniyor;
            t.durum.textContent = yukleniyor ? 'Loading the engines…' : '';
        }
    }

    function ayarOku(t) {
        const o = {};
        for (const [id, { alan, a }] of Object.entries(t.alanlar)) {
            if (a.secenekler) { o[id] = alan.value; continue; }
            const v = Math.round(Number(alan.value)) || a.deger;
            alan.value = o[id] = Math.min(a.en_cok, Math.max(a.en_az, v));
        }
        return o;
    }

    async function calistir(t) {
        calisan = t;
        dur = false;
        testler.forEach(guncelle);
        t.durdur.hidden = false;
        t.sonuc.replaceChildren();
        const ctx = {
            motorlar: secili(t), ayar: ayarOku(t), sonuc: t.sonuc,
            durum: (s) => { t.durum.textContent = s; }, durduMu: () => dur
        };
        try {
            await (t.calistir ?? sureOlc)(ctx, t);
            ctx.durum(dur ? 'Stopped' : 'Done');
        } catch (e) {
            console.error(e);
            ctx.durum(`The test failed: ${e.message}`);
        }
        calisan = null;
        t.durdur.hidden = true;
        testler.forEach(guncelle);
    }

    /** Hazır ölçüm: t.olc(api, ayar) süresini ölçer. Motorlar turlar halinde sırayla
        çalışır; böylece bilgisayarın o anki yavaşlaması tek bir motora denk gelmez. */
    async function sureOlc(ctx, t) {
        const turlar = ctx.ayar.tur ?? 5;
        const kayit = ctx.motorlar.map((motor) => ({ motor, ms: Infinity }));
        for (let tur = 0; tur <= turlar && !ctx.durduMu(); tur++) {
            for (let i = 0; i < kayit.length; i++) {
                const k = kayit[(i + tur) % kayit.length]; // her tura başka motor başlar
                ctx.durum(tur ? `Round ${tur}/${turlar}: ${k.motor.ad}` : `Warm-up: ${k.motor.ad}`);
                await bekle(15);
                if (ctx.durduMu()) break;
                const bas = performance.now();
                k.deger = t.olc(k.motor.api, ctx.ayar);
                const ms = performance.now() - bas;
                if (tur) k.ms = Math.min(k.ms, ms); // ısınma turu sayılmaz
            }
        }
        const dolu = kayit.filter((k) => k.ms < Infinity);
        if (!dolu.length) return;
        cubukCiz(ctx.sonuc, {
            baslik: 'Time', aciklama: 'best round, shorter is better',
            satirlar: dolu.map((k) => ({ motor: k.motor, deger: k.ms, yazi: `${sayi(k.ms)} ms` }))
        });
        const ayni = dolu.every((k) => k.deger === dolu[0].deger);
        ctx.sonuc.append(ayni
            ? el('p', { className: 'not' }, t.sonucYazisi(dolu[0].deger) + (dolu.length > 1 ? ' (the same in all engines)' : ''))
            : el('p', { className: 'uyari' }, 'The engines returned different results: ' + dolu.map((k) => `${k.motor.ad} ${k.deger}`).join(', ')));
    }

    /** satirlar: [{ motor, deger, yazi }]; buyukIyi: değer büyüdükçe iyi mi */
    function cubukCiz(yer, { baslik, aciklama, satirlar, buyukIyi = false }) {
        const d = satirlar.map((s) => Math.max(s.deger, 0.05)); // zamanlayıcı bundan kısasını ölçemez
        const enCok = Math.max(...d), enIyi = buyukIyi ? enCok : Math.min(...d);
        const oranlar = d.map((v) => buyukIyi ? enIyi / v : v / enIyi);
        const basaBas = oranlar.filter((o) => o < FARK_YOK).length > 1;
        yer.append(el('h3', {}, baslik + ' ', el('small', {}, aciklama)));
        satirlar.forEach((s, i) => {
            const o = oranlar[i];
            const fark = satirlar.length < 2 ? '' : o < FARK_YOK ? (basaBas ? 'tie' : 'fastest')
                : o < 2 ? `${sayi((o - 1) * 100, 0)}% slower` : `${sayi(o)}× slower`;
            const cubuk = el('i');
            cubuk.style.cssText = `width:${d[i] / enCok * 100}%;background:var(--${s.motor.id})`;
            yer.append(el('div', { className: 'cubuk' }, el('b', {}, s.motor.ad), el('div', {}, cubuk), el('strong', {}, s.yazi), el('span', {}, fark)));
        });
    }

    // ---------- Açılış ----------
    function baslat() {
        for (const m of motorlar) {
            m.yer = el('li', {}, el('b', {}, m.ad), el('span'), el('span'));
            $('motorlar').append(m.yer);
            motorCiz(m);
        }
        testler.forEach(panelKur);
        testler.forEach(guncelle);
        sec(adrestekiTest());
        addEventListener('hashchange', () => sec(adrestekiTest()));
        $('sekmeler').addEventListener('keydown', (e) => {
            const i = testler.findIndex((t) => t.sekme === document.activeElement), n = testler.length;
            const y = { ArrowRight: (i + 1) % n, ArrowLeft: (i + n - 1) % n, Home: 0, End: n - 1 }[e.key];
            if (i < 0 || y === undefined) return;
            e.preventDefault();
            gec(y, true);
        });
        const b = navigator.userAgent.match(/(Edg|OPR|Firefox)\/(\d+)/) ?? navigator.userAgent.match(/(Chrome|Version)\/(\d+)/);
        const ad = { Edg: 'Edge', OPR: 'Opera', Version: 'Safari' };
        $('ortam').textContent = `This device: ${b ? `${ad[b[1]] ?? b[1]} ${b[2]}` : 'unknown browser'}, ${navigator.hardwareConcurrency ?? '?'} processor threads.`;
    }

    return { motorlar, testEkle, motorHazir, baslat, cubukCiz, el, sayi, bekle };
})();
