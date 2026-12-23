/* ---------------------------------------------------------------
   读书笔记站 · 交互增强
   - 全站粒子背景（跟随主题色 / 可关闭 / 尊重减弱动画偏好）
   - 顶部阅读进度条
   - 页眉工具条：侧栏折叠、专注模式、字号缩放、粒子开关
   - 图片 Lightbox（点击正文大图）
   - 阅读位置记忆（“继续阅读”提示条）
   本站未启用 navigation.instant，脚本在 DOMContentLoaded 执行一次即可。
   --------------------------------------------------------------- */
(function () {
  "use strict";

  var doc = document;
  var root = doc.documentElement;

  /* ---------------------------------------------------------- 存储 */
  var store = {
    get: function (key, fallback) {
      try {
        var raw = window.localStorage.getItem("book." + key);
        return raw === null ? fallback : JSON.parse(raw);
      } catch (err) {
        return fallback;
      }
    },
    set: function (key, value) {
      try {
        window.localStorage.setItem("book." + key, JSON.stringify(value));
      } catch (err) { /* 隐私模式忽略 */ }
    },
    del: function (key) {
      try {
        window.localStorage.removeItem("book." + key);
      } catch (err) { /* 隐私模式忽略 */ }
    }
  };

  function clamp(v, lo, hi) {
    return Math.min(hi, Math.max(lo, v));
  }

  var reduceQuery = window.matchMedia
    ? window.matchMedia("(prefers-reduced-motion: reduce)")
    : { matches: false, addEventListener: null };
  function reduced() {
    return !!reduceQuery.matches;
  }

  /* -------------------------------------------- 首屏偏好（尽早恢复） */
  var FONT_MIN = 0.85;
  var FONT_MAX = 1.35;
  var FONT_STEP = 0.05;
  var fontScale = clamp(Number(store.get("fontScale", 1)) || 1, FONT_MIN, FONT_MAX);
  root.style.setProperty("--book-font-scale", fontScale.toFixed(2));
  if (store.get("sidebar", "on") === "off") root.dataset.sidebar = "off";
  if (store.get("focus", "off") === "on") root.dataset.focus = "on";
  if (store.get("particles", "on") === "off") root.dataset.particles = "off";

  var buttons = {};

  /* ---------------------------------------------------------- 图标 */
  var SVG_OPEN =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" ' +
    'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">';
  var ICONS = {
    sidebar: SVG_OPEN +
      '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M9 4v16"/></svg>',
    focus: SVG_OPEN +
      '<path d="M4 9V5h4M20 9V5h-4M4 15v4h4M20 15v4h-4"/></svg>',
    particles: SVG_OPEN +
      '<path d="M11 3.5l1.55 4.45L17 9.5l-4.45 1.55L11 15.5 9.45 11.05 5 9.5l4.45-1.55z"/>' +
      '<path d="M18 15l.75 2.2 2.25.8-2.25.8L18 21l-.75-2.2-2.25-.8 2.25-.8z"/></svg>'
  };

  function makeButton(action, label, html, extraClass) {
    var b = doc.createElement("button");
    b.type = "button";
    b.className = "book-tool" + (extraClass ? " " + extraClass : "");
    b.dataset.book = action;
    b.setAttribute("aria-label", label);
    b.title = label;
    b.innerHTML = html;
    return b;
  }

  /* ------------------------------------------------ 粒子背景引擎 */
  var particles = (function () {
    var canvas = null;
    var ctx = null;
    var W = 0, H = 0, DPR = 1;
    var dots = [];
    var raf = 0;
    var running = false;
    var colors = null;
    var pointer = { x: -9999, y: -9999, active: false };
    var LINK = 130;
    var MOUSE_LINK = 170;
    var MOUSE_PUSH = 90;

    function parseColor(raw, fallback) {
      if (ctx) {
        try {
          ctx.fillStyle = fallback;
          if (raw) ctx.fillStyle = String(raw).trim();
          var norm = String(ctx.fillStyle);
          var m = /^#([0-9a-f]{6})$/i.exec(norm);
          if (m) {
            var n = parseInt(m[1], 16);
            return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
          }
          m = /^rgba?\(([^)]+)\)$/i.exec(norm);
          if (m) {
            var p = m[1].split(",");
            return [Number(p[0]), Number(p[1]), Number(p[2])];
          }
        } catch (err) { /* fallthrough */ }
      }
      return fallback;
    }

    function readColors() {
      var cs = window.getComputedStyle(doc.body);
      var dark = doc.body.getAttribute("data-md-color-scheme") === "slate";
      colors = {
        dark: dark,
        main: parseColor(cs.getPropertyValue("--md-primary-fg-color"), [63, 81, 181]),
        accent: parseColor(cs.getPropertyValue("--md-accent-fg-color"), [83, 109, 254])
      };
    }

    function rgba(rgb, a) {
      return "rgba(" + rgb[0] + "," + rgb[1] + "," + rgb[2] + "," + a + ")";
    }

    function buildDots() {
      var target = Math.round((W * H) / 20000);
      target = Math.max(24, Math.min(96, target));
      if (W < 768) target = Math.round(target * 0.55);
      var old = dots;
      dots = [];
      for (var i = 0; i < target; i++) {
        var src = old[i];
        if (src) {
          dots.push(src);
        } else {
          dots.push({
            x: Math.random() * W,
            y: Math.random() * H,
            vx: (Math.random() - 0.5) * 0.34,
            vy: (Math.random() - 0.5) * 0.34,
            r: 0.9 + Math.random() * 1.5
          });
        }
      }
      for (var j = 0; j < dots.length; j++) {
        var d = dots[j];
        if (d.x < 0 || d.x > W) d.x = Math.random() * W;
        if (d.y < 0 || d.y > H) d.y = Math.random() * H;
      }
    }

    function resize() {
      if (!canvas) return;
      DPR = Math.min(window.devicePixelRatio || 1, 2);
      W = canvas.clientWidth || doc.documentElement.clientWidth || window.innerWidth;
      H = canvas.clientHeight || window.innerHeight || 800;
      canvas.width = Math.round(W * DPR);
      canvas.height = Math.round(H * DPR);
      ctx.setTransform(DPR, 0, 0, DPR, 0, 0);
      buildDots();
      if (!running) draw();
    }

    function draw() {
      if (!ctx || !W || !H) return;
      if (!colors) readColors();
      ctx.clearRect(0, 0, W, H);
      var main = colors.main;
      var accent = colors.accent;
      var dark = colors.dark;
      var lineAlpha = dark ? 0.2 : 0.13;

      for (var i = 0; i < dots.length; i++) {
        var a = dots[i];
        for (var j = i + 1; j < dots.length; j++) {
          var b = dots[j];
          var dx = a.x - b.x;
          var dy = a.y - b.y;
          var d2 = dx * dx + dy * dy;
          if (d2 > LINK * LINK) continue;
          var la = (1 - Math.sqrt(d2) / LINK) * lineAlpha;
          ctx.strokeStyle = rgba(main, la.toFixed(3));
          ctx.lineWidth = 0.7;
          ctx.beginPath();
          ctx.moveTo(a.x, a.y);
          ctx.lineTo(b.x, b.y);
          ctx.stroke();
        }
        if (pointer.active) {
          var pdx = a.x - pointer.x;
          var pdy = a.y - pointer.y;
          var pd2 = pdx * pdx + pdy * pdy;
          if (pd2 < MOUSE_LINK * MOUSE_LINK) {
            var pa = (1 - Math.sqrt(pd2) / MOUSE_LINK) * (dark ? 0.42 : 0.3);
            ctx.strokeStyle = rgba(accent, pa.toFixed(3));
            ctx.lineWidth = 0.8;
            ctx.beginPath();
            ctx.moveTo(a.x, a.y);
            ctx.lineTo(pointer.x, pointer.y);
            ctx.stroke();
          }
        }
      }

      var dotAlpha = dark ? 0.58 : 0.4;
      ctx.fillStyle = rgba(main, dotAlpha);
      for (var k = 0; k < dots.length; k++) {
        var p = dots[k];
        ctx.beginPath();
        ctx.arc(p.x, p.y, p.r, 0, 6.2831853);
        ctx.fill();
      }
    }

    function step() {
      if (!running) return;
      var push2 = MOUSE_PUSH * MOUSE_PUSH;
      for (var i = 0; i < dots.length; i++) {
        var p = dots[i];
        p.x += p.vx;
        p.y += p.vy;
        if (pointer.active) {
          var dx = p.x - pointer.x;
          var dy = p.y - pointer.y;
          var d2 = dx * dx + dy * dy;
          if (d2 < push2 && d2 > 0.01) {
            var d = Math.sqrt(d2);
            var f = ((MOUSE_PUSH - d) / MOUSE_PUSH) * 0.32;
            p.x += (dx / d) * f;
            p.y += (dy / d) * f;
          }
        }
        if (p.x < -12) p.x = W + 12; else if (p.x > W + 12) p.x = -12;
        if (p.y < -12) p.y = H + 12; else if (p.y > H + 12) p.y = -12;
      }
      draw();
      raf = window.requestAnimationFrame(step);
    }

    function stop() {
      running = false;
      if (raf) {
        window.cancelAnimationFrame(raf);
        raf = 0;
      }
    }

    function start() {
      stop();
      if (!canvas || root.dataset.particles === "off") return;
      if (!W || !H) resize();
      if (reduced()) {
        draw();
        return;
      }
      running = true;
      raf = window.requestAnimationFrame(step);
    }

    function sync() {
      if (root.dataset.particles === "off") {
        stop();
      } else {
        if (!W || !H) resize();
        start();
      }
    }

    var resizeTimer = 0;
    function onResize() {
      window.clearTimeout(resizeTimer);
      resizeTimer = window.setTimeout(function () {
        resize();
        if (root.dataset.particles !== "off" && !running && !reduced()) start();
      }, 140);
    }

    function init() {
      canvas = doc.createElement("canvas");
      canvas.className = "book-particles";
      canvas.setAttribute("aria-hidden", "true");
      doc.body.insertBefore(canvas, doc.body.firstChild);
      ctx = canvas.getContext("2d");
      if (!ctx) return;
      readColors();
      if (root.dataset.particles === "off") return;
      resize();

      window.addEventListener("resize", onResize, { passive: true });
      window.addEventListener("pointermove", function (e) {
        pointer.x = e.clientX;
        pointer.y = e.clientY;
        pointer.active = true;
      }, { passive: true });
      window.addEventListener("pointerout", function (e) {
        if (!e.relatedTarget) pointer.active = false;
      });
      window.addEventListener("blur", function () { pointer.active = false; });

      doc.addEventListener("visibilitychange", function () {
        if (doc.hidden) {
          stop();
        } else if (root.dataset.particles !== "off") {
          start();
        }
      });

      /* 主题切换：读新配色并重绘 */
      if (window.MutationObserver) {
        new MutationObserver(function () {
          readColors();
          if (!running) draw();
        }).observe(doc.body, {
          attributes: true,
          attributeFilter: ["data-md-color-scheme", "data-md-color-primary"]
        });
      }

      if (reduceQuery.addEventListener) {
        reduceQuery.addEventListener("change", function () {
          if (root.dataset.particles !== "off") start();
        });
      }

      if (reduced()) draw();
      else start();
    }

    return { init: init, start: start, stop: stop, sync: sync };
  })();

  /* ------------------------------------------------------ Lightbox */
  var lightbox = (function () {
    var overlay = null;
    var imgEl = null;
    var capEl = null;
    var lastFocus = null;

    function build() {
      overlay = doc.createElement("div");
      overlay.className = "book-lightbox";
      overlay.setAttribute("role", "dialog");
      overlay.setAttribute("aria-modal", "true");
      overlay.setAttribute("aria-label", "图片预览");
      overlay.innerHTML =
        '<button type="button" class="book-lightbox__close" aria-label="关闭预览">×</button>' +
        '<figure class="book-lightbox__figure"><img alt=""><figcaption></figcaption></figure>';
      imgEl = overlay.querySelector("img");
      capEl = overlay.querySelector("figcaption");
      doc.body.appendChild(overlay);
      overlay.addEventListener("click", function (e) {
        if (e.target === overlay || (e.target.closest && e.target.closest(".book-lightbox__close"))) {
          close();
        }
      });
    }

    function open(img) {
      if (!overlay) build();
      lastFocus = doc.activeElement;
      imgEl.src = img.currentSrc || img.src;
      var alt = img.getAttribute("alt") || "";
      imgEl.alt = alt;
      var cap = alt;
      var fig = img.closest ? img.closest("figure") : null;
      if (fig) {
        var fc = fig.querySelector("figcaption");
        if (fc && fc.textContent.trim()) cap = fc.textContent.trim();
      }
      capEl.textContent = cap;
      capEl.hidden = !cap;
      overlay.classList.add("is-open");
      doc.body.classList.add("book-lightbox-open");
      var closeBtn = overlay.querySelector(".book-lightbox__close");
      if (closeBtn) closeBtn.focus();
    }

    function close() {
      if (!overlay || !overlay.classList.contains("is-open")) return;
      overlay.classList.remove("is-open");
      doc.body.classList.remove("book-lightbox-open");
      if (lastFocus && lastFocus.focus) {
        try { lastFocus.focus({ preventScroll: true }); } catch (err) { /* ignore */ }
      }
    }

    function mark(img) {
      if (!img || (img.closest && img.closest(".book-lightbox"))) return;
      var w = img.naturalWidth || 0;
      var h = img.naturalHeight || 0;
      if (w >= 240 && h >= 120) img.classList.add("book-zoomable");
    }

    function scan() {
      var imgs = doc.querySelectorAll(".md-content .md-typeset img");
      for (var i = 0; i < imgs.length; i++) {
        var img = imgs[i];
        if (img.complete) {
          mark(img);
        } else {
          img.addEventListener("load", function (e) { mark(e.currentTarget); });
        }
      }
    }

    function bindClick() {
      doc.addEventListener("click", function (e) {
        if (!e.target || !e.target.closest) return;
        var img = e.target.closest("img.book-zoomable");
        if (!img || img.closest(".book-lightbox")) return;
        if (e.ctrlKey || e.metaKey || e.shiftKey || e.altKey || e.button !== 0) return;
        if (img.closest("a[href]")) return;  /* 被链接包裹的图片保留原跳转 */
        e.preventDefault();
        open(img);
      });
    }

    function init() {
      bindClick();
      scan();
    }

    return { init: init, open: open, close: close };
  })();

  /* -------------------------------------------------- 顶部进度条 */
  function initProgress() {
    var bar = doc.createElement("div");
    bar.className = "book-progress";
    bar.setAttribute("aria-hidden", "true");
    bar.innerHTML = "<span></span>";
    doc.body.appendChild(bar);

    var ticking = false;
    function update() {
      ticking = false;
      var el = doc.documentElement;
      var max = el.scrollHeight - window.innerHeight;
      var p = max > 0 ? Math.min(1, Math.max(0, window.scrollY / max)) : 0;
      bar.style.setProperty("--book-progress", p.toFixed(4));
    }
    function request() {
      if (ticking) return;
      ticking = true;
      window.requestAnimationFrame(update);
    }
    window.addEventListener("scroll", request, { passive: true });
    window.addEventListener("resize", request, { passive: true });
    update();
  }

  /* ------------------------------------------ 工具条与界面状态 */
  function setSidebar(on) {
    root.dataset.sidebar = on ? "on" : "off";
    store.set("sidebar", on ? "on" : "off");
    syncButtons();
  }

  function toggleSidebar() {
    setSidebar(root.dataset.sidebar === "off");
  }

  function setFocus(on) {
    root.dataset.focus = on ? "on" : "off";
    store.set("focus", on ? "on" : "off");
    syncButtons();
  }

  function toggleFocus() {
    setFocus(root.dataset.focus !== "on");
  }

  function setFont(next) {
    fontScale = Math.round(clamp(next, FONT_MIN, FONT_MAX) * 100) / 100;
    root.style.setProperty("--book-font-scale", fontScale.toFixed(2));
    store.set("fontScale", fontScale);
    syncButtons();
  }

  function toggleParticles() {
    var off = root.dataset.particles === "off";
    root.dataset.particles = off ? "on" : "off";
    store.set("particles", off ? "on" : "off");
    particles.sync();
    syncButtons();
  }

  function syncButtons() {
    if (!buttons.sidebar) return;
    buttons.sidebar.setAttribute("aria-pressed", String(root.dataset.sidebar !== "off"));
    buttons.focus.setAttribute("aria-pressed", String(root.dataset.focus === "on"));
    buttons.particles.setAttribute("aria-pressed", String(root.dataset.particles !== "off"));
    var pct = Math.round(fontScale * 100);
    buttons.minus.title = "缩小正文字号（当前 " + pct + "%）";
    buttons.plus.title = "放大正文字号（当前 " + pct + "%）";
  }

  function mountTools() {
    var inner = doc.querySelector(".md-header__inner");
    if (!inner || inner.querySelector(".book-tools")) return;

    var tools = doc.createElement("div");
    tools.className = "book-tools";
    tools.setAttribute("role", "toolbar");
    tools.setAttribute("aria-label", "阅读工具");

    buttons.sidebar = makeButton("sidebar", "折叠 / 展开侧边栏（快捷键 [）", ICONS.sidebar);
    buttons.focus = makeButton("focus", "专注模式：隐藏两侧栏（快捷键 F）", ICONS.focus);
    buttons.minus = makeButton("font-minus", "缩小正文字号", "A−", "book-tool--text");
    buttons.plus = makeButton("font-plus", "放大正文字号", "A+", "book-tool--text");
    buttons.particles = makeButton("particles", "开关动态粒子背景", ICONS.particles);

    tools.appendChild(buttons.sidebar);
    tools.appendChild(buttons.focus);
    tools.appendChild(buttons.minus);
    tools.appendChild(buttons.plus);
    tools.appendChild(buttons.particles);

    buttons.sidebar.addEventListener("click", toggleSidebar);
    buttons.focus.addEventListener("click", toggleFocus);
    buttons.minus.addEventListener("click", function () { setFont(fontScale - FONT_STEP); });
    buttons.plus.addEventListener("click", function () { setFont(fontScale + FONT_STEP); });
    buttons.particles.addEventListener("click", toggleParticles);

    var anchor = inner.querySelector(".md-header__source");
    if (anchor) inner.insertBefore(tools, anchor);
    else inner.appendChild(tools);

    syncButtons();
  }

  /* -------------------------------------------------- 继续阅读 */
  function initResume() {
    if (!doc.querySelector(".md-content .md-typeset")) return;
    var path = location.pathname;
    if (path === "/" || path === "/index.html") return;  /* 首页不记阅读位置 */
    var key = "pos:" + path;
    var saved = Number(store.get(key, 0)) || 0;
    var note = null;
    var maxAtLoad = doc.documentElement.scrollHeight - window.innerHeight;
    /* 浏览器自动恢复滚动位置时不再弹提示 */
    var restored = Math.abs(window.scrollY - saved) < 240;

    function hide(keepStored) {
      if (note && note.parentNode) note.parentNode.removeChild(note);
      note = null;
      if (!keepStored) store.del(key);
    }

    if (saved > 600 && maxAtLoad > 1400 && saved < maxAtLoad - 300 && !restored) {
      var pct = Math.round((saved / maxAtLoad) * 100);
      note = doc.createElement("div");
      note.className = "book-resume";
      note.setAttribute("role", "status");
      note.innerHTML =
        '<span class="book-resume__text">上次读到 ' + pct + '%</span>' +
        '<button type="button" class="book-resume__go">继续阅读</button>' +
        '<button type="button" class="book-resume__close" aria-label="忽略">×</button>';
      doc.body.appendChild(note);

      note.querySelector(".book-resume__go").addEventListener("click", function () {
        window.scrollTo({
          top: saved,
          behavior: reduced() ? "auto" : "smooth"
        });
        hide(true);
      });
      note.querySelector(".book-resume__close").addEventListener("click", function () {
        hide(false);
      });
    }

    var timer = 0;
    window.addEventListener("scroll", function () {
      if (note && window.scrollY > 90) hide(true);
      window.clearTimeout(timer);
      timer = window.setTimeout(function () {
        var el = doc.documentElement;
        var max = el.scrollHeight - window.innerHeight;
        var y = window.scrollY;
        if (max > 1200 && y > 520 && y < max - 420) {
          store.set(key, Math.round(y));
        } else if (y >= max - 420 || y <= 60) {
          store.del(key);
        }
      }, 260);
    }, { passive: true });
  }

  /* ------------------------------------------------------ 快捷键 */
  function initHotkeys() {
    doc.addEventListener("keydown", function (e) {
      if (e.defaultPrevented || e.ctrlKey || e.metaKey || e.altKey) return;
      var t = e.target || {};
      var tag = String(t.tagName || "").toLowerCase();
      if (tag === "input" || tag === "textarea" || tag === "select" || t.isContentEditable) return;

      if (e.key === "Escape") {
        lightbox.close();
      } else if (e.key === "[") {
        toggleSidebar();
      } else if (e.key === "f" || e.key === "F") {
        toggleFocus();
      }
    });
  }

  /* ---------------------------------------------------------- 启动 */
  function init() {
    mountTools();
    initProgress();
    particles.init();
    lightbox.init();
    initResume();
    initHotkeys();
  }

  if (doc.readyState === "loading") {
    doc.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
})();
