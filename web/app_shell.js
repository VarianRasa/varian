(function () {
  function hasAuthCallbackParams() {
    var search = window.location.search || '';
    var hash = window.location.hash || '';
    return /(?:^|[?&])(code|token_hash|type|error|app)=/i.test(search) ||
      /(?:^|[#&])(access_token|refresh_token|error)=/i.test(hash);
  }

  function hasActiveSupabaseSession() {
    try {
      for (var i = 0; i < window.localStorage.length; i++) {
        var key = window.localStorage.key(i);
        if (key && /^sb-.*-auth-token$/i.test(key)) {
          var raw = window.localStorage.getItem(key);
          if (raw && raw.length > 20) return true;
        }
      }
    } catch (_) {
      // Ignore storage access errors in restricted privacy contexts.
    }
    return false;
  }

  function shouldBootFlutterImmediately() {
    var path = window.location.pathname || '/';
    if (path !== '/' && path !== '/index.html') return true;
    return hasAuthCallbackParams() || hasActiveSupabaseSession();
  }

  function appendScript(src, attrs, onLoad) {
    var script = document.createElement('script');
    script.src = src;
    if (attrs) {
      for (var key in attrs) {
        if (Object.prototype.hasOwnProperty.call(attrs, key)) {
          script.setAttribute(key, attrs[key]);
        }
      }
    }
    if (onLoad) script.onload = onLoad;
    document.body.appendChild(script);
  }

  function unregisterLegacyServiceWorkers() {
    if ('serviceWorker' in navigator) {
      navigator.serviceWorker.getRegistrations().then(function (registrations) {
        for (var i = 0; i < registrations.length; i++) {
          registrations[i].unregister();
        }
      }).catch(function () {});
    }
  }

  function hidePublicShell() {
    var shell = document.getElementById('varian-public-shell');
    if (shell) {
      shell.setAttribute('aria-hidden', 'true');
      shell.style.display = 'none';
    }
  }

  function bootFlutterApp() {
    if (window.__varianBootStarted) return;
    window.__varianBootStarted = true;
    var shell = document.getElementById('varian-public-shell');
    if (shell) {
      shell.classList.add('varian-booting');
    }
    window.addEventListener('flutter-first-frame', hidePublicShell, { once: true });
    appendScript('assets/assets/mermaid/mermaid.min.js');
    appendScript(
      'https://cdn.jsdelivr.net/gh/Knightro63/flutter_angle/assets/gles_bindings.js',
      { crossorigin: 'anonymous' }
    );
    appendScript('viewport_zoom.js');
    appendScript('flutter_bootstrap.js', { async: 'true' });
  }

  unregisterLegacyServiceWorkers();

  if (shouldBootFlutterImmediately()) {
    bootFlutterApp();
  }
})();
