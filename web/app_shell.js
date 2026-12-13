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

  var stopBoot3dMark = null;

  function mountBoot3dMark() {
    var slot = document.querySelector('#varian-boot-snapshot .boot-3d-slot');
    if (!slot || slot.querySelector('canvas')) return;

    var canvas = document.createElement('canvas');
    canvas.className = 'boot-3d-canvas';
    canvas.setAttribute('aria-hidden', 'true');

    var gl = canvas.getContext('webgl2', {
      alpha: true,
      antialias: true,
      premultipliedAlpha: true,
      powerPreference: 'high-performance'
    }) || canvas.getContext('webgl', {
      alpha: true,
      antialias: true,
      premultipliedAlpha: true
    });
    if (!gl) return;

    var vertSrc =
      'attribute vec2 aPos;' +
      'void main(){gl_Position=vec4(aPos,0.0,1.0);}';

    // Port of assets/shaders/varian.frag (slide 0: sculpted cobalt V mark).
    var fragSrc =
      'precision highp float;' +
      'uniform vec2 uSize;' +
      'uniform vec2 uRotation;' +
      'mat2 turn(float a){return mat2(cos(a),sin(a),-sin(a),cos(a));}' +
      'float arm(vec3 p){' +
      '  float h=(p.y+0.49)/1.02;' +
      '  p.x+=0.046*sin(h*3.14159);' +
      '  vec3 v=vec3(0.69,1.02,0.09);' +
      '  p.y+=0.49;' +
      '  float t=clamp(dot(p,v)/dot(v,v),0.0,1.0);' +
      '  return length(p-t*v)-(0.232+0.092*smoothstep(0.14,1.0,t));' +
      '}' +
      'float scene(vec3 p){' +
      '  float a=arm(p);' +
      '  float b=arm(vec3(-p.x,p.y,-p.z));' +
      '  float blend=max(0.0,0.31-abs(a-b));' +
      '  return min(a,b)-blend*blend/0.31*0.25;' +
      '}' +
      'vec3 studio(vec3 n,vec3 p){' +
      '  vec3 r=reflect(vec3(0.0,0.0,-1.0),n);' +
      '  float y=r.y+0.14*sin(4.0*r.x+1.0)+0.18*p.x;' +
      '  float light=0.42+0.21*y+0.23*r.z+0.17*sin(r.x*4.0+y*2.0);' +
      '  light+=0.33*exp(-abs(y+0.5)*6.0);' +
      '  light*=0.33+0.67*smoothstep(-0.36,-0.19,y);' +
      '  vec3 c=mix(vec3(0.003,0.004,0.093),vec3(0.015,0.143,1.0),clamp(light*1.42,0.0,1.0));' +
      '  c+=vec3(0.13,0.21,0.69)*pow(1.0-max(0.0,n.z),2.0);' +
      '  c*=1.0-0.78*exp(-abs(y+0.22)*20.0);' +
      '  float strip=abs(r.x+0.53*r.y+0.22*p.x-0.45);' +
      '  c+=vec3(0.33,0.48,1.0)*exp(-strip*9.0)*smoothstep(-0.1,0.6,r.y);' +
      '  c+=vec3(0.96,1.0,1.0)*(1.0-smoothstep(0.038,0.064,strip))*smoothstep(0.15,0.64,r.y);' +
      '  float edge=abs(y-0.83+0.2*r.x);' +
      '  c+=vec3(0.7,0.83,1.0)*exp(-edge*28.0);' +
      '  c+=vec3(0.7,0.84,1.0)*exp(-abs(r.x+0.87)*36.0)*smoothstep(-0.4,0.45,r.y);' +
      '  vec2 panel=vec2(r.x+0.42*r.y+0.42,r.y-0.38+0.11*r.x);' +
      '  float frame=1.0-smoothstep(0.0,0.024,max(abs(panel.x)-0.19,abs(panel.y)-0.29));' +
      '  frame*=smoothstep(-0.36,0.13,p.y);' +
      '  vec2 pane=abs(fract((panel+vec2(0.19,0.29))*vec2(7.9,5.17))-0.5);' +
      '  c+=vec3(0.79,0.85,0.96)*frame*(1.0-smoothstep(0.42,0.51,max(pane.x,pane.y)))*smoothstep(0.0,0.4,r.z);' +
      '  c+=vec3(0.23,0.36,0.88)*exp(-abs(y+0.65)*24.0);' +
      '  c+=vec3(0.66,0.81,1.0)*pow(1.0-abs(n.z),6.0);' +
      '  return c;' +
      '}' +
      'void main(){' +
      '  vec2 fc=vec2(gl_FragCoord.x,uSize.y-gl_FragCoord.y);' +
      '  vec2 uv=(fc/uSize-0.5)*vec2(2.5,-2.05);' +
      '  vec3 ray=vec3(0.0,0.0,-1.0);' +
      '  vec3 origin=vec3(uv,1.45);' +
      '  origin.xy=turn(-0.10)*origin.xy;' +
      '  origin.yz=turn(uRotation.y)*origin.yz;' +
      '  ray.yz=turn(uRotation.y)*ray.yz;' +
      '  origin.xz=turn(uRotation.x)*origin.xz;' +
      '  ray.xz=turn(uRotation.x)*ray.xz;' +
      '  float t=0.0;' +
      '  float d=1.0;' +
      '  for(int i=0;i<44;i++){' +
      '    d=scene(origin+ray*t);' +
      '    if(d<0.0008 || t>2.9) break;' +
      '    t+=0.84*d;' +
      '  }' +
      '  if(d>0.005 || t>2.9){gl_FragColor=vec4(0.0);return;}' +
      '  vec3 p=origin+ray*t;' +
      '  vec2 e=vec2(0.001,0.0);' +
      '  vec3 n=normalize(vec3(' +
      '    scene(p+e.xyy)-scene(p-e.xyy),' +
      '    scene(p+e.yxy)-scene(p-e.yxy),' +
      '    scene(p+e.yyx)-scene(p-e.yyx)' +
      '  ));' +
      '  float ao=clamp(scene(p+n*0.23)/0.23,0.33,1.0);' +
      '  n.xz=turn(-uRotation.x)*n.xz;' +
      '  n.yz=turn(-uRotation.y)*n.yz;' +
      '  n.xy=turn(0.10)*n.xy;' +
      '  float alpha=1.0-smoothstep(0.0008,0.005,d);' +
      '  gl_FragColor=vec4(min(vec3(1.0),studio(n,p)*ao)*alpha,alpha);' +
      '}';

    function compile(type, src) {
      var shader = gl.createShader(type);
      if (!shader) return null;
      gl.shaderSource(shader, src);
      gl.compileShader(shader);
      if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) {
        gl.deleteShader(shader);
        return null;
      }
      return shader;
    }

    var vs = compile(gl.VERTEX_SHADER, vertSrc);
    var fs = compile(gl.FRAGMENT_SHADER, fragSrc);
    if (!vs || !fs) return;

    var program = gl.createProgram();
    gl.attachShader(program, vs);
    gl.attachShader(program, fs);
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) {
      gl.deleteProgram(program);
      return;
    }

    var buf = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    gl.bufferData(
      gl.ARRAY_BUFFER,
      new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]),
      gl.STATIC_DRAW
    );

    var aPos = gl.getAttribLocation(program, 'aPos');
    var uSize = gl.getUniformLocation(program, 'uSize');
    var uRotation = gl.getUniformLocation(program, 'uRotation');
    gl.useProgram(program);
    gl.enableVertexAttribArray(aPos);
    gl.vertexAttribPointer(aPos, 2, gl.FLOAT, false, 0, 0);

    slot.appendChild(canvas);
    slot.classList.add('has-webgl');

    var rafId = 0;
    var disposed = false;
    var start = (typeof performance !== 'undefined' ? performance.now() : Date.now());
    var reduced = false;
    try {
      reduced = !!(
        window.matchMedia &&
        window.matchMedia('(prefers-reduced-motion: reduce)').matches
      );
    } catch (_) {
      reduced = false;
    }

    function resize() {
      var rect = slot.getBoundingClientRect();
      var dpr = Math.min(window.devicePixelRatio || 1, 2);
      var w = Math.max(2, Math.round((rect.width || 240) * dpr));
      var h = Math.max(2, Math.round((rect.height || 160) * dpr));
      if (canvas.width !== w || canvas.height !== h) {
        canvas.width = w;
        canvas.height = h;
      }
      gl.viewport(0, 0, canvas.width, canvas.height);
    }

    function drawFrame(now) {
      if (disposed) return;
      resize();
      var elapsed = reduced ? 0 : (now - start) * 0.001;
      var yaw = -0.22 + elapsed * 0.85;
      var pitch = 0.08 + (reduced ? 0 : 0.1 * Math.sin(elapsed * 1.25));
      gl.clearColor(0, 0, 0, 0);
      gl.clear(gl.COLOR_BUFFER_BIT);
      gl.uniform2f(uSize, canvas.width, canvas.height);
      gl.uniform2f(uRotation, yaw, pitch);
      gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
      if (!reduced) {
        rafId = window.requestAnimationFrame(drawFrame);
      }
    }

    drawFrame(start);

    stopBoot3dMark = function () {
      if (disposed) return;
      disposed = true;
      if (rafId) window.cancelAnimationFrame(rafId);
      try {
        var lose = gl.getExtension('WEBGL_lose_context');
        if (lose) lose.loseContext();
      } catch (_) {}
    };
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
      if (stopBoot3dMark) {
        stopBoot3dMark();
        stopBoot3dMark = null;
      }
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
    try {
      mountBoot3dMark();
    } catch (_) {
      // Never let decorative 3D boot rendering block Flutter startup.
    }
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
