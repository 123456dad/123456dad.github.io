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
    var dust = [];
    var sparks = [];
    var rings = [];
    var raf = 0;
    var running = false;
    var colors = null;
    var sprites = null;
    var pointer = { x: -9999, y: -9999, active: false };
    var par = { x: 0, y: 0 };
    var time = 0;
    var lastFrame = 0;
    var LINK = 158;
    var MOUSE_LINK = 215;
    var MOUSE_PUSH = 105;
    var BUCKETS = 6;
    var LINK_SEGS = [];
    var ACCENT_SEGS = [];
    for (var mb = 0; mb < BUCKETS; mb++) {
      LINK_SEGS.push([]);
      ACCENT_SEGS.push([]);
    }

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

    function rgba(rgb, a) {
      return "rgba(" + rgb[0] + "," + rgb[1] + "," + rgb[2] + "," + a + ")";
    }

    /* 预渲染发光精灵：核心亮、外圈柔和衰减，避免逐帧 shadowBlur */
    function makeSprite(rgb) {
      var c = doc.createElement("canvas");
      c.width = 64;
      c.height = 64;
      var g = c.getContext("2d");
      if (!g) return c;
      var grd = g.createRadialGradient(32, 32, 0, 32, 32, 32);
      grd.addColorStop(0, rgba(rgb, 1));
      grd.addColorStop(0.18, rgba(rgb, 0.92));
      grd.addColorStop(0.42, rgba(rgb, 0.34));
      grd.addColorStop(0.72, rgba(rgb, 0.09));
      grd.addColorStop(1, rgba(rgb, 0));
      g.fillStyle = grd;
      g.fillRect(0, 0, 64, 64);
      return c;
    }

    function readColors() {
      var cs = window.getComputedStyle(doc.body);
      var dark = doc.body.getAttribute("data-md-color-scheme") === "slate";
      colors = {
        dark: dark,
        main: parseColor(cs.getPropertyValue("--md-primary-fg-color"), [63, 81, 181]),
        accent: parseColor(cs.getPropertyValue("--md-accent-fg-color"), [83, 109, 254])
      };
      sprites = { main: makeSprite(colors.main), accent: makeSprite(colors.accent) };
    }

    function seedDot(src, kind) {
      var isDust = kind === "dust";
      var depth = isDust ? 0.3 + Math.random() * 0.55 : 0.45 + Math.random() * 0.8;
      var speed = isDust ? 0.17 : 0.46;
      return {
        x: src ? src.x : Math.random() * W,
        y: src ? src.y : Math.random() * H,
        vx: (Math.random() - 0.5) * speed * depth,
        vy: (Math.random() - 0.5) * speed * depth,
        r: isDust ? 0.45 + Math.random() * 0.75 : 0.9 + Math.random() * 1.45,
        depth: depth,
        accent: Math.random() < (isDust ? 0.3 : 0.18),
        phase: src && src.phase !== undefined ? src.phase : Math.random() * 6.2831853,
        twinkle: isDust ? 0.5 + Math.random() * 2.2 : 0.7 + Math.random() * 1.7,
        sx: 0,
        sy: 0
      };
    }

    function build() {
      var mainTarget = Math.round((W * H) / 8200);
      mainTarget = clamp(mainTarget, 64, 230);
      if (W < 768) mainTarget = Math.round(mainTarget * 0.62);
      var dustTarget = Math.round(mainTarget * 0.85);
      var oldDots = dots, oldDust = dust;
      dots = [];
      dust = [];
      var i, src;
      for (i = 0; i < mainTarget; i++) {
        src = oldDots[i];
        if (src) {
          src.x = clamp(src.x, -10, W + 10);
          src.y = clamp(src.y, -10, H + 10);
        }
        dots.push(seedDot(src, "main"));
      }
      for (i = 0; i < dustTarget; i++) {
        src = oldDust[i];
        if (src) {
          src.x = clamp(src.x, -10, W + 10);
          src.y = clamp(src.y, -10, H + 10);
        }
        dust.push(seedDot(src, "dust"));
      }
    }

    function resize() {
      if (!canvas) return;
      W = canvas.clientWidth || doc.documentElement.clientWidth || window.innerWidth;
      H = canvas.clientHeight || window.innerHeight || 800;
      DPR = Math.min(window.devicePixelRatio || 1, W < 768 ? 1.5 : 2);
      canvas.width = Math.round(W * DPR);
      canvas.height = Math.round(H * DPR);
      ctx.setTransform(DPR, 0, 0, DPR, 0, 0);
      build();
      if (!running) draw();
    }

    function strokeSegs(segs, rgb, alphaBase, width) {
      for (var b = 0; b < BUCKETS; b++) {
        var seg = segs[b];
        if (!seg.length) continue;
        var t = (b + 1) / BUCKETS;
        var a = alphaBase * Math.pow(t, 1.45);
        ctx.strokeStyle = rgba(rgb, a.toFixed(3));
        ctx.lineWidth = width;
        ctx.beginPath();
        for (var k = 0; k < seg.length; k += 4) {
          ctx.moveTo(seg[k], seg[k + 1]);
          ctx.lineTo(seg[k + 2], seg[k + 3]);
        }
        ctx.stroke();
      }
    }

    function draw() {
      if (!ctx || !W || !H || !sprites) return;
      if (!colors) readColors();
      ctx.globalCompositeOperation = "source-over";
      ctx.globalAlpha = 1;
      ctx.clearRect(0, 0, W, H);
      var main = colors.main;
      var accent = colors.accent;
      var dark = colors.dark;
      var i, j, p, dx, dy, d2, f, bucket;

      for (i = 0; i < dots.length; i++) {
        p = dots[i];
        p.sx = p.x - par.x * p.depth;
        p.sy = p.y - par.y * p.depth;
      }
      for (i = 0; i < dust.length; i++) {
        p = dust[i];
        p.sx = p.x - par.x * p.depth;
        p.sy = p.y - par.y * p.depth;
      }

      for (var b = 0; b < BUCKETS; b++) {
        LINK_SEGS[b].length = 0;
        ACCENT_SEGS[b].length = 0;
      }

      var link2 = LINK * LINK;
      var dn = dots.length;
      for (i = 0; i < dn; i++) {
        var A = dots[i];
        for (j = i + 1; j < dn; j++) {
          var B = dots[j];
          dx = A.sx - B.sx;
          dy = A.sy - B.sy;
          d2 = dx * dx + dy * dy;
          if (d2 > link2) continue;
          f = 1 - Math.sqrt(d2) / LINK;
          bucket = Math.min(BUCKETS - 1, (f * BUCKETS) | 0);
          var ls = LINK_SEGS[bucket];
          ls.push(A.sx, A.sy, B.sx, B.sy);
        }
      }

      if (pointer.active) {
        var ml2 = MOUSE_LINK * MOUSE_LINK;
        for (i = 0; i < dn; i++) {
          p = dots[i];
          dx = p.sx - pointer.x;
          dy = p.sy - pointer.y;
          d2 = dx * dx + dy * dy;
          if (d2 > ml2) continue;
          f = 1 - Math.sqrt(d2) / MOUSE_LINK;
          bucket = Math.min(BUCKETS - 1, (f * BUCKETS) | 0);
          ACCENT_SEGS[bucket].push(p.sx, p.sy, pointer.x, pointer.y);
        }
        var dustLink2 = 150 * 150;
        for (i = 0; i < dust.length; i++) {
          p = dust[i];
          dx = p.sx - pointer.x;
          dy = p.sy - pointer.y;
          d2 = dx * dx + dy * dy;
          if (d2 > dustLink2) continue;
          f = (1 - Math.sqrt(d2) / 150) * 0.5;
          bucket = Math.min(BUCKETS - 1, (f * BUCKETS) | 0);
          ACCENT_SEGS[bucket].push(p.sx, p.sy, pointer.x, pointer.y);
        }
      }

      if (dark) ctx.globalCompositeOperation = "lighter";

      if (pointer.active) {
        var haloR = 170;
        var hg = ctx.createRadialGradient(pointer.x, pointer.y, 0, pointer.x, pointer.y, haloR);
        hg.addColorStop(0, rgba(accent, dark ? 0.17 : 0.1));
        hg.addColorStop(0.45, rgba(accent, dark ? 0.06 : 0.04));
        hg.addColorStop(1, rgba(accent, 0));
        ctx.fillStyle = hg;
        ctx.fillRect(pointer.x - haloR, pointer.y - haloR, haloR * 2, haloR * 2);
      }

      strokeSegs(LINK_SEGS, main, dark ? 0.3 : 0.15, dark ? 0.75 : 0.65);
      strokeSegs(ACCENT_SEGS, accent, dark ? 0.48 : 0.32, 0.85);

      for (i = 0; i < rings.length; i++) {
        var ring = rings[i];
        if (ring.life <= 0) continue;
        ctx.strokeStyle = rgba(accent, (ring.life * 0.4).toFixed(3));
        ctx.lineWidth = 1.1;
        ctx.beginPath();
        ctx.arc(ring.x, ring.y, ring.r, 0, 6.2831853);
        ctx.stroke();
      }

      var dustBase = dark ? 0.55 : 0.38;
      for (i = 0; i < dust.length; i++) {
        p = dust[i];
        var da = dustBase * (0.55 + 0.45 * Math.sin(time * p.twinkle + p.phase));
        if (da <= 0.02) continue;
        var ds = p.r * 6.4;
        ctx.globalAlpha = da;
        ctx.drawImage(p.accent ? sprites.accent : sprites.main, p.sx - ds / 2, p.sy - ds / 2, ds, ds);
      }

      var dotBase = dark ? 0.84 : 0.58;
      for (i = 0; i < dn; i++) {
        p = dots[i];
        var ta = dotBase * (0.62 + 0.38 * Math.sin(time * p.twinkle + p.phase));
        var sz = p.r * 7.4;
        ctx.globalAlpha = Math.max(0.12, ta);
        ctx.drawImage(p.accent ? sprites.accent : sprites.main, p.sx - sz / 2, p.sy - sz / 2, sz, sz);
      }

      for (i = 0; i < sparks.length; i++) {
        var sp = sparks[i];
        if (sp.life <= 0) continue;
        var ss = sp.r * 7;
        ctx.globalAlpha = Math.min(1, sp.life * 1.2);
        ctx.drawImage(sp.accent ? sprites.accent : sprites.main, sp.x - ss / 2, sp.y - ss / 2, ss, ss);
      }

      ctx.globalAlpha = 1;
      ctx.globalCompositeOperation = "source-over";
    }

    function updateParticles(list, dt) {
      var push2 = MOUSE_PUSH * MOUSE_PUSH;
      for (var i = 0; i < list.length; i++) {
        var p = list[i];
        p.x += p.vx * dt;
        p.y += p.vy * dt;
        if (pointer.active) {
          var dx = p.x - pointer.x;
          var dy = p.y - pointer.y;
          var d2 = dx * dx + dy * dy;
          if (d2 < push2 && d2 > 0.01) {
            var d = Math.sqrt(d2);
            var f = ((MOUSE_PUSH - d) / MOUSE_PUSH) * 0.4 * dt;
            p.x += (dx / d) * f;
            p.y += (dy / d) * f;
          }
        }
        if (p.x < -14) p.x = W + 14; else if (p.x > W + 14) p.x = -14;
        if (p.y < -14) p.y = H + 14; else if (p.y > H + 14) p.y = -14;
      }
    }

    function step(now) {
      if (!running) return;
      var dt = lastFrame ? Math.min(2.6, (now - lastFrame) / 16.667) : 1;
      lastFrame = now;
      time = now / 1000;
      updateParticles(dots, dt);
      updateParticles(dust, dt);

      var tx = 0, ty = 0;
      if (pointer.active) {
        tx = clamp((pointer.x - W / 2) / (W / 2 || 1), -1, 1) * 13;
        ty = clamp((pointer.y - H / 2) / (H / 2 || 1), -1, 1) * 9;
      }
      var ease = Math.min(1, 0.07 * dt);
      par.x += (tx - par.x) * ease;
      par.y += (ty - par.y) * ease;

      for (var i = sparks.length - 1; i >= 0; i--) {
        var sp = sparks[i];
        sp.x += sp.vx * dt;
        sp.y += sp.vy * dt;
        sp.vx *= Math.pow(0.955, dt);
        sp.vy = sp.vy * Math.pow(0.955, dt) + 0.012 * dt;
        sp.life -= sp.decay * dt;
        if (sp.life <= 0) sparks.splice(i, 1);
      }
      for (i = rings.length - 1; i >= 0; i--) {
        var rg = rings[i];
        rg.r += (rg.max - rg.r) * 0.16 * dt;
        rg.life -= 0.032 * dt;
        if (rg.life <= 0) rings.splice(i, 1);
      }

      draw();
      raf = window.requestAnimationFrame(step);
    }

    function burst(x, y) {
      if (reduced() || root.dataset.particles === "off") return;
      var n = 14 + Math.floor(Math.random() * 8);
      if (sparks.length > 70) n = Math.min(n, 6);
      for (var i = 0; i < n; i++) {
        var ang = Math.random() * 6.2831853;
        var spd = 0.45 + Math.random() * 2.5;
        sparks.push({
          x: x, y: y,
          vx: Math.cos(ang) * spd,
          vy: Math.sin(ang) * spd,
          r: 0.8 + Math.random() * 1.5,
          life: 1,
          decay: 0.018 + Math.random() * 0.022,
          accent: Math.random() < 0.65
        });
      }
      if (sparks.length > 140) sparks.splice(0, sparks.length - 140);
      rings.push({ x: x, y: y, r: 5, max: 56 + Math.random() * 34, life: 1 });
      if (rings.length > 5) rings.shift();
      if (!running && !reduced()) start();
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
      time = window.performance && performance.now ? window.performance.now() / 1000 : 0;
      if (reduced()) {
        draw();
        return;
      }
      running = true;
      lastFrame = 0;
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

      doc.addEventListener("pointerdown", function (e) {
        if (e.button !== undefined && e.button !== 0) return;
        if (e.pointerType === "touch") return;
        var t = e.target;
        if (t && t.closest && t.closest(
          "a, button, input, textarea, select, summary, label, .book-lightbox, .md-nav, .md-search, .md-header"
        )) return;
        pointer.x = e.clientX;
        pointer.y = e.clientY;
        pointer.active = true;
        burst(e.clientX, e.clientY);
      }, { passive: true });

      doc.addEventListener("visibilitychange", function () {
        if (doc.hidden) {
          stop();
        } else if (root.dataset.particles !== "off") {
          start();
        }
      });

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
