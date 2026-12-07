(function () {
  function hidePublicShell() {
    var shell = document.getElementById('varian-public-shell');
    if (shell) {
      shell.setAttribute('aria-hidden', 'true');
      shell.style.display = 'none';
    }
  }

  window.addEventListener('flutter-first-frame', hidePublicShell, { once: true });
})();
