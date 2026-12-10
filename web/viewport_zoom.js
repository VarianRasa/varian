(() => {
  // Flutter Web replaces the index viewport with a no-zoom value and sets
  // body touch-action: none after startup. Keep browser pinch magnification
  // available for low-vision users while preserving single-finger canvas
  // pointer and drag handling (pinch-zoom suppresses browser scroll/pan).
  const relaxViewport = () => {
    const viewport = document.querySelector('meta[name="viewport"]');
    if (!viewport) return;

    const settings = viewport.content
      .split(',')
      .map((setting) => setting.trim())
      .filter(
        (setting) =>
          !/^maximum-scale\s*=\s*1(?:\.0+)?$/i.test(setting) &&
          !/^user-scalable\s*=\s*no$/i.test(setting),
      );
    const content = settings.join(', ');
    if (content !== viewport.content) viewport.content = content;
  };

  const relaxTouchAction = () => {
    const body = document.body;
    if (!body) return;
    if (body.style.touchAction === 'none') {
      body.style.touchAction = 'pinch-zoom';
    }
  };

  // Flutter Web resizes <flutter-view> to visualViewport.width/height even
  // during browser pinch-zoom (scale > 1), which shrinks the canvas into a
  // corner of the magnified viewport. Keep layout dimensions steady during
  // pinch magnification while preserving native visualViewport shrinking for
  // virtual keyboards (scale === 1).
  const preserveLayoutViewportDuringPinchZoom = () => {
    const vv = window.visualViewport;
    if (!vv || typeof VisualViewport === 'undefined') return;
    const widthDesc = Object.getOwnPropertyDescriptor(
      VisualViewport.prototype,
      'width',
    );
    const heightDesc = Object.getOwnPropertyDescriptor(
      VisualViewport.prototype,
      'height',
    );
    if (
      !widthDesc ||
      !heightDesc ||
      !widthDesc.configurable ||
      !heightDesc.configurable ||
      typeof widthDesc.get !== 'function' ||
      typeof heightDesc.get !== 'function'
    ) {
      return;
    }
    const origWidth = widthDesc.get;
    const origHeight = heightDesc.get;
    try {
      Object.defineProperty(vv, 'width', {
        configurable: true,
        get() {
          const w = origWidth.call(this);
          const s = this.scale || 1;
          return s > 1.01 ? w * s : w;
        },
      });
      Object.defineProperty(vv, 'height', {
        configurable: true,
        get() {
          const h = origHeight.call(this);
          const s = this.scale || 1;
          return s > 1.01 ? h * s : h;
        },
      });
    } catch (_) {
      // Leave browser defaults intact if redefining visualViewport is blocked.
    }
  };

  preserveLayoutViewportDuringPinchZoom();

  const headObserver = new MutationObserver(relaxViewport);
  headObserver.observe(document.head, {
    attributes: true,
    attributeFilter: ['content', 'name'],
    childList: true,
    subtree: true,
  });

  const observeBody = () => {
    if (!document.body) return;
    const bodyObserver = new MutationObserver(relaxTouchAction);
    bodyObserver.observe(document.body, {
      attributes: true,
      attributeFilter: ['style'],
    });
    relaxTouchAction();
  };

  relaxViewport();
  if (document.body) {
    observeBody();
  } else {
    document.addEventListener('DOMContentLoaded', observeBody, { once: true });
  }
})();
