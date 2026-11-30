// Removes the loading card (#aa-boot in index.html) once the app has drawn
// its first frame. A file, not inline, so the Content-Security-Policy can
// refuse every inline script.
(function () {
  function done() {
    var boot = document.getElementById('aa-boot');
    if (boot) boot.remove();
  }
  window.addEventListener('flutter-first-frame', done, { once: true });
})();
