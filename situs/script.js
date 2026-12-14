// CryoPeta situs: bahasa (ID/EN), gambar per bahasa, versi rilis terbaru, animasi ringan.
// Dimuat di <head> tanpa defer supaya bahasa terpasang sebelum halaman tampil.
(function () {
  'use strict';
  var KEY = 'cryopeta.site.lang';
  var REPO = 'tragulus/cryopeta-app';
  var doc = document.documentElement;
  doc.classList.add('js');

  function pilihBahasa() {
    var q = null;
    try { q = new URLSearchParams(location.search).get('lang'); } catch (e) {}
    if (q === 'en' || q === 'id') { simpan(q); return q; }
    var s = null;
    try { s = localStorage.getItem(KEY); } catch (e) {}
    return s === 'en' ? 'en' : 'id';
  }
  function simpan(l) { try { localStorage.setItem(KEY, l); } catch (e) {} }

  var LANG = pilihBahasa();
  doc.lang = LANG;

  var TEKS = {
    id: {
      title: 'CryoPeta · Peta penyimpanan dingin lab',
      desc: 'CryoPeta: peta freezer, rak, kotak, dan sampel lab dalam 3D. QR per kotak, label Niimbot, Excel, cadangan, dan sinkron Google Sheet. Android, iPhone, dan laptop.',
      tombol: 'English', tombolAria: 'Switch to English',
      meta: 'Android 7.0 ke atas · tanpa akun · data tersimpan di perangkat Anda',
      ver: 'Versi ', mb: ' MB'
    },
    en: {
      title: 'CryoPeta · Your lab\'s cold-storage map',
      desc: 'CryoPeta: a 3D map of your lab\'s freezers, racks, boxes and samples. QR per box, Niimbot labels, Excel, backups and Google Sheet sync. Android, iPhone and laptop.',
      tombol: 'Indonesia', tombolAria: 'Ganti ke Bahasa Indonesia',
      meta: 'Android 7.0 or later · no account · data stays on your device',
      ver: 'Version ', mb: ' MB'
    }
  };
  var rilis = { ver: '', mb: '' };

  // Gambar: img/<nama>.jpg (ID) atau img/<nama>-en.jpg (EN). Bila tidak ada, pakai versi ID,
  // lalu bila itu pun belum ada, sembunyikan gambar sehingga kotak pengganti yang tampil.
  window.shotErr = function (img) {
    var n = img.getAttribute('data-shot');
    if (n && /-en\.jpg$/.test(img.getAttribute('src') || '')) { img.src = 'img/' + n + '.jpg'; return; }
    img.hidden = true;
  };

  function terapkan() {
    var t = TEKS[LANG];
    doc.lang = LANG;
    document.title = t.title;
    var d = document.querySelector('meta[name=description]');
    if (d) d.setAttribute('content', t.desc);
    var b = document.getElementById('bahasa');
    if (b) { b.textContent = t.tombol; b.setAttribute('aria-label', t.tombolAria); }
    var imgs = document.querySelectorAll('img[data-shot]');
    for (var i = 0; i < imgs.length; i++) {
      var im = imgs[i], n = im.getAttribute('data-shot');
      if (!im.hasAttribute('data-alt-id')) im.setAttribute('data-alt-id', im.alt);
      im.alt = LANG === 'en' ? (im.getAttribute('data-alt-en') || im.alt) : im.getAttribute('data-alt-id');
      var src = 'img/' + n + (LANG === 'en' ? '-en' : '') + '.jpg';
      if (im.getAttribute('src') !== src) { im.hidden = false; im.src = src; }
    }
    tulisRilis();
  }

  function tulisRilis() {
    var t = TEKS[LANG];
    var m = document.getElementById('meta');
    if (m) m.textContent = (rilis.ver ? 'CryoPeta ' + rilis.ver + ' · ' : '') + (rilis.mb ? (LANG === 'en' ? rilis.mb : rilis.mb.replace('.', ',')) + t.mb + ' · ' : '') + t.meta;
    var v = document.getElementById('versi');
    if (v) { v.textContent = rilis.ver ? t.ver + rilis.ver : ''; v.hidden = !rilis.ver; }
  }

  function bersih(tag) { return String(tag || '').replace(/^android-v/i, '').replace(/^v/i, '').replace(/[^0-9A-Za-z.+-]/g, '').slice(0, 24); }

  // Versi: rilis terbaru dari GitHub; bila gagal, versi.json di folder ini; bila gagal juga, tidak ditampilkan.
  function ambilVersi() {
    if (!window.fetch) return;
    fetch('https://api.github.com/repos/' + REPO + '/releases/latest', { headers: { Accept: 'application/vnd.github+json' } })
      .then(function (r) { return r.ok ? r.json() : Promise.reject(); })
      .then(function (rel) {
        var v = bersih(rel.tag_name);
        if (!v) return Promise.reject();
        rilis.ver = v;
        var a = (rel.assets || []).filter(function (x) { return x && x.name === 'cryopeta.apk'; })[0];
        if (a && a.size) rilis.mb = (a.size / 1048576).toFixed(1);
        tulisRilis();
      })
      .catch(function () {
        return fetch('versi.json', { cache: 'no-cache' })
          .then(function (r) { return r.ok ? r.json() : Promise.reject(); })
          .then(function (j) { rilis.ver = bersih(j && j.versi); tulisRilis(); })
          .catch(function () {});
      });
  }

  function muncul() {
    var el = document.querySelectorAll('.muncul');
    if (!('IntersectionObserver' in window)) { for (var i = 0; i < el.length; i++) el[i].classList.add('tampak'); return; }
    var io = new IntersectionObserver(function (es) {
      es.forEach(function (e) { if (e.isIntersecting) { e.target.classList.add('tampak'); io.unobserve(e.target); } });
    }, { rootMargin: '0px 0px -8% 0px' });
    for (var j = 0; j < el.length; j++) io.observe(el[j]);
  }

  document.addEventListener('DOMContentLoaded', function () {
    terapkan();
    var b = document.getElementById('bahasa');
    if (b) b.addEventListener('click', function () {
      LANG = LANG === 'en' ? 'id' : 'en';
      simpan(LANG);
      try { var u = new URL(location.href); if (u.searchParams.has('lang')) { u.searchParams.set('lang', LANG); history.replaceState(null, '', u); } } catch (e) {}
      terapkan();
    });
    muncul();
    ambilVersi();
  });
})();
