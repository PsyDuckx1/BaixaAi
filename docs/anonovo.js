(() => {
  const STORAGE_KEY = "baixaai-anonovo-effects";
  const SEASON_VALUE = "anonovo";
  const TARGET_YEAR = 2027;
  const TARGET_MS = new Date(`${TARGET_YEAR}-01-01T00:00:00`).getTime();
  const SVG_NS = "http://www.w3.org/2000/svg";

  const root = document.documentElement;
  const colorMeta = document.querySelector('meta[name="color-scheme"]');
  const reducedMotionQuery = window.matchMedia("(prefers-reduced-motion: reduce)");
  const darkSchemeQuery = window.matchMedia("(prefers-color-scheme: dark)");

  function getParams() {
    try {
      return new URLSearchParams(window.location.search);
    } catch (_) {
      return new URLSearchParams();
    }
  }

  const params = getParams();
  const forceCelebrate = params.get("celebrate") === "1" || params.get("virada") === "1";

  function readPreference() {
    try {
      const val = localStorage.getItem(STORAGE_KEY);
      if (val === "on" || val === "off") return val;
    } catch (_) {}
    return null;
  }

  function savePreference(val) {
    try {
      localStorage.setItem(STORAGE_KEY, val);
    } catch (_) {}
  }

  function isDarkScheme() {
    const content = colorMeta?.getAttribute("content");
    if (content === "dark") return true;
    if (content === "light") return false;
    return darkSchemeQuery.matches;
  }

  function isSeasonActive() {
    return root.getAttribute("data-season") === SEASON_VALUE;
  }

  function setSeasonActive(active) {
    if (active) {
      root.setAttribute("data-season", SEASON_VALUE);
    } else {
      root.removeAttribute("data-season");
    }
  }

  // Referências DOM
  const toggleButtons = Array.from(document.querySelectorAll("[data-ny-toggle]"));
  const fireButtons = Array.from(document.querySelectorAll("[data-ny-fire]"));
  const compareLeft = document.querySelector(".compare-badge.is-left");
  const compareRight = document.querySelector(".compare-badge.is-right");
  const compareRange = document.getElementById("theme-compare-range");
  const urlCleanEl = document.querySelector("#link-cleaner .url-clean");
  const urlJunkEl = document.querySelector("#link-cleaner .url-junk");
  const toastEl = document.getElementById("site-toast");
  const floatingPill = document.querySelector(".floating-pill");
  const pillFxEl = document.getElementById("ny-pill-fx");
  const countdownEl = document.getElementById("ny-countdown");
  const cdDays = document.getElementById("ny-days");
  const cdHours = document.getElementById("ny-hours");
  const cdMins = document.getElementById("ny-mins");
  const cdSecs = document.getElementById("ny-secs");

  const defaults = {
    compareLeft: compareLeft?.textContent ?? "Claro",
    compareRight: compareRight?.textContent ?? "Midnight",
    compareAria:
      compareRange?.getAttribute("aria-label") ??
      "Arraste para comparar Modo Claro e Midnight Purple",
    urlClean: urlCleanEl?.textContent ?? "instagram.com/reel/C9xK2",
    urlJunk: urlJunkEl?.textContent ?? "?igsh=MzRlODBi&utm_source=ig",
  };

  // =========================================================================
  // 1. Canvas de Fogos de Artifício + Poeira Estelar Champagne
  // =========================================================================
  let canvas = null;
  let ctx = null;
  let rockets = [];
  let sparks = [];
  let motes = [];
  let rafId = null;
  let lastFrame = 0;
  let autoLaunchTimer = 0;
  let celebratedMidnight = false;
  let lastCanvasW = 0;
  let lastCanvasH = 0;
  let lastCanvasDpr = 0;
  const pendingTimers = new Set();

  function scheduleTimeout(fn, delay) {
    const id = setTimeout(() => {
      pendingTimers.delete(id);
      fn();
    }, delay);
    pendingTimers.add(id);
    return id;
  }

  function clearPendingTimers() {
    for (const id of pendingTimers) clearTimeout(id);
    pendingTimers.clear();
  }

  function maxSparksLimit() {
    return window.innerWidth < 640 ? 180 : 280;
  }

  const DARK_PALETTES = [
    ["#FFE7A3", "#F7D06B", "#FFFFFF"], // Ouro champagne
    ["#F7D06B", "#9D85FF", "#FFF7DA"], // Ouro + Roxo BaixaAí
    ["#2EE6D6", "#FFE7A3", "#FFFFFF"], // Turquesa + Champagne
    ["#C6B8FF", "#8A6EFF", "#2EE6D6"], // Violeta elétrico + Ciano
    ["#FFB86B", "#FFE7A3", "#F7D06B"], // Âmbar dourado (Willow)
  ];

  const LIGHT_PALETTES = [
    ["#8F5E00", "#B87D0A", "#5C3A00"], // Ouro bronze champagne (alto contraste no branco)
    ["#5B38D6", "#B87D0A", "#3B1E9E"], // Violeta BaixaAí + Ouro bronze
    ["#08746A", "#B87D0A", "#05544D"], // Turquesa petróleo + Ouro bronze
    ["#6D44E8", "#08746A", "#9E6B00"], // Trio BaixaAí Réveillon para fundo claro
    ["#4A2E7A", "#C48A08", "#0D9488"], // Ameixa midnight + Dourado + Turquesa
  ];

  function pick(arr) {
    return arr[Math.floor(Math.random() * arr.length)];
  }

  function ensureCanvas() {
    if (canvas) return;
    canvas = document.createElement("canvas");
    canvas.className = "ny-canvas";
    canvas.setAttribute("aria-hidden", "true");
    document.body.appendChild(canvas);
    ctx = canvas.getContext("2d");
  }

  function createMote(w, h, randomY) {
    const r = 0.9 + Math.random() * 1.9;
    return {
      x: Math.random() * w,
      y: randomY ? Math.random() * h : h + 10,
      r,
      vy: -(12 + Math.random() * 18),
      vx: (Math.random() - 0.5) * 10,
      phase: Math.random() * Math.PI * 2,
      alpha: 0.22 + Math.random() * 0.42,
      tint: Math.random(),
      star: Math.random() > 0.72,
    };
  }

  function resizeCanvas(force = false) {
    if (!canvas || !ctx) return;
    const w = Math.max(1, window.innerWidth);
    const h = Math.max(1, window.innerHeight);
    const dpr = Math.min(window.devicePixelRatio || 1, 1.25);

    // CRITICAL: never reallocate the full-screen GPU backing buffer unless size/DPR actually changed
    if (!force && w === lastCanvasW && h === lastCanvasH && dpr === lastCanvasDpr) {
      return;
    }

    lastCanvasW = w;
    lastCanvasH = h;
    lastCanvasDpr = dpr;
    canvas.width = Math.round(w * dpr);
    canvas.height = Math.round(h * dpr);
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

    const targetMotes = w < 640 ? 20 : w < 1100 ? 30 : 40;
    if (motes.length === 0) {
      motes = Array.from({ length: targetMotes }, () => createMote(w, h, true));
    } else if (motes.length < targetMotes) {
      while (motes.length < targetMotes) motes.push(createMote(w, h, true));
    } else {
      motes.length = targetMotes;
    }
  }

  function clearCanvas() {
    if (!canvas || !ctx) return;
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, canvas.width, canvas.height);
    if (lastCanvasDpr > 0) ctx.setTransform(lastCanvasDpr, 0, 0, lastCanvasDpr, 0, 0);
  }

  function stopCanvas() {
    clearPendingTimers();
    if (rafId !== null) {
      cancelAnimationFrame(rafId);
      rafId = null;
    }
    lastFrame = 0;
    rockets.length = 0;
    sparks.length = 0;
    clearCanvas();
  }

  function drawFourPointStar(x, y, outerR, color, alpha) {
    const innerR = outerR * 0.34;
    ctx.globalAlpha = alpha;
    ctx.fillStyle = color;
    ctx.beginPath();
    ctx.moveTo(x, y - outerR);
    ctx.lineTo(x + innerR, y - innerR);
    ctx.lineTo(x + outerR, y);
    ctx.lineTo(x + innerR, y + innerR);
    ctx.lineTo(x, y + outerR);
    ctx.lineTo(x - innerR, y + innerR);
    ctx.lineTo(x - outerR, y);
    ctx.lineTo(x - innerR, y - innerR);
    ctx.closePath();
    ctx.fill();
  }

  function explode(x, y, styleOverride = null) {
    const dark = isDarkScheme();
    const palette = pick(dark ? DARK_PALETTES : LIGHT_PALETTES);
    const style = styleOverride || pick(["chrysanthemum", "willow", "double", "starburst"]);
    const baseCap = window.innerWidth < 640 ? 0.68 : 1;

    if (sparks.length > maxSparksLimit()) return;

    if (style === "double") {
      // Anel externo + núcleo champagne
      const outerCount = Math.round(34 * baseCap);
      const innerCount = Math.round(18 * baseCap);
      const cOuter = palette[1];
      const cInner = palette[0];
      for (let i = 0; i < outerCount; i++) {
        const angle = (Math.PI * 2 * i) / outerCount + (Math.random() - 0.5) * 0.06;
        const speed = 155 + Math.random() * 24;
        sparks.push({
          x,
          y,
          px: x,
          py: y,
          vx: Math.cos(angle) * speed,
          vy: Math.sin(angle) * speed,
          color: cOuter,
          size: 1.8 + Math.random() * 1.1,
          life: 0,
          maxLife: 1.15 + Math.random() * 0.35,
          drag: 0.962,
          gravity: 54,
          twinkle: false,
          star: false,
        });
      }
      for (let i = 0; i < innerCount; i++) {
        const angle = (Math.PI * 2 * i) / innerCount + Math.random() * 0.08;
        const speed = 78 + Math.random() * 26;
        sparks.push({
          x,
          y,
          px: x,
          py: y,
          vx: Math.cos(angle) * speed,
          vy: Math.sin(angle) * speed,
          color: cInner,
          size: 1.9 + Math.random() * 1.1,
          life: 0,
          maxLife: 0.95 + Math.random() * 0.3,
          drag: 0.955,
          gravity: 48,
          twinkle: true,
          star: i % 3 === 0,
        });
      }
      return;
    }

    if (style === "willow") {
      // Chuva de ouro caindo lentamente
      const count = Math.round(42 * baseCap);
      const gold = dark ? "#F7D06B" : "#9E6B00";
      const soft = dark ? "#FFE7A3" : "#6B4300";
      for (let i = 0; i < count; i++) {
        const angle = Math.random() * Math.PI * 2;
        const speed = 55 + Math.random() * 125;
        sparks.push({
          x,
          y,
          px: x,
          py: y,
          vx: Math.cos(angle) * speed,
          vy: Math.sin(angle) * speed - 18,
          color: i % 3 === 0 ? soft : gold,
          size: 1.5 + Math.random() * 1.0,
          life: 0,
          maxLife: 1.55 + Math.random() * 0.65,
          drag: 0.968,
          gravity: 78,
          twinkle: true,
          star: false,
        });
      }
      return;
    }

    if (style === "starburst") {
      const count = Math.round(28 * baseCap);
      for (let i = 0; i < count; i++) {
        const angle = (Math.PI * 2 * i) / count + (Math.random() - 0.5) * 0.2;
        const speed = 80 + Math.random() * 130;
        sparks.push({
          x,
          y,
          px: x,
          py: y,
          vx: Math.cos(angle) * speed,
          vy: Math.sin(angle) * speed,
          color: pick(palette),
          size: 2.2 + Math.random() * 1.8,
          life: 0,
          maxLife: 1.15 + Math.random() * 0.45,
          drag: 0.955,
          gravity: 46,
          twinkle: true,
          star: true,
        });
      }
      return;
    }

    // Chrysanthemum clássico
    const count = Math.round(44 * baseCap);
    for (let i = 0; i < count; i++) {
      const angle = (Math.PI * 2 * i) / count + (Math.random() - 0.5) * 0.14;
      const speed = 90 + Math.random() * 115;
      sparks.push({
        x,
        y,
        px: x,
        py: y,
        vx: Math.cos(angle) * speed,
        vy: Math.sin(angle) * speed,
        color: pick(palette),
        size: 1.7 + Math.random() * 1.1,
        life: 0,
        maxLife: 1.05 + Math.random() * 0.42,
        drag: 0.958,
        gravity: 58,
        twinkle: Math.random() > 0.65,
        star: false,
      });
    }
  }

  function launchRocket(targetX, targetY, instant = false) {
    if (!isSeasonActive() || reducedMotionQuery.matches) return;
    ensureCanvas();
    if (lastCanvasW === 0) resizeCanvas();

    // Prevent runaway rocket buildup after long sessions or rapid clicks
    if (rockets.length > 10) return;

    const w = lastCanvasW || window.innerWidth;
    const h = lastCanvasH || window.innerHeight;
    const tx = targetX ?? w * (0.12 + Math.random() * 0.76);
    const ty = targetY ?? h * (0.13 + Math.random() * 0.34);

    if (instant) {
      explode(tx, ty);
      startLoop();
      return;
    }

    const startX = tx + (Math.random() - 0.5) * 90;
    const startY = h + 12;
    const travelTime = 0.62 + Math.random() * 0.24;
    const dark = isDarkScheme();
    const lightRocketColors = ["#8F5E00", "#5B38D6", "#08746A", "#A86C00"];
    const darkRocketColors = ["#FFE7A3", "#F7D06B", "#2EE6D6", "#C6B8FF"];

    rockets.push({
      x: startX,
      y: startY,
      trailX: [startX],
      trailY: [startY],
      vx: (tx - startX) / travelTime,
      vy: (ty - startY) / travelTime,
      t: 0,
      dur: travelTime,
      color: pick(dark ? darkRocketColors : lightRocketColors),
      sparkTimer: 0,
    });
    startLoop();
  }

  function launchSalvo(count = 4) {
    if (!isSeasonActive() || reducedMotionQuery.matches) return;
    const w = window.innerWidth;
    const h = window.innerHeight;
    for (let i = 0; i < count; i++) {
      scheduleTimeout(() => {
        if (!isSeasonActive() || reducedMotionQuery.matches || document.hidden) return;
        const slot = (i + 0.5) / count;
        const tx = w * (0.1 + slot * 0.8 + (Math.random() - 0.5) * 0.08);
        const ty = h * (0.14 + Math.random() * 0.28);
        launchRocket(tx, ty, false);
      }, i * 190);
    }
  }

  function startLoop() {
    if (!document.hidden && rafId === null && isSeasonActive() && !reducedMotionQuery.matches) {
      lastFrame = 0;
      rafId = requestAnimationFrame(render);
    }
  }

  function render(now) {
    rafId = null;
    if (!isSeasonActive() || reducedMotionQuery.matches || document.hidden) {
      clearCanvas();
      return;
    }
    if (!canvas || !ctx) return;

    // Skip heavy canvas draw during circular theme transition for locked 60/120fps
    if (root.classList.contains("is-theme-switching")) {
      lastFrame = now;
      rafId = requestAnimationFrame(render);
      return;
    }

    const dt = lastFrame ? Math.min(0.05, (now - lastFrame) / 1000) : 0.016;
    lastFrame = now;

    const w = lastCanvasW || window.innerWidth;
    const h = lastCanvasH || window.innerHeight;
    if (w <= 0 || h <= 0) return;

    ctx.globalAlpha = 1;
    ctx.clearRect(0, 0, w, h);
    const dark = isDarkScheme();

    // Lançamento automático com ritmo gostoso (sem acumular)
    autoLaunchTimer -= dt;
    if (autoLaunchTimer <= 0) {
      autoLaunchTimer = 1.45 + Math.random() * 1.1;
      launchRocket();
      if (Math.random() < 0.2) {
        scheduleTimeout(() => {
          if (isSeasonActive() && !reducedMotionQuery.matches && !document.hidden) {
            launchRocket();
          }
        }, 320);
      }
    }

    // 1. Poeira de champanhe / micro-estrelas subindo sutilmente (zero string alloc!)
    const moteAlphaScale = dark ? 0.82 : 0.42;
    for (let i = 0; i < motes.length; i++) {
      const m = motes[i];
      m.y += m.vy * dt;
      m.x += (m.vx + Math.sin(now * 0.0008 + m.phase) * 7) * dt;

      if (m.y < -12) {
        m.y = h + 10;
        m.x = Math.random() * w;
      } else if (m.x < -12) {
        m.x = w + 8;
      } else if (m.x > w + 12) {
        m.x = -8;
      }

      const twinkle = 0.72 + Math.sin(now * 0.0018 + m.phase) * 0.28;
      const a = m.alpha * twinkle * moteAlphaScale;
      const color = dark
        ? m.tint > 0.62
          ? "#F7D06B"
          : m.tint > 0.34
            ? "#2EE6D6"
            : "#EFEAFF"
        : m.tint > 0.56
          ? "#D49B16"
          : m.tint > 0.28
            ? "#7C5CFF"
            : "#0D9488";

      if (m.star) {
        drawFourPointStar(m.x, m.y, m.r * 1.9, color, a);
      } else {
        ctx.globalAlpha = a;
        ctx.fillStyle = color;
        ctx.beginPath();
        ctx.arc(m.x, m.y, m.r, 0, Math.PI * 2);
        ctx.fill();
      }
    }

    // 2. Foguetes subindo com rastro longo e leve (arrays paralelos sem alocar objetos)
    ctx.lineCap = "round";
    const sparksCap = maxSparksLimit();
    for (let i = rockets.length - 1; i >= 0; i--) {
      const r = rockets[i];
      r.x += r.vx * dt;
      r.y += r.vy * dt;
      r.t += dt;

      r.trailX.push(r.x);
      r.trailY.push(r.y);
      if (r.trailX.length > 8) {
        r.trailX.shift();
        r.trailY.shift();
      }

      // Fagulhas discretas saindo da cauda enquanto sobe
      r.sparkTimer -= dt;
      if (r.sparkTimer <= 0 && sparks.length < sparksCap) {
        r.sparkTimer = 0.055;
        sparks.push({
          x: r.x + (Math.random() - 0.5) * 2,
          y: r.y + 2,
          px: r.x,
          py: r.y,
          vx: (Math.random() - 0.5) * 26 - r.vx * 0.08,
          vy: 18 + Math.random() * 28,
          color: r.color,
          size: dark ? 1.15 : 1.4,
          life: 0,
          maxLife: 0.26 + Math.random() * 0.14,
          drag: 0.92,
          gravity: 52,
          twinkle: false,
          star: false,
        });
      }

      const tLen = r.trailX.length;
      if (tLen > 1) {
        ctx.strokeStyle = r.color;
        for (let j = 1; j < tLen; j++) {
          const ratio = j / tLen;
          ctx.globalAlpha = ratio * (dark ? 0.85 : 0.92);
          ctx.lineWidth = (dark ? 2.1 : 2.6) * ratio + 0.5;
          ctx.beginPath();
          ctx.moveTo(r.trailX[j - 1], r.trailY[j - 1]);
          ctx.lineTo(r.trailX[j], r.trailY[j]);
          ctx.stroke();
        }
      }

      // Halo suave + núcleo contrastado
      ctx.globalAlpha = dark ? 0.35 : 0.28;
      ctx.fillStyle = r.color;
      ctx.beginPath();
      ctx.arc(r.x, r.y, dark ? 5.2 : 5.6, 0, Math.PI * 2);
      ctx.fill();

      ctx.globalAlpha = dark ? 0.95 : 1;
      ctx.fillStyle = dark ? "#FFFFFF" : r.color;
      ctx.beginPath();
      ctx.arc(r.x, r.y, dark ? 2.0 : 2.5, 0, Math.PI * 2);
      ctx.fill();

      if (r.t >= r.dur) {
        explode(r.x, r.y);
        rockets[i] = rockets[rockets.length - 1];
        rockets.pop();
      }
    }

    // 3. Faíscas das explosões (swap-and-pop O(1) + globalAlpha sem GC)
    const sparkAlphaScale = dark ? 0.94 : 0.86;
    for (let i = sparks.length - 1; i >= 0; i--) {
      const s = sparks[i];
      s.life += dt;
      if (s.life >= s.maxLife) {
        sparks[i] = sparks[sparks.length - 1];
        sparks.pop();
        continue;
      }

      s.px = s.x;
      s.py = s.y;
      const damp = Math.pow(s.drag, dt * 60);
      s.vx *= damp;
      s.vy = s.vy * damp + s.gravity * dt;
      s.x += s.vx * dt;
      s.y += s.vy * dt;

      const progress = s.life / s.maxLife;
      let alpha = (1 - progress * progress) * sparkAlphaScale;
      if (s.twinkle && progress > 0.45) {
        alpha *= 0.6 + 0.4 * Math.sin(now * 0.008 + i);
      }

      if (s.star) {
        drawFourPointStar(s.x, s.y, s.size * (1.28 - progress * 0.4), s.color, alpha);
      } else {
        ctx.globalAlpha = alpha;
        ctx.strokeStyle = s.color;
        ctx.lineWidth = Math.max(1.2, s.size * (dark ? 1 : 1.18) * (1 - progress * 0.42));
        ctx.beginPath();
        ctx.moveTo(s.px, s.py);
        ctx.lineTo(s.x, s.y);
        ctx.stroke();

        ctx.fillStyle = s.color;
        ctx.beginPath();
        ctx.arc(s.x, s.y, Math.max(0.85, s.size * (dark ? 0.48 : 0.58)), 0, Math.PI * 2);
        ctx.fill();
      }
    }

    ctx.globalAlpha = 1;
    rafId = requestAnimationFrame(render);
  }

  function updateCanvasLifecycle() {
    if (!isSeasonActive() || reducedMotionQuery.matches) {
      stopCanvas();
      return;
    }
    ensureCanvas();
    resizeCanvas();
    if (autoLaunchTimer <= 0) autoLaunchTimer = 0.65;
    startLoop();
  }

  // Clique/toque em qualquer área livre da página solta um fogo de artifício naquele ponto!
  document.addEventListener("pointerdown", (event) => {
    if (!isSeasonActive() || reducedMotionQuery.matches) return;
    if (event.button !== 0) return;
    const interactive = event.target.closest?.(
      "a, button, input, select, textarea, summary, label, dialog, .phone-frame, .carousel-stage"
    );
    if (interactive) return;
    launchRocket(event.clientX, event.clientY, true);
  });

  // Botões "Soltar fogos"
  for (const btn of fireButtons) {
    btn.addEventListener("click", () => {
      if (!isSeasonActive()) {
        savePreference("on");
        setSeasonActive(true);
        syncSeasonalUI();
      }
      launchSalvo(window.innerWidth < 640 ? 3 : 5);
    });
  }

  // =========================================================================
  // 2. Contagem Regressiva ao Vivo para 2027
  // =========================================================================
  let countdownInterval = null;

  function pad(n) {
    return String(Math.max(0, Math.floor(n))).padStart(2, "0");
  }

  function updateCountdown() {
    if (!countdownEl) return;
    const diff = forceCelebrate ? -1 : TARGET_MS - Date.now();

    if (diff <= 0) {
      countdownEl.classList.add("is-new-year");
      if (!celebratedMidnight && isSeasonActive() && !reducedMotionQuery.matches) {
        celebratedMidnight = true;
        setTimeout(() => launchSalvo(5), 400);
      }
      return;
    }

    countdownEl.classList.remove("is-new-year");
    const totalSec = Math.floor(diff / 1000);
    const days = Math.floor(totalSec / 86400);
    const hours = Math.floor((totalSec % 86400) / 3600);
    const mins = Math.floor((totalSec % 3600) / 60);
    const secs = totalSec % 60;

    if (cdDays) cdDays.textContent = pad(days);
    if (cdHours) cdHours.textContent = pad(hours);
    if (cdMins) cdMins.textContent = pad(mins);
    if (cdSecs) cdSecs.textContent = pad(secs);
  }

  function startCountdown() {
    updateCountdown();
    if (countdownInterval !== null) clearInterval(countdownInterval);
    countdownInterval = setInterval(updateCountdown, 1000);
  }

  // =========================================================================
  // 3. Efervescência de Champanhe & Brilhos da Barrinha Flutuante (100% CSS)
  // =========================================================================
  function buildPillBubbles() {
    if (!pillFxEl) return;
    if (!isSeasonActive()) {
      pillFxEl.innerHTML = "";
      return;
    }
    if (pillFxEl.dataset.ready === "1") return;

    const bubbles = [
      { left: 16, size: 3.2, dur: 3.2, delay: -0.4, drift: -4, color: "#F7D06B" },
      { left: 28, size: 4.0, dur: 3.8, delay: -1.6, drift: 5, color: "#FFE7A3" },
      { left: 41, size: 3.0, dur: 3.4, delay: -2.2, drift: -3, color: "#2EE6D6" },
      { left: 54, size: 4.2, dur: 4.1, delay: -0.9, drift: 4, color: "#C6B8FF" },
      { left: 66, size: 3.4, dur: 3.5, delay: -2.8, drift: -5, color: "#F7D06B" },
      { left: 78, size: 3.8, dur: 3.9, delay: -1.3, drift: 3, color: "#FFE7A3" },
      { left: 86, size: 3.0, dur: 3.3, delay: -0.6, drift: -4, color: "#2EE6D6" },
    ];

    pillFxEl.innerHTML = "";
    for (const b of bubbles) {
      const span = document.createElement("span");
      span.className = "ny-pill-bubble";
      span.style.left = `${b.left}%`;
      span.style.setProperty("--size", `${b.size}px`);
      span.style.setProperty("--dur", `${b.dur}s`);
      span.style.setProperty("--delay", `${b.delay}s`);
      span.style.setProperty("--drift", `${b.drift}px`);
      span.style.setProperty("--bcolor", b.color);
      pillFxEl.appendChild(span);
    }

    function addCornerStar(cls) {
      const svg = document.createElementNS(SVG_NS, "svg");
      svg.setAttribute("viewBox", "0 0 24 24");
      svg.setAttribute("fill", "currentColor");
      svg.setAttribute("aria-hidden", "true");
      svg.setAttribute("class", `ny-corner-glint ${cls}`);
      const p = document.createElementNS(SVG_NS, "path");
      p.setAttribute("d", "M12 1.5 14.8 9.2 22.5 12 14.8 14.8 12 22.5 9.2 14.8 1.5 12 9.2 9.2Z");
      svg.appendChild(p);
      pillFxEl.appendChild(svg);
    }

    addCornerStar("is-a");
    addCornerStar("is-b");
    pillFxEl.dataset.ready = "1";
  }

  // =========================================================================
  // 4. Sincronização de UI e Microinterações
  // =========================================================================
  function syncSeasonalUI() {
    const active = isSeasonActive();

    for (const btn of toggleButtons) {
      btn.setAttribute("aria-pressed", String(active));
      btn.title = active
        ? "Desativar efeitos da Edição Réveillon 2027"
        : "Ativar efeitos da Edição Réveillon 2027";
    }

    if (compareLeft) {
      compareLeft.textContent = active ? "Brinde de Dia" : defaults.compareLeft;
    }
    if (compareRight) {
      compareRight.textContent = active ? "Meia-Noite 2027" : defaults.compareRight;
    }
    if (compareRange) {
      compareRange.setAttribute(
        "aria-label",
        active
          ? "Arraste para comparar Brinde de Dia (Claro) e Meia-Noite 2027 (Midnight Purple)"
          : defaults.compareAria
      );
    }

    if (urlCleanEl) {
      urlCleanEl.textContent = active ? "instagram.com/reel/Virada27" : defaults.urlClean;
    }
    if (urlJunkEl) {
      urlJunkEl.textContent = active ? "?utm_source=virada&brinde=2027" : defaults.urlJunk;
    }

    buildPillBubbles();
    updateCanvasLifecycle();
    scheduleMobileSpotlight();
  }

  // Spotlight automático no celular (ponto central invisível acompanhando o scroll)
  const isTouchDevice =
    window.matchMedia("(pointer: coarse)").matches ||
    window.matchMedia("(hover: none)").matches;

  const spotlightCards = isTouchDevice
    ? Array.from(
        document.querySelectorAll(
          [
            ".mosaic-card",
            ".showcase-card",
            ".step-card",
            ".update-card",
            ".download-box",
            ".qr-download-card",
            ".install-steps-card",
            ".accordion details",
          ].join(", ")
        )
      )
    : [];

  let spotRafId = null;

  function updateMobileSpotlight() {
    spotRafId = null;
    if (!isTouchDevice || spotlightCards.length === 0) return;
    if (!isSeasonActive() || reducedMotionQuery.matches) {
      for (const card of spotlightCards) card.classList.remove("is-spot-active");
      return;
    }

    const vx = window.innerWidth * 0.5;
    const vy = window.innerHeight * 0.48;
    const pad = 90;

    for (const card of spotlightCards) {
      const r = card.getBoundingClientRect();
      const inBand =
        r.width > 0 &&
        r.height > 0 &&
        r.bottom >= vy - pad &&
        r.top <= vy + pad &&
        r.right >= 0 &&
        r.left <= window.innerWidth;

      if (inBand) {
        const mx = Math.max(0, Math.min(r.width, vx - r.left));
        const my = Math.max(0, Math.min(r.height, vy - r.top));
        card.style.setProperty("--mx", `${mx.toFixed(1)}px`);
        card.style.setProperty("--my", `${my.toFixed(1)}px`);
        card.classList.add("is-spot-active");
      } else {
        card.classList.remove("is-spot-active");
      }
    }
  }

  function scheduleMobileSpotlight() {
    if (!isTouchDevice || spotRafId !== null) return;
    spotRafId = requestAnimationFrame(updateMobileSpotlight);
  }

  if (isTouchDevice) {
    window.addEventListener("scroll", scheduleMobileSpotlight, { passive: true });
    window.addEventListener("resize", scheduleMobileSpotlight, { passive: true });
    document.querySelectorAll(".carousel-track").forEach((el) => {
      el.addEventListener("scroll", scheduleMobileSpotlight, { passive: true });
    });
  }

  // Toast do botão Compartilhar site
  if (toastEl && "MutationObserver" in window) {
    let updatingToast = false;
    const toastObserver = new MutationObserver(() => {
      if (updatingToast || !isSeasonActive()) return;
      const text = (toastEl.textContent || "").trim();
      if (!text || text.includes("Feliz 2027")) return;
      updatingToast = true;
      toastEl.textContent = `${text} Feliz 2027!`;
      updatingToast = false;
    });
    toastObserver.observe(toastEl, { childList: true, characterData: true, subtree: true });
  }

  let winResizeTimer = null;
  window.addEventListener("resize", () => {
    clearTimeout(winResizeTimer);
    winResizeTimer = setTimeout(() => {
      if (isSeasonActive() && !reducedMotionQuery.matches) resizeCanvas();
    }, 100);
  });

  document.addEventListener("visibilitychange", () => {
    if (document.hidden) {
      clearPendingTimers();
      if (rafId !== null) {
        cancelAnimationFrame(rafId);
        rafId = null;
        lastFrame = 0;
      }
      rockets.length = 0;
      sparks.length = 0;
    } else {
      updateCanvasLifecycle();
    }
  });

  if (typeof reducedMotionQuery.addEventListener === "function") {
    reducedMotionQuery.addEventListener("change", updateCanvasLifecycle);
  }

  if ("MutationObserver" in window) {
    const seasonObserver = new MutationObserver(() => syncSeasonalUI());
    seasonObserver.observe(root, { attributes: true, attributeFilter: ["data-season"] });
  }

  window.addEventListener("storage", (event) => {
    if (event.key !== STORAGE_KEY) return;
    if (event.newValue === "off") setSeasonActive(false);
    else if (event.newValue === "on") setSeasonActive(true);
  });

  // Inicialização do Preview de Ano Novo 2027
  const forceOn = params.get("season") === SEASON_VALUE || params.get("anonovo") === "1";
  const forceOff = params.get("season") === "off" || params.get("anonovo") === "0";
  const saved = readPreference();

  for (const btn of toggleButtons) {
    btn.hidden = false;
    btn.addEventListener("click", () => {
      const next = !isSeasonActive();
      savePreference(next ? "on" : "off");
      setSeasonActive(next);
      syncSeasonalUI();
      if (next && !reducedMotionQuery.matches) {
        launchSalvo(3);
      }
    });
  }

  const shouldActivate = forceOff
    ? false
    : forceOn
      ? true
      : saved === "off"
        ? false
        : true;

  setSeasonActive(shouldActivate);
  startCountdown();
  syncSeasonalUI();

  // Salva inaugural discreta ao abrir a prévia!
  if (shouldActivate && !reducedMotionQuery.matches) {
    setTimeout(() => launchSalvo(window.innerWidth < 640 ? 2 : 3), 550);
  }
})();
