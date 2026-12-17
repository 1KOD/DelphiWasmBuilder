// Chrome'un geliştirici araçlarına bağlanır; asıl iş pascal.js'tedir
(() => {
  const services = chrome.devtools.languageServices;
  if (!services) return;

  // Kod çalışırken sorulur: duraklamışken sayfadan cevap beklenmesin
  let origin;
  const askOrigin = () => chrome.devtools.inspectedWindow.eval("performance.timeOrigin", value => { origin = value; });
  askOrigin();
  chrome.devtools.network.onNavigated.addListener(askOrigin);

  // Yapılamazsa her şey çalışır, yalnızca durma noktasının işareti görünmeyebilir
  const replaceSourceMap = (url, map) => new Promise(done => {
    setTimeout(done, 2000);
    chrome.devtools.inspectedWindow.getResources(list => {
      const script = list.find(x => x.url === url);
      if (!script?.attachSourceMapURL) return done();
      script.attachSourceMapURL("data:application/json," + encodeURIComponent(JSON.stringify(map))).then(done, done);
    });
  });

  services.registerLanguageExtensionPlugin(new PascalPlugin({
    local: (index, stop) => services.getWasmLocal(index, stop),
    global: (index, stop) => services.getWasmGlobal(index, stop),
    memory: (address, length, stop) => services.getWasmLinearMemory(address, length, stop),
    timeOrigin: () => origin,
    replaceSourceMap,
    isLocal: () => new Promise(done => chrome.devtools.inspectedWindow.eval("location.protocol === 'file:' || " +
      "/^(localhost|.*\\.localhost|127\\.0\\.0\\.1|\\[::1\\])$/.test(location.hostname)", done))
  }), "WasmBuilder", { language: "WebAssembly", symbol_types: ["SourceMap"] });
})();
