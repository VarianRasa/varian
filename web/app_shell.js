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

    // Full-screen 3D scene: sculpted cobalt V mark + orbiting 3D chrome
    // spheres + tilted 3D orbit ring + 3D studio perspective stage.
    var fragSrc =
      'precision highp float;' +
      'uniform vec2 uSize;' +
      'uniform vec2 uRotation;' +
      'uniform float uTime;' +
      'uniform float uLight;' +
      'uniform float uBuffer;' +
      'mat2 turn(float a){return mat2(cos(a),sin(a),-sin(a),cos(a));}' +
      'float arm(vec3 p){' +
      '  float h=(p.y+0.49)/1.02;' +
      '  p.x+=0.046*sin(h*3.14159);' +
      '  vec3 v=vec3(0.69,1.02,0.09);' +
      '  p.y+=0.49;' +
      '  float t=clamp(dot(p,v)/dot(v,v),0.0,1.0);' +
      '  return length(p-t*v)-(0.232+0.092*smoothstep(0.14,1.0,t));' +
      '}' +
      'float vSdf(vec3 p){' +
      '  p.y-=mix(0.045,0.0,uBuffer)*sin(uTime*1.35);' +
      '  p.xy=turn(-0.10)*p.xy;' +
      '  p.yz=turn(uRotation.y)*p.yz;' +
      '  p.xz=turn(uRotation.x)*p.xz;' +
      '  float a=arm(p);' +
      '  float b=arm(vec3(-p.x,p.y,-p.z));' +
      '  float blend=max(0.0,0.31-abs(a-b));' +
      '  return min(a,b)-blend*blend/0.31*0.25;' +
      '}' +
      'float ringSdf(vec3 p){' +
      '  p.y-=0.045*sin(uTime*1.35);' +
      '  p.xy=turn(-0.38+0.06*sin(uTime*0.7))*p.xy;' +
      '  p.yz=turn(0.28)*p.yz;' +
      '  vec2 q=vec2(length(p.xz)-1.24,p.y);' +
      '  return length(q)-0.0085;' +
      '}' +
      'float spheresSdf(vec3 p,out float hitId){' +
      '  float t=uTime*0.65;' +
      '  vec3 s1=vec3(1.18*cos(t),0.12*sin(t*1.3)-0.04,1.18*sin(t));' +
      '  s1.xy=turn(-0.36)*s1.xy;' +
      '  vec3 s2=vec3(0.92*cos(t*0.85+2.1),0.48*sin(t*0.9+0.5),0.92*sin(t*0.85+2.1));' +
      '  vec3 s3=vec3(1.06*cos(t*0.7+4.2),-0.42*sin(t*1.1+1.2),1.06*sin(t*0.7+4.2));' +
      '  float d1=length(p-s1)-0.115;' +
      '  float d2=length(p-s2)-0.058;' +
      '  float d3=length(p-s3)-0.088;' +
      '  hitId=1.0;' +
      '  float d=d1;' +
      '  if(d2<d){d=d2;hitId=2.0;}' +
      '  if(d3<d){d=d3;hitId=3.0;}' +
      '  return d;' +
      '}' +
      'vec2 mapScene(vec3 p){' +
      '  float dv=vSdf(p);' +
      '  if(uBuffer>0.5) return vec2(dv,0.0);' +
      '  float dr=ringSdf(p);' +
      '  float sid=0.0;' +
      '  float ds=spheresSdf(p,sid);' +
      '  float d=dv;float m=0.0;' +
      '  if(ds<d){d=ds;m=1.0;}' +
      '  if(dr<d){d=dr;m=2.0;}' +
      '  return vec2(d,m);' +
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
      'vec3 chrome(vec3 n,vec3 rd){' +
      '  vec3 r=reflect(rd,n);' +
      '  float hor=smoothstep(-0.08,0.12,r.y);' +
      '  vec3 sky=mix(vec3(0.05,0.08,0.16),vec3(0.92,0.95,1.0),hor);' +
      '  sky=mix(sky,vec3(0.07,0.21,0.94),0.55*smoothstep(-0.45,0.05,r.y)*(1.0-hor));' +
      '  float spec=pow(max(0.0,dot(r,normalize(vec3(-0.45,0.75,0.5)))),18.0);' +
      '  float fres=pow(1.0-max(0.0,dot(n,-rd)),3.0);' +
      '  return clamp(sky+vec3(0.95,0.98,1.0)*spec+vec3(0.12,0.32,0.98)*fres*0.45,0.0,1.0);' +
      '}' +
      'vec3 backdrop(vec2 uv,vec3 ro,vec3 rd){' +
      '  vec3 darkBase=mix(vec3(0.024,0.035,0.075),vec3(0.055,0.115,0.34),exp(-dot(uv,uv)*0.95)*0.65);' +
      '  vec3 lightBase=mix(vec3(0.980,0.973,0.961),vec3(0.915,0.935,0.988),exp(-dot(uv,uv)*1.1)*0.75);' +
      '  vec3 col=mix(darkBase,lightBase,uLight);' +
      '  if(rd.y<-0.015){' +
      '    float tf=(-1.04-ro.y)/rd.y;' +
      '    if(tf>0.0 && tf<18.0){' +
      '      vec3 fp=ro+rd*tf;' +
      '      float fade=exp(-tf*0.26)*smoothstep(-0.015,-0.16,rd.y);' +
      '      vec2 g=abs(fract(fp.xz*1.15-0.5)-0.5)/0.025;' +
      '      float grid=1.0-min(1.0,min(g.x,g.y));' +
      '      vec3 gridCol=mix(vec3(0.14,0.32,0.95),vec3(0.07,0.21,0.94),uLight);' +
      '      col=mix(col,gridCol,grid*fade*mix(0.28,0.14,uLight));' +
      '      float sh=exp(-dot(fp.xz,fp.xz)*1.55);' +
      '      vec3 shCol=mix(vec3(0.02,0.07,0.32),vec3(0.18,0.24,0.48),uLight);' +
      '      col=mix(col,shCol,sh*mix(0.55,0.24,uLight)*smoothstep(-0.015,-0.18,rd.y));' +
      '    }' +
      '  }' +
      '  return col;' +
      '}' +
      'void main(){' +
      '  float s=min(uSize.x,uSize.y);' +
      '  vec2 uv=(vec2(gl_FragCoord.x,uSize.y-gl_FragCoord.y)-0.5*uSize)/s;' +
      '  vec2 suv=uv*vec2(1.0,-1.0);' +
      '  vec3 ro=mix(vec3(0.0,0.06,3.25),vec3(0.0,0.09,3.65),uBuffer);' +
      '  vec3 rd=normalize(vec3(suv*1.45,-1.85));' +
      '  vec3 col=uBuffer>0.5?vec3(0.0):backdrop(uv,ro,rd);' +
      '  float outAlpha=uBuffer>0.5?0.0:1.0;' +
      '  float b=dot(ro,rd);' +
      '  float c=dot(ro,ro)-2.75;' +
      '  if(b*b-c>0.0){' +
      '    float t=max(0.4,-b-sqrt(b*b-c));' +
      '    float tmax=min(6.4,-b+sqrt(b*b-c));' +
      '    vec2 res=vec2(1.0,0.0);' +
      '    for(int i=0;i<44;i++){' +
      '      res=mapScene(ro+rd*t);' +
      '      if(res.x<0.001 || t>tmax) break;' +
      '      t+=0.84*res.x;' +
      '    }' +
      '    float edgeMax=mix(0.006,0.014,uBuffer);' +
      '    if(res.x<edgeMax && t<=tmax){' +
      '      vec3 p=ro+rd*t;' +
      '      vec2 e=vec2(0.0014,0.0);' +
      '      vec3 n=normalize(vec3(' +
      '        mapScene(p+e.xyy).x-mapScene(p-e.xyy).x,' +
      '        mapScene(p+e.yxy).x-mapScene(p-e.yxy).x,' +
      '        mapScene(p+e.yyx).x-mapScene(p-e.yyx).x' +
      '      ));' +
      '      float ao=clamp(mapScene(p+n*0.23).x/0.23,0.36,1.0);' +
      '      vec3 objCol;' +
      '      if(res.y<0.5){' +
      '        vec3 ln=n;' +
      '        ln.xz=turn(-uRotation.x)*ln.xz;' +
      '        ln.yz=turn(-uRotation.y)*ln.yz;' +
      '        ln.xy=turn(0.10)*ln.xy;' +
      '        objCol=min(vec3(1.0),studio(ln,p)*ao);' +
      '      }else if(res.y<1.5){' +
      '        objCol=chrome(n,rd)*mix(0.75,1.0,ao);' +
      '      }else{' +
      '        objCol=mix(vec3(0.07,0.21,0.94),vec3(0.45,0.68,1.0),pow(1.0-max(0.0,dot(n,-rd)),2.0));' +
      '      }' +
      '      float edgeAlpha=1.0-smoothstep(0.001,edgeMax,res.x);' +
      '      if(uBuffer>0.5){' +
      '        col=objCol*edgeAlpha;' +
      '        outAlpha=edgeAlpha;' +
      '      }else{' +
      '        col=mix(col,objCol,edgeAlpha);' +
      '      }' +
      '    }' +
      '  }' +
      '  gl_FragColor=vec4(col,outAlpha);' +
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
    var uTime = gl.getUniformLocation(program, 'uTime');
    var uLight = gl.getUniformLocation(program, 'uLight');
    var uBuffer = gl.getUniformLocation(program, 'uBuffer');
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

    function isExhibitBuffer() {
      return document.documentElement.classList.contains('is-exhibit');
    }

    function isLightScene() {
      if (isExhibitBuffer()) return 1.0;
      try {
        if (
          window.matchMedia &&
          window.matchMedia('(prefers-color-scheme: light)').matches
        ) {
          return 1.0;
        }
      } catch (_) {}
      return 0.0;
    }

    function resize() {
      var rect = slot.getBoundingClientRect();
      var buffer = isExhibitBuffer();
      var dpr = Math.min(window.devicePixelRatio || 1, buffer ? 2.5 : 1.5);
      var w = Math.max(2, Math.round((rect.width || (buffer ? 48 : window.innerWidth) || 960) * dpr));
      var h = Math.max(2, Math.round((rect.height || (buffer ? 48 : window.innerHeight) || 640) * dpr));
      if (canvas.width !== w || canvas.height !== h) {
        canvas.width = w;
        canvas.height = h;
      }
      gl.viewport(0, 0, canvas.width, canvas.height);
    }

    function drawFrame(now) {
      if (disposed) return;
      resize();
      var buffer = isExhibitBuffer();
      var elapsed = reduced ? 0 : (now - start) * 0.001;
      var yaw = -0.22 + elapsed * (buffer ? 1.85 : 0.72);
      var pitch = 0.08 + (reduced ? 0 : (buffer ? 0.06 : 0.09) * Math.sin(elapsed * 1.15));
      if (buffer) {
        gl.clearColor(0, 0, 0, 0);
        gl.clear(gl.COLOR_BUFFER_BIT);
      }
      gl.uniform2f(uSize, canvas.width, canvas.height);
      gl.uniform2f(uRotation, yaw, pitch);
      gl.uniform1f(uTime, elapsed);
      gl.uniform1f(uLight, isLightScene());
      gl.uniform1f(uBuffer, buffer ? 1.0 : 0.0);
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
      var isPlusHost = host.indexOf('plus.') === 0 ||
        host === 'plus-varian.web.app' ||
        host === 'plus-varian.pages.dev';
      var landingOrigin = host === 'plus-varian.web.app' ||
        host === 'plus.varian.web.app'
        ? 'https://plus-varian.pages.dev'
        : (isPlusHost ? origin : 'https://plus-varian.pages.dev');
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

  function shouldHideBootSplashForHost() {
    try {
      if (document.documentElement.classList.contains('no-boot-splash')) {
        return true;
      }
      var host = (window.location.hostname || window.location.host || '')
        .toLowerCase()
        .split(':')[0];
      return host === 'varian.web.app' || host === 'varian.pages.dev';
    } catch (_) {
      return false;
    }
  }

  function removeBootSnapshotNow() {
    var snapshot = document.getElementById('varian-boot-snapshot');
    if (!snapshot) return;
    snapshot.setAttribute('aria-hidden', 'true');
    snapshot.style.pointerEvents = 'none';
    snapshot.style.display = 'none';
    if (snapshot.parentNode) snapshot.parentNode.removeChild(snapshot);
  }

  function bootFlutterApp() {
    if (window.__varianBootStarted) return;
    window.__varianBootStarted = true;
    setHostRelativeSeoUrls();
    if (shouldHideBootSplashForHost()) {
      removeBootSnapshotNow();
    } else {
      try {
        mountBoot3dMark();
      } catch (_) {
        // Never let decorative 3D boot rendering block Flutter startup.
      }
      window.addEventListener('flutter-first-frame', hideBootSnapshot, { once: true });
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
