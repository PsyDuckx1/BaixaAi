(() => {
  const STORAGE_KEY = "baixaai-natal-effects";
  const SEASON_VALUE = "natal";
  const SVG_NS = "http://www.w3.org/2000/svg";
  const root = document.documentElement;
  const colorMeta = document.querySelector('meta[name="color-scheme"]');
  const reducedMotionQuery = window.matchMedia("(prefers-reduced-motion: reduce)");
  const darkSchemeQuery = window.matchMedia("(prefers-color-scheme: dark)");

  function isNatalWindow(now = new Date()) {
    const month = now.getMonth() + 1; // 1..12
    const day = now.getDate();
    return month === 12 || (month === 1 && day <= 6);
  }

  function getUrlOverride() {
    try {
      const params = new URLSearchParams(window.location.search);
      const season = params.get("season");
      const natal = params.get("natal");
      if (season === SEASON_VALUE || natal === "1" || natal === "true") return "on";
      if (season === "off" || natal === "0" || natal === "false") return "off";
    } catch (_) {}
    return null;
  }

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

  // Referências dos elementos temáticos (guardando valores originais para reversão imediata)
  const toggleButtons = Array.from(document.querySelectorAll("[data-natal-toggle]"));
  const compareLeft = document.querySelector(".compare-badge.is-left");
  const compareRight = document.querySelector(".compare-badge.is-right");
  const compareRange = document.getElementById("theme-compare-range");
  const urlCleanEl = document.querySelector("#link-cleaner .url-clean");
  const urlJunkEl = document.querySelector("#link-cleaner .url-junk");
  const toastEl = document.getElementById("site-toast");
  const floatingPill = document.querySelector(".floating-pill");
  const pillLightsSvg = document.getElementById("natal-pill-lights");

  const defaults = {
    compareLeft: compareLeft?.textContent ?? "Claro",
    compareRight: compareRight?.textContent ?? "Midnight",
    compareAria: compareRange?.getAttribute("aria-label") ?? "Arraste para comparar Modo Claro e Midnight Purple",
    urlClean: urlCleanEl?.textContent ?? "instagram.com/reel/C9xK2",
    urlJunk: urlJunkEl?.textContent ?? "?igsh=MzRlODBi&utm_source=ig",
  };

  // =========================================================================
  // 1. Neve contínua em tela inteira (<canvas> fixed, cai o tempo todo ao rolar)
  // =========================================================================
  let snowCanvas = null;
  let snowCtx = null;
  let flakes = [];
  let rafId = null;
  let lastFrame = 0;

  function ensureSnowCanvas() {
    if (snowCanvas) return;
    snowCanvas = document.createElement("canvas");
    snowCanvas.className = "natal-snow-canvas";
    snowCanvas.setAttribute("aria-hidden", "true");
    document.body.appendChild(snowCanvas);
    snowCtx = snowCanvas.getContext("2d");
  }

  function createFlake(width, height, randomY) {
    const size = 1.2 + Math.random() * 2.4;
    return {
      x: Math.random() * width,
      y: randomY ? Math.random() * height : -10,
      r: size,
      speedY: 18 + Math.random() * 26 + size * 3,
      drift: (Math.random() - 0.5) * 14,
      phase: Math.random() * Math.PI * 2,
      alpha: 0.24 + Math.random() * 0.44,
      tint: Math.random(),
    };
  }

  function resizeSnowCanvas() {
    if (!snowCanvas || !snowCtx) return;
    const width = Math.max(1, window.innerWidth);
    const height = Math.max(1, window.innerHeight);
    const dpr = Math.min(window.devicePixelRatio || 1, 1.5);

    snowCanvas.width = Math.round(width * dpr);
    snowCanvas.height = Math.round(height * dpr);
    snowCtx.setTransform(dpr, 0, 0, dpr, 0, 0);

    const targetCount = width < 640 ? 28 : width < 1100 ? 42 : 56;
    if (flakes.length === 0) {
      flakes = Array.from({ length: targetCount }, () => createFlake(width, height, true));
    } else if (flakes.length < targetCount) {
      while (flakes.length < targetCount) {
        flakes.push(createFlake(width, height, true));
      }
    } else if (flakes.length > targetCount) {
      flakes.length = targetCount;
    }
  }

  function clearSnowCanvas() {
    if (!snowCanvas || !snowCtx) return;
    snowCtx.save();
    snowCtx.setTransform(1, 0, 0, 1, 0, 0);
    snowCtx.clearRect(0, 0, snowCanvas.width, snowCanvas.height);
    snowCtx.restore();
  }

  function stopSnow() {
    if (rafId !== null) {
      cancelAnimationFrame(rafId);
      rafId = null;
    }
    lastFrame = 0;
    clearSnowCanvas();
  }

  function renderSnow(now) {
    rafId = null;
    if (!isSeasonActive() || reducedMotionQuery.matches || document.hidden) {
      clearSnowCanvas();
      return;
    }
    if (!snowCanvas || !snowCtx) return;

    const dt = lastFrame ? Math.min(0.05, (now - lastFrame) / 1000) : 0.016;
    lastFrame = now;

    const width = window.innerWidth;
    const height = window.innerHeight;
    if (width <= 0 || height <= 0) return;

    snowCtx.clearRect(0, 0, width, height);
    const dark = isDarkScheme();

    for (let i = 0; i < flakes.length; i++) {
      const f = flakes[i];
      f.y += f.speedY * dt;
      f.x += (f.drift + Math.sin(now * 0.0007 + f.phase) * 9) * dt;

      if (f.y > height + 10) {
        f.y = -10;
        f.x = Math.random() * width;
      } else if (f.x < -10) {
        f.x = width + 8;
      } else if (f.x > width + 10) {
        f.x = -8;
      }

      if (dark) {
        // Midnight Purple: branco/lilás translúcido + toque dourado sutil
        if (f.tint > 0.86) {
          snowCtx.fillStyle = `rgba(245, 197, 66, ${(f.alpha * 0.55).toFixed(2)})`;
        } else if (f.tint > 0.48) {
          snowCtx.fillStyle = `rgba(198, 184, 255, ${(f.alpha * 0.66).toFixed(2)})`;
        } else {
          snowCtx.fillStyle = `rgba(244, 242, 250, ${(f.alpha * 0.72).toFixed(2)})`;
        }
      } else {
        // Modo Claro: #7C5CFF bem sutil + toque turquesa discreto
        if (f.tint > 0.82) {
          snowCtx.fillStyle = `rgba(13, 148, 136, ${(f.alpha * 0.34).toFixed(2)})`;
        } else {
          snowCtx.fillStyle = `rgba(124, 92, 255, ${(f.alpha * 0.36).toFixed(2)})`;
        }
      }

      snowCtx.beginPath();
      snowCtx.arc(f.x, f.y, f.r, 0, Math.PI * 2);
      snowCtx.fill();
    }

    rafId = requestAnimationFrame(renderSnow);
  }

  function updateSnowLifecycle() {
    if (!isSeasonActive() || reducedMotionQuery.matches) {
      stopSnow();
      return;
    }
    ensureSnowCanvas();
    resizeSnowCanvas();
    if (!document.hidden && rafId === null) {
      lastFrame = 0;
      rafId = requestAnimationFrame(renderSnow);
    }
  }

  // =========================================================================
  // 2. Cordão pisca-pisca entrelaçado na barrinha flutuante (SVG responsivo)
  // =========================================================================
  function svgEl(tag, attrs = {}) {
    const el = document.createElementNS(SVG_NS, tag);
    for (const [k, v] of Object.entries(attrs)) {
      el.setAttribute(k, String(v));
    }
    return el;
  }

  const BULB_PALETTE = [
    { fill: "#FACC15", glow: "#F5C542" }, // Dourado
    { fill: "#EF4444", glow: "#DC2626" }, // Vermelho natalino
    { fill: "#9D85FF", glow: "#8A6EFF" }, // Roxo BaixaAí
    { fill: "#2EE6D6", glow: "#0D9488" }, // Turquesa BaixaAí
  ];

  function buildPillFairyLights() {
    if (!floatingPill || !pillLightsSvg) return;
    if (!isSeasonActive()) {
      pillLightsSvg.innerHTML = "";
      return;
    }

    const w = Math.round(floatingPill.offsetWidth);
    const h = Math.round(floatingPill.offsetHeight);
    if (w < 80 || h < 24) return;

    pillLightsSvg.setAttribute("viewBox", `0 0 ${w} ${h}`);
    pillLightsSvg.innerHTML = "";

    // Defs com filtro suave de brilho para as lâmpadas
    const defs = svgEl("defs");
    const filter = svgEl("filter", {
      id: "natal-bulb-blur",
      x: "-80%",
      y: "-80%",
      width: "260%",
      height: "260%",
    });
    filter.appendChild(svgEl("feGaussianBlur", { stdDeviation: "2.4" }));
    defs.appendChild(filter);
    pillLightsSvg.appendChild(defs);

    const startX = Math.min(26, w * 0.08);
    const endX = w - startX;
    const span = Math.max(40, endX - startX);
    const loops = Math.max(4, Math.min(11, Math.round(span / 66)));
    const step = span / loops;

    // 1) Cordão entrelaçado superior (enrola na borda de cima sem cobrir textos)
    let topBackPath = `M ${(startX + 2).toFixed(1)} 1.2`;
    let topFrontPath = `M ${(startX + 2).toFixed(1)} 1.2`;
    const topBulbs = [];

    for (let i = 0; i < loops; i++) {
      const x1 = startX + i * step;
      const x2 = x1 + step;
      const xm = (x1 + x2) / 2;
      if (i % 2 === 0) {
        // Passa pela frente rente à borda superior
        topFrontPath += ` Q ${xm.toFixed(1)} 3.2 ${x2.toFixed(1)} 0.4`;
        topBackPath += ` M ${x2.toFixed(1)} 0.4`;
        if (i > 0 && i < loops - 1) {
          topBulbs.push({ x: xm, y: 0.5, angle: i % 4 === 0 ? 158 : -158, idx: i + 1 });
        }
      } else {
        // Passa por trás da borda superior (efeito real de cordão entrelaçado)
        topBackPath += ` Q ${xm.toFixed(1)} -4.2 ${x2.toFixed(1)} 1.0`;
        topFrontPath += ` M ${x2.toFixed(1)} 1.0`;
      }
    }

    // 2) Cordão principal em festão pendurado na parte inferior (curvas catenárias reais)
    let bottomCordPath = `M ${startX.toFixed(1)} ${(h - 2).toFixed(1)}`;
    const bottomBulbs = [];

    for (let i = 0; i < loops; i++) {
      const x1 = startX + i * step;
      const x2 = x1 + step;
      const xm = (x1 + x2) / 2;
      const dipY = h + 11.5;
      // Cada arco toca a borda inferior (laçando a barra) e desce em curva catenária suave
      bottomCordPath += ` Q ${xm.toFixed(1)} ${dipY.toFixed(1)} ${x2.toFixed(1)} ${(h - 1.5).toFixed(1)}`;

      // Lâmpada central no ponto mais baixo do festão + lâmpadas laterais inclinadas em arcos largos
      const bulbY = (h - 1.75) * 0.25 + dipY * 0.5 + (h - 1.5) * 0.25;
      bottomBulbs.push({
        x: xm,
        y: bulbY,
        angle: i % 2 === 0 ? -7 : 7,
        idx: i,
      });

      if (step >= 68) {
        const t = 0.25;
        const bx1 = (1 - t) * (1 - t) * x1 + 2 * (1 - t) * t * xm + t * t * x2;
        const by1 = (1 - t) * (1 - t) * (h - 1.75) + 2 * (1 - t) * t * dipY + t * t * (h - 1.5);
        bottomBulbs.push({ x: bx1, y: by1, angle: 24, idx: i + 2, small: true });
      }
    }

    // Desenha os cordões
    pillLightsSvg.appendChild(svgEl("path", { d: topBackPath, class: "natal-cord-back" }));
    pillLightsSvg.appendChild(svgEl("path", { d: topFrontPath, class: "natal-cord-front" }));
    pillLightsSvg.appendChild(svgEl("path", { d: bottomCordPath, class: "natal-cord-front" }));

    // Função para desenhar cada lâmpada de pisca-pisca com soquete, gota de vidro, reflexo e halo
    function appendBulb({ x, y, angle, idx, small }) {
      const color = BULB_PALETTE[idx % BULB_PALETTE.length];
      const scale = small ? 0.82 : 1;
      const g = svgEl("g", {
        class: `natal-svg-bulb phase-${idx % 4}`,
        transform: `translate(${x.toFixed(1)}, ${y.toFixed(1)}) rotate(${angle}) scale(${scale})`,
      });

      // Halo luminoso suave
      g.appendChild(
        svgEl("circle", {
          cx: "0",
          cy: "6.2",
          r: "6.4",
          fill: color.glow,
          class: "natal-svg-glow",
          filter: "url(#natal-bulb-blur)",
        })
      );

      // Soquete escuro preso ao fio
      g.appendChild(
        svgEl("rect", {
          x: "-1.8",
          y: "-0.8",
          width: "3.6",
          height: "3",
          rx: "0.9",
          fill: "#1f2923",
        })
      );

      // Bulbo em formato de gota clássico de pisca-pisca
      g.appendChild(
        svgEl("path", {
          d: "M -1.5 2 C -2.8 3.3 -3 6.2 -1.9 8.1 C -1.2 9.3 -0.5 9.8 0 9.8 C 0.5 9.8 1.2 9.3 1.9 8.1 C 3 6.2 2.8 3.3 1.5 2 Z",
          fill: color.fill,
        })
      );

      // Reflexo especular branco no vidro
      g.appendChild(
        svgEl("ellipse", {
          cx: "-0.85",
          cy: "4.8",
          rx: "0.65",
          ry: "1.4",
          fill: "#FFFFFF",
          opacity: "0.78",
        })
      );

      pillLightsSvg.appendChild(g);
    }

    for (const b of topBulbs) appendBulb({ ...b, small: true });
    for (const b of bottomBulbs) appendBulb(b);
  }

  // Sincronização de microinterações e UI com data-season="natal"
  function syncSeasonalUI() {
    const active = isSeasonActive();

    for (const btn of toggleButtons) {
      btn.setAttribute("aria-pressed", String(active));
      btn.title = active
        ? "Desativar efeitos da Edição de Natal"
        : "Ativar efeitos da Edição de Natal";
    }

    // Comparador Claro ↔ Midnight Purple
    if (compareLeft) {
      compareLeft.textContent = active ? "Dia nevado" : defaults.compareLeft;
    }
    if (compareRight) {
      compareRight.textContent = active ? "Noite de Natal" : defaults.compareRight;
    }
    if (compareRange) {
      compareRange.setAttribute(
        "aria-label",
        active
          ? "Arraste para comparar Dia nevado (Claro) e Noite de Natal (Midnight Purple)"
          : defaults.compareAria
      );
    }

    // Simulador de limpeza de URL temático de fim de ano
    if (urlCleanEl) {
      urlCleanEl.textContent = active ? "instagram.com/reel/Natal26" : defaults.urlClean;
    }
    if (urlJunkEl) {
      urlJunkEl.textContent = active
        ? "?utm_source=presente_natal&amigo_secreto=2026"
        : defaults.urlJunk;
    }

    buildPillFairyLights();
    updateSnowLifecycle();
  }

  // Toast do botão Compartilhar site: adiciona "Boas festas!" quando Natal estiver ativo
  if (toastEl && "MutationObserver" in window) {
    let updatingToast = false;
    const toastObserver = new MutationObserver(() => {
      if (updatingToast || !isSeasonActive()) return;
      const text = (toastEl.textContent || "").trim();
      if (!text || text.includes("Boas festas")) return;
      updatingToast = true;
      toastEl.textContent = `${text} Boas festas! ✨`;
      updatingToast = false;
    });
    toastObserver.observe(toastEl, { childList: true, characterData: true, subtree: true });
  }

  // Atualiza pisca-pisca quando a barrinha flutuante aparecer ou mudar de largura
  if (floatingPill && "ResizeObserver" in window) {
    let pillTimer = null;
    const pillResizeObserver = new ResizeObserver(() => {
      clearTimeout(pillTimer);
      pillTimer = setTimeout(() => {
        if (isSeasonActive()) buildPillFairyLights();
      }, 60);
    });
    pillResizeObserver.observe(floatingPill);
  }

  // Atualiza tamanho do canvas de neve ao redimensionar a janela
  let winResizeTimer = null;
  window.addEventListener("resize", () => {
    clearTimeout(winResizeTimer);
    winResizeTimer = setTimeout(() => {
      if (isSeasonActive() && !reducedMotionQuery.matches) {
        resizeSnowCanvas();
      }
      if (isSeasonActive()) {
        buildPillFairyLights();
      }
    }, 100);
  });

  document.addEventListener("visibilitychange", () => {
    if (document.hidden) {
      if (rafId !== null) {
        cancelAnimationFrame(rafId);
        rafId = null;
        lastFrame = 0;
      }
    } else {
      updateSnowLifecycle();
    }
  });

  // Reage automaticamente a prefers-reduced-motion
  if (typeof reducedMotionQuery.addEventListener === "function") {
    reducedMotionQuery.addEventListener("change", updateSnowLifecycle);
  }

  // Reage a remoção/alteração manual de data-season no <html> (restauração imediata)
  if ("MutationObserver" in window) {
    const seasonObserver = new MutationObserver(() => {
      syncSeasonalUI();
    });
    seasonObserver.observe(root, { attributes: true, attributeFilter: ["data-season"] });
  }

  // Sincroniza preferência entre abas
  window.addEventListener("storage", (event) => {
    if (event.key !== STORAGE_KEY) return;
    if (event.newValue === "off") {
      setSeasonActive(false);
    } else if (event.newValue === "on") {
      setSeasonActive(true);
    }
  });

  // Inicialização: janela automática (01/12–06/01) ou atributo/parâmetro manual
  const urlOverride = getUrlOverride();
  const manualAttr = isSeasonActive();
  const inWindow = isNatalWindow();
  const seasonAvailable = inWindow || manualAttr || urlOverride === "on";

  if (seasonAvailable) {
    for (const btn of toggleButtons) {
      btn.hidden = false;
      btn.addEventListener("click", () => {
        const next = !isSeasonActive();
        savePreference(next ? "on" : "off");
        setSeasonActive(next);
        syncSeasonalUI();
      });
    }

    const saved = readPreference();
    const shouldActivate =
      urlOverride === "off"
        ? false
        : urlOverride === "on"
          ? true
          : saved === "off"
            ? false
            : saved === "on"
              ? true
              : inWindow || manualAttr;

    setSeasonActive(shouldActivate);
  }

  syncSeasonalUI();
})();
