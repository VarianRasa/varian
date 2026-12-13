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
    // The static-shell era is over: every host boots the Flutter app right
    // away — the apex opens the canvas, the plus host opens the landing.
    // (Auth-callback/session checks remain as documentation of intent.)
    void hasAuthCallbackParams;
    void hasActiveSupabaseSession;
    return true;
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
    // Kept for already-cached pages that still carry the static shell
    // markup; new builds have no shell element to hide.
    var shell = document.getElementById('varian-public-shell');
    if (shell) {
      shell.setAttribute('aria-hidden', 'true');
      shell.style.display = 'none';
    }
  }

  function hideBootSnapshot() {
    // Stacki Fase 5 Jalur C: the generic static boot snapshot (see
    // web/index.html) reveals the first Flutter frame via a smooth
    // curtain wipe (or drops immediately when reduced motion is active).
    var snapshot = document.getElementById('varian-boot-snapshot');
    if (!snapshot) return;
    if (snapshot.__varianLeaving) return;
    snapshot.__varianLeaving = true;
    snapshot.setAttribute('aria-hidden', 'true');
    snapshot.style.pointerEvents = 'none';

    function dropSnapshot() {
      snapshot.style.display = 'none';
      if (snapshot.parentNode) snapshot.parentNode.removeChild(snapshot);
    }

    var reducedMotion = false;
    try {
      reducedMotion = !!(
        window.matchMedia &&
        window.matchMedia('(prefers-reduced-motion: reduce)').matches
      );
    } catch (_) {
      reducedMotion = false;
    }

    if (reducedMotion) {
      dropSnapshot();
      return;
    }

    snapshot.classList.add('is-leaving');
    window.setTimeout(dropSnapshot, 460);
  }

  function setHostRelativeSeoUrls() {
    // The same build serves two surfaces (canvas on the apex, landing on
    // the plus host), so canonical/og:url must be host-relative. Set them
    // from the live origin; on the apex the landing URL is the plus site
    // (root of the landing), on the plus host it is this origin itself.
    try {
      var host = window.location.host || '';
      var origin = window.location.origin || '';
      if (!origin || origin === 'null') return;
      var isPlusHost = host.indexOf('plus.') === 0 || host === 'plus-varian.web.app';
      var landingOrigin = isPlusHost ? origin : 'https://plus-varian.web.app';
      var canonical = document.querySelector('link[rel="canonical"]');
      if (!canonical) {
        canonical = document.createElement('link');
        canonical.setAttribute('rel', 'canonical');
        document.head.appendChild(canonical);
      }
      canonical.setAttribute('href', landingOrigin + '/');
      var ogUrl = document.querySelector('meta[property="og:url"]');
      if (!ogUrl) {
        ogUrl = document.createElement('meta');
        ogUrl.setAttribute('property', 'og:url');
        document.head.appendChild(ogUrl);
      }
      ogUrl.setAttribute('content', landingOrigin);
    } catch (_) {
      // SEO hints must never block boot.
    }
  }

  function bootFlutterApp() {
    if (window.__varianBootStarted) return;
    window.__varianBootStarted = true;
    setHostRelativeSeoUrls();
    window.addEventListener('flutter-first-frame', hidePublicShell, { once: true });
    window.addEventListener('flutter-first-frame', hideBootSnapshot, { once: true });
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
