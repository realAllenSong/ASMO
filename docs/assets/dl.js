/* Download links (a[data-dl]): mainland China (by time zone) gets ModelScope's in-China CDN first, everyone
   else R2 (dl.entropinia.com). A source counts only if its latest.json answers within 5 s and lists the
   macOS disk image (or, before 2.17, the zip) with a sha256 on that same host; otherwise the next one, and the GitHub href stays as the last
   resort. The ModelScope copy is kept in step by .github/workflows/modelscope.yml. */
(function () {
  "use strict";
  var tz = "";
  try { tz = Intl.DateTimeFormat().resolvedOptions().timeZone || ""; } catch (e) {}
  var inChina = /^(Asia\/(Shanghai|Chongqing|Chungking|Harbin|Urumqi|Kashgar)|PRC)$/.test(tz);
  var r2 = { json: "https://dl.entropinia.com/asmo/latest.json", host: "https://dl.entropinia.com/asmo/" };
  var ms = { json: "https://modelscope.cn/models/oulasong/ASMO-Releases/resolve/master/latest.json",
             host: "https://modelscope.cn/models/oulasong/ASMO-Releases/" };
  var order = inChina ? [ms, r2] : [r2];
  function get(src) {
    var ctl = window.AbortController ? new AbortController() : null;
    var timer = setTimeout(function () { if (ctl) ctl.abort(); }, 5000);
    return fetch(src.json, { cache: "no-store", signal: ctl ? ctl.signal : undefined })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (j) {
        clearTimeout(timer);
        var url = null;
        [/\.dmg$/, /\.zip$/].forEach(function (kind) {
          if (j && j.assets) Object.keys(j.assets).sort().forEach(function (k) {
            var a = j.assets[k];
            if (!url && kind.test(k) && a && a.sha256 && typeof a.url === "string") url = a.url;
          });
        });
        return url && url.indexOf(src.host) === 0 ? url : null;
      })
      .catch(function () { clearTimeout(timer); return null; });
  }
  (function next(i) {
    if (i >= order.length) return;
    get(order[i]).then(function (url) {
      if (!url) return next(i + 1);
      document.querySelectorAll("a[data-dl]").forEach(function (a) { a.href = url; });
    });
  })(0);
})();
