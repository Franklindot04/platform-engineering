// Zoomable diagrams in the docs.
//
// The docs theme draws each ```mermaid block after the page loads: it replaces the
// <pre class="mermaid"> with a <div class="mermaid"> that holds the drawing in a closed
// shadow root. This script watches for those rendered elements, gives each one an
// Expand control, and on request moves the rendered element itself into an overlay.
// A placeholder marks its place in the page, and closing the overlay puts it back there
// with its original inline style, so nothing is copied or drawn again.
(function () {
  "use strict";

  var NARROW = "(max-width: 767.98px)";
  var MAX_SCALE = 4; // largest scale the overlay opens at
  var enhanced = new WeakSet();
  var count = 0;
  var open = null; // state of the open overlay, or null

  // 1. Find rendered diagrams

  function isRendered(el) {
    return el.nodeType === 1 && el.tagName === "DIV" && el.classList.contains("mermaid");
  }

  function scan(root) {
    if (!root || root.nodeType !== 1) return;
    if (isRendered(root)) enhance(root);
    var found = root.querySelectorAll ? root.querySelectorAll("div.mermaid") : [];
    for (var i = 0; i < found.length; i++) enhance(found[i]);
  }

  var observer = new MutationObserver(function (records) {
    for (var i = 0; i < records.length; i++) {
      var added = records[i].addedNodes;
      for (var j = 0; j < added.length; j++) scan(added[j]);
    }
    // A page change can remove the diagram that is open.
    if (open && !open.placeholder.isConnected) close(false);
  });

  // 2. Add the Expand control

  function headingBefore(el) {
    var node = el.previousElementSibling;
    while (node) {
      if (/^H[1-6]$/.test(node.tagName)) {
        return node.textContent.replace(/\s+/g, " ").replace(/¶$/, "").trim();
      }
      node = node.previousElementSibling;
    }
    return "";
  }

  function enhance(host) {
    if (enhanced.has(host) || host.closest(".dz-overlay")) return;
    enhanced.add(host);
    count += 1;

    var name = headingBefore(host) || "diagram " + count;
    var wrapper = document.createElement("div");
    wrapper.className = "dz";
    host.parentNode.insertBefore(wrapper, host);
    wrapper.appendChild(host);

    var button = document.createElement("button");
    button.type = "button";
    button.className = "dz-expand";
    button.setAttribute("aria-label", "Expand diagram: " + name);
    button.setAttribute("aria-haspopup", "dialog");
    button.innerHTML =
      '<svg aria-hidden="true" viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 3h6v6M9 21H3v-6M21 3l-7 7M3 21l7-7"></path></svg><span>Expand</span>';
    wrapper.appendChild(button);

    button.addEventListener("click", function () {
      openOverlay(host, button, name);
    });
    host.addEventListener("click", function () {
      if (!open) openOverlay(host, button, name);
    });
  }

  // 3. Measure the diagram's natural size. The drawing keeps its own maximum width, so
  //    its height stops growing once the host is at least that wide.

  function heightAt(host, width) {
    host.style.width = width + "px";
    return host.getBoundingClientRect().height;
  }

  function naturalSize(host) {
    var full = heightAt(host, 8000);
    var low = 40;
    var high = 8000;
    while (high - low > 2) {
      var mid = Math.floor((low + high) / 2);
      if (heightAt(host, mid) >= full - 0.5) high = mid;
      else low = mid;
    }
    return { width: high, height: heightAt(host, high) };
  }

  // 4. Overlay

  var PAD = 24; // space between the panel's edge and the diagram, in px
  var MIN_ZOOM = 0.25;
  var MAX_ZOOM = 4;
  var STEP = 0.25;

  var ICON = {
    out: '<svg aria-hidden="true" viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M5 12h14"></path></svg>',
    in: '<svg aria-hidden="true" viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M12 5v14M5 12h14"></path></svg>',
    close: '<svg aria-hidden="true" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M6 6l12 12M18 6L6 18"></path></svg>'
  };

  function build(name) {
    var overlay = document.createElement("div");
    overlay.className = "dz-overlay";
    overlay.setAttribute("role", "dialog");
    overlay.setAttribute("aria-modal", "true");
    overlay.setAttribute("aria-label", "Diagram: " + name);
    overlay.innerHTML =
      '<div class="dz-bar">' +
      '<div class="dz-zoom" role="toolbar" aria-label="Zoom">' +
      '<button type="button" class="dz-btn" data-zoom="out" aria-label="Zoom out" title="Zoom out (−)">' + ICON.out + "</button>" +
      '<output class="dz-level" aria-live="polite" aria-label="Zoom level">100%</output>' +
      '<button type="button" class="dz-btn" data-zoom="in" aria-label="Zoom in" title="Zoom in (+)">' + ICON.in + "</button>" +
      '<button type="button" class="dz-btn dz-btn--text" data-zoom="fit" aria-label="Fit to window" title="Fit to window (0)">Fit</button>' +
      "</div>" +
      '<button type="button" class="dz-close" aria-label="Close diagram">' + ICON.close + "<span>Close</span></button>" +
      "</div>" +
      '<div class="dz-stage"><div class="dz-frame"></div></div>';
    return overlay;
  }

  function part(selector) {
    return open.overlay.querySelector(selector);
  }

  // The scale the overlay opens at. Wide screens: the whole diagram fits the window.
  // Narrow screens: never below the natural size, so the text stays readable.
  function fitScale() {
    var stage = part(".dz-stage");
    var cs = window.getComputedStyle(stage);
    var availW = stage.clientWidth - parseFloat(cs.paddingLeft) - parseFloat(cs.paddingRight) - 2 * PAD;
    var availH = stage.clientHeight - parseFloat(cs.paddingTop) - parseFloat(cs.paddingBottom) - 2 * PAD;
    var fit = Math.min(availW / open.size.width, availH / open.size.height);
    if (window.matchMedia(NARROW).matches) fit = Math.max(fit, 1);
    return Math.min(Math.max(fit, 0.05), MAX_SCALE);
  }

  function clampZoom(scale) {
    return Math.min(Math.max(scale, MIN_ZOOM), MAX_ZOOM);
  }

  // Size the panel and scale the diagram, without moving the scroll position.
  function setScale(scale) {
    var stage = part(".dz-stage");
    var frame = part(".dz-frame");
    open.scale = scale;
    open.host.style.width = open.size.width + "px";
    open.host.style.transform = "scale(" + scale + ")";
    frame.style.width = Math.round(open.size.width * scale + 2 * PAD) + "px";
    frame.style.height = Math.round(open.size.height * scale + 2 * PAD) + "px";
    centre(stage, frame);

    part(".dz-level").textContent = Math.round(scale * 100) + "%";
    part('[data-zoom="out"]').setAttribute("aria-disabled", scale <= MIN_ZOOM + 0.001 ? "true" : "false");
    part('[data-zoom="in"]').setAttribute("aria-disabled", scale >= MAX_ZOOM - 0.001 ? "true" : "false");

    var pannable = stage.scrollWidth > stage.clientWidth + 1 || stage.scrollHeight > stage.clientHeight + 1;
    stage.classList.toggle("dz-stage--pan", pannable);
    stage.tabIndex = pannable ? 0 : -1;
  }

  // On an axis where the diagram card is smaller than the panel, a margin centres it. Where it
  // is larger, the margin is 0, so it starts at the top left and scrolls. The margins are
  // cleared first, so the scrollbars measured are the ones the card's size causes.
  function centre(stage, frame) {
    frame.style.marginLeft = "0px";
    frame.style.marginTop = "0px";
    var cs = window.getComputedStyle(stage);
    var availW = stage.clientWidth - parseFloat(cs.paddingLeft) - parseFloat(cs.paddingRight);
    var availH = stage.clientHeight - parseFloat(cs.paddingTop) - parseFloat(cs.paddingBottom);
    frame.style.marginLeft = Math.max(0, Math.floor((availW - frame.offsetWidth) / 2)) + "px";
    frame.style.marginTop = Math.max(0, Math.floor((availH - frame.offsetHeight) / 2)) + "px";
  }

  function within(x, y, r) {
    return x >= r.left && x <= r.right && y >= r.top && y <= r.bottom;
  }

  // The part of the panel where content shows: inside its border, without scrollbars.
  function panelView() {
    var stage = part(".dz-stage");
    var r = stage.getBoundingClientRect();
    var left = r.left + stage.clientLeft;
    var top = r.top + stage.clientTop;
    return { left: left, top: top, right: left + stage.clientWidth, bottom: top + stage.clientHeight };
  }

  // True when the point (x, y) on screen is on the drawing: the diagram card's box,
  // cut to the part of the panel where it shows. When zoomed in, the card's box runs
  // far past the panel, but only the visible part counts.
  function onCard(x, y) {
    var card = part(".dz-frame").getBoundingClientRect();
    var view = panelView();
    return within(x, y, {
      left: Math.max(card.left, view.left),
      top: Math.max(card.top, view.top),
      right: Math.min(card.right, view.right),
      bottom: Math.min(card.bottom, view.bottom)
    });
  }

  function onToolbar(x, y) {
    return within(x, y, part(".dz-bar").getBoundingClientRect());
  }

  // True when the point is on one of the panel's scrollbars.
  function onScrollbar(x, y) {
    var r = part(".dz-stage").getBoundingClientRect();
    var view = panelView();
    return within(x, y, r) && !within(x, y, view) &&
      (x > view.right || y > view.bottom);
  }

  // Zoom so that the diagram point under (clientX, clientY) stays where it is. With no
  // point given, the centre of the visible area stays in place.
  function zoomTo(scale, clientX, clientY) {
    if (!open) return;
    scale = clampZoom(scale);
    var stage = part(".dz-stage");
    var frame = part(".dz-frame");
    var rect = stage.getBoundingClientRect();
    var x = clientX === undefined ? stage.clientWidth / 2 : clientX - rect.left - stage.clientLeft;
    var y = clientY === undefined ? stage.clientHeight / 2 : clientY - rect.top - stage.clientTop;
    var old = open.scale;
    var px = (stage.scrollLeft + x - frame.offsetLeft - PAD) / old;
    var py = (stage.scrollTop + y - frame.offsetTop - PAD) / old;

    setScale(scale);
    open.atFit = false;
    stage.scrollLeft = px * scale + frame.offsetLeft + PAD - x;
    stage.scrollTop = py * scale + frame.offsetTop + PAD - y;
  }

  function zoomStep(direction) {
    var level = open.scale / STEP;
    var next = direction > 0 ? Math.floor(level + 0.001) + 1 : Math.ceil(level - 0.001) - 1;
    zoomTo(next * STEP);
  }

  function fit() {
    if (!open) return;
    open.fit = fitScale();
    setScale(open.fit);
    open.atFit = true;
    part(".dz-stage").scrollTo(0, 0);
  }

  function onResize() {
    if (!open) return;
    if (open.atFit) fit();
    else setScale(open.scale);
  }

  // Drag with the mouse to pan when the diagram is larger than the window.
  function startPan(event) {
    var stage = event.currentTarget;
    if (event.pointerType !== "mouse" || event.button !== 0) return;
    if (!stage.classList.contains("dz-stage--pan") || event.target.closest("button")) return;
    var pan = {
      x: event.clientX,
      y: event.clientY,
      left: stage.scrollLeft,
      top: stage.scrollTop,
      moved: false
    };
    open.pan = pan;
    stage.setPointerCapture(event.pointerId);

    function move(e) {
      var dx = e.clientX - pan.x;
      var dy = e.clientY - pan.y;
      if (!pan.moved && Math.abs(dx) + Math.abs(dy) > 3) {
        pan.moved = true;
        stage.classList.add("dz-stage--panning");
      }
      if (pan.moved) {
        stage.scrollLeft = pan.left - dx;
        stage.scrollTop = pan.top - dy;
      }
    }
    function end(e) {
      stage.removeEventListener("pointermove", move);
      stage.removeEventListener("pointerup", end);
      stage.removeEventListener("pointercancel", end);
      stage.classList.remove("dz-stage--panning");
      if (stage.hasPointerCapture(e.pointerId)) stage.releasePointerCapture(e.pointerId);
    }
    stage.addEventListener("pointermove", move);
    stage.addEventListener("pointerup", end);
    stage.addEventListener("pointercancel", end);
  }

  // Ctrl or Cmd with the wheel zooms around the pointer; a trackpad pinch arrives the
  // same way. Plain wheel scrolling is left alone.
  function onWheel(event) {
    if (!open || !(event.ctrlKey || event.metaKey)) return;
    event.preventDefault();
    var delta = event.deltaMode === 1 ? event.deltaY * 16 : event.deltaY;
    zoomTo(open.scale * Math.exp(-delta * 0.002), event.clientX, event.clientY);
  }

  // Some browsers send a trackpad pinch as gesture events instead.
  function onGesture(event) {
    if (!open) return;
    event.preventDefault();
    if (event.type === "gesturestart") open.gestureScale = open.scale;
    else zoomTo(open.gestureScale * event.scale, event.clientX, event.clientY);
  }

  // Stop the page scrolling behind the overlay. When hiding the scrollbar widens the
  // page (no reserved scrollbar space), pad the body by that width so nothing shifts.
  function lockScroll() {
    var root = document.documentElement;
    var saved = { overflow: root.style.overflow, padding: document.body.style.paddingRight };
    var before = document.body.getBoundingClientRect().width;
    root.style.overflow = "hidden";
    var gap = Math.round(document.body.getBoundingClientRect().width - before);
    if (gap > 0) document.body.style.paddingRight = gap + "px";
    return saved;
  }

  function unlockScroll(saved) {
    document.documentElement.style.overflow = saved.overflow;
    document.body.style.paddingRight = saved.padding;
  }

  function openOverlay(host, button, name) {
    if (open) return;

    var placeholder = document.createComment("diagram placeholder");
    var savedStyle = host.getAttribute("style");
    host.parentNode.insertBefore(placeholder, host);

    var overlay = build(name);
    var frame = overlay.querySelector(".dz-frame");
    overlay.style.visibility = "hidden";
    document.body.appendChild(overlay);
    frame.appendChild(host);

    open = {
      host: host,
      button: button,
      placeholder: placeholder,
      savedStyle: savedStyle,
      overlay: overlay,
      scroll: lockScroll(),
      size: null,
      scale: 1,
      fit: 1,
      atFit: true,
      pan: null
    };
    open.size = naturalSize(host);
    host.classList.add("dz-host");
    fit();
    overlay.style.visibility = "";
    overlay.classList.add("dz-overlay--open");

    var stage = overlay.querySelector(".dz-stage");
    overlay.querySelector(".dz-close").addEventListener("click", function () {
      close(true);
    });
    overlay.querySelector(".dz-zoom").addEventListener("click", function (event) {
      var control = event.target.closest("[data-zoom]");
      if (!control || control.getAttribute("aria-disabled") === "true") return;
      var action = control.getAttribute("data-zoom");
      if (action === "fit") fit();
      else zoomStep(action === "in" ? 1 : -1);
    });
    // Where a press starts, so a press on the drawing or the toolbar, or a drag, does
    // not close.
    overlay.addEventListener("pointerdown", function (event) {
      if (!open) return;
      var x = event.clientX;
      var y = event.clientY;
      open.down = { x: x, y: y, keep: onCard(x, y) || onToolbar(x, y) || onScrollbar(x, y) };
    }, true);
    // A click closes unless it lands on the drawing or the toolbar. The empty part of
    // the panel around a smaller diagram and the frame around the panel both close.
    // Every click is judged by where the press and the click land compared with the
    // card's and the toolbar's boxes on screen, not by the event target: the drawing
    // sits in a shadow root, and while panning the panel holds the pointer, so the
    // target does not say where the click was. A click with no press before it comes
    // from the keyboard on a button, and does not close either.
    overlay.addEventListener("click", function (event) {
      if (!open) return;
      var down = open.down;
      open.down = null;
      open.pan = null;
      if (!down || down.keep) return;
      var x = event.clientX;
      var y = event.clientY;
      if (Math.abs(x - down.x) + Math.abs(y - down.y) > 3) return;
      if (onCard(x, y) || onToolbar(x, y) || onScrollbar(x, y)) return;
      close(true);
    });
    stage.addEventListener("pointerdown", startPan);
    stage.addEventListener("wheel", onWheel, { passive: false });
    overlay.addEventListener("gesturestart", onGesture);
    overlay.addEventListener("gesturechange", onGesture);
    overlay.addEventListener("keydown", trapFocus);
    overlay.querySelector(".dz-close").focus();
  }

  function close(restoreFocus) {
    if (!open) return;
    var state = open;
    open = null;

    state.host.classList.remove("dz-host");
    if (state.savedStyle === null) state.host.removeAttribute("style");
    else state.host.setAttribute("style", state.savedStyle);
    if (state.placeholder.isConnected) state.placeholder.replaceWith(state.host);
    else state.placeholder.remove();

    state.overlay.remove();
    unlockScroll(state.scroll);
    if (restoreFocus && state.button.isConnected) state.button.focus();
  }

  function trapFocus(event) {
    if (event.key !== "Tab" || !open) return;
    var items = Array.prototype.slice.call(open.overlay.querySelectorAll("button"));
    var stage = part(".dz-stage");
    if (stage.tabIndex === 0) items.push(stage);
    var index = items.indexOf(document.activeElement);
    var next = event.shiftKey ? index - 1 : index + 1;
    if (next < 0) next = items.length - 1;
    if (next >= items.length) next = 0;
    items[next].focus();
    event.preventDefault();
  }

  // Keys while a diagram is open: Esc closes, + and − zoom, 0 fits.
  document.addEventListener("keydown", function (event) {
    if (!open) return;
    if (event.key === "Escape" || event.key === "Esc") {
      event.preventDefault();
      event.stopPropagation();
      close(true);
      return;
    }
    if (event.ctrlKey || event.metaKey || event.altKey) return;
    var handled = true;
    if (event.key === "+" || event.key === "=") zoomStep(1);
    else if (event.key === "-" || event.key === "_" || event.key === "−") zoomStep(-1);
    else if (event.key === "0") fit();
    else handled = false;
    if (handled) {
      event.preventDefault();
      event.stopPropagation();
    }
  }, true);

  window.addEventListener("resize", onResize);
  window.addEventListener("popstate", function () {
    close(false);
  });

  // 5. Start, and again after each page change when the theme loads pages in place.

  // Until a diagram is drawn, theme.css hides its source behind a placeholder. If one
  // is still not drawn after this long (the drawing code did not load, for example),
  // show its source again so the content stays readable.
  var SOURCE_AFTER = 15000;

  function showSourceLater() {
    var blocks = Array.prototype.slice.call(document.querySelectorAll('pre.mermaid, pre[class=""]'));
    if (!blocks.length) return;
    window.setTimeout(function () {
      blocks.forEach(function (block) {
        if (block.isConnected) block.classList.add("dz-source");
      });
    }, SOURCE_AFTER);
  }

  function start() {
    observer.observe(document.body, { childList: true, subtree: true });
    scan(document.body);
    showSourceLater();
  }

  if (window.document$ && typeof window.document$.subscribe === "function") {
    var started = false;
    window.document$.subscribe(function () {
      close(false);
      if (!started) {
        started = true;
        start();
      } else {
        scan(document.body);
        showSourceLater();
      }
    });
  } else if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", start);
  } else {
    start();
  }
})();
