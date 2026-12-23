(() => {
  const STORAGE_KEY = "baixaai-natal-effects";
  const SEASON_VALUE = "natal";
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

  const defaults = {
    compareLeft: compareLeft?.textContent ?? "Claro",
    compareRight: compareRight?.textContent ?? "Midnight",
    compareAria: compareRange?.getAttribute("aria-label") ?? "Arraste para comparar Modo Claro e Midnight Purple",
    urlClean: urlCleanEl?.textContent ?? "instagram.com/reel/C9xK2",
    urlJunk: urlJunkEl?.textContent ?? "?igsh=MzRlODBi&utm_source=ig",
  };

  // Neve leve no Hero (<canvas> restrito ao #hero-section, baixo uso de CPU)
  const heroSection = document.getElementById("hero-section");
  let snowCanvas = null;
  let snowCtx = null;
  let flakes = [];
  let rafId = null;
  let heroVisible = true;
  let lastFrame = 0;

  function ensureSnowCanvas() {
    if (!heroSection || snowCanvas) return;
    snowCanvas = document.createElement("canvas");
    snowCanvas.className = "natal-snow-canvas";
    snowCanvas.setAttribute("aria-hidden", "true");
    const heroGlow = heroSection.querySelector(".hero-glow");
    if (heroGlow) {
      heroGlow.insertAdjacentElement("afterend", snowCanvas);
    } else {
      heroSection.prepend(snowCanvas);
    }
    snowCtx = snowCanvas.getContext("2d");
  }

  function createFlake(width, height, randomY) {
    const size = 1.2 + Math.random() * 2.4;
    return {
      x: Math.random() * width,
      y: randomY ? Math.random() * height : -8,
      r: size,
      speedY: 16 + Math.random() * 24 + size * 3,
      drift: (Math.random() - 0.5) * 14,
      phase: Math.random() * Math.PI * 2,
      alpha: 0.25 + Math.random() * 0.45,
      tint: Math.random(),
    };
  }

  function resizeSnowCanvas() {
    if (!heroSection || !snowCanvas || !snowCtx) return;
    const rect = heroSection.getBoundingClientRect();
    const width = Math.max(1, Math.round(rect.width));
    const height = Math.max(1, Math.round(rect.height));
    const dpr = Math.min(window.devicePixelRatio || 1, 1.5);

    snowCanvas.width = Math.round(width * dpr);
    snowCanvas.height = Math.round(height * dpr);
    snowCtx.setTransform(dpr, 0, 0, dpr, 0, 0);

    const targetCount = width < 640 ? 24 : width < 1100 ? 34 : 44;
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
    if (!isSeasonActive() || reducedMotionQuery.matches || !heroVisible || document.hidden) {
      clearSnowCanvas();
      return;
    }
    if (!snowCanvas || !snowCtx || !heroSection) return;

    const dt = lastFrame ? Math.min(0.05, (now - lastFrame) / 1000) : 0.016;
    lastFrame = now;

    const width = heroSection.clientWidth;
    const height = heroSection.clientHeight;
    if (width <= 0 || height <= 0) return;

    snowCtx.clearRect(0, 0, width, height);
    const dark = isDarkScheme();

    for (let i = 0; i < flakes.length; i++) {
      const f = flakes[i];
      f.y += f.speedY * dt;
      f.x += (f.drift + Math.sin(now * 0.0007 + f.phase) * 9) * dt;

      if (f.y > height + 8) {
        f.y = -8;
        f.x = Math.random() * width;
      } else if (f.x < -8) {
        f.x = width + 6;
      } else if (f.x > width + 8) {
        f.x = -6;
      }

      if (dark) {
        // Midnight Purple: branco/lilás translúcido + toque dourado sutil
        if (f.tint > 0.86) {
          snowCtx.fillStyle = `rgba(245, 197, 66, ${(f.alpha * 0.55).toFixed(2)})`;
        } else if (f.tint > 0.48) {
          snowCtx.fillStyle = `rgba(198, 184, 255, ${(f.alpha * 0.68).toFixed(2)})`;
        } else {
          snowCtx.fillStyle = `rgba(244, 242, 250, ${(f.alpha * 0.72).toFixed(2)})`;
        }
      } else {
        // Modo Claro: #7C5CFF bem sutil + toque turquesa discreto
        if (f.tint > 0.82) {
          snowCtx.fillStyle = `rgba(13, 148, 136, ${(f.alpha * 0.34).toFixed(2)})`;
        } else {
          snowCtx.fillStyle = `rgba(124, 92, 255, ${(f.alpha * 0.38).toFixed(2)})`;
        }
      }

      snowCtx.beginPath();
      snowCtx.arc(f.x, f.y, f.r, 0, Math.PI * 2);
      snowCtx.fill();
    }

    rafId = requestAnimationFrame(renderSnow);
  }

  function updateSnowLifecycle() {
    if (!heroSection) return;
    if (!isSeasonActive() || reducedMotionQuery.matches) {
      stopSnow();
      return;
    }
    ensureSnowCanvas();
    resizeSnowCanvas();
    if (heroVisible && !document.hidden && rafId === null) {
      lastFrame = 0;
      rafId = requestAnimationFrame(renderSnow);
    }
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

  // Observa o Hero na viewport para pausar neve quando fora de tela
  if (heroSection && "IntersectionObserver" in window) {
    const heroObserver = new IntersectionObserver(
      ([entry]) => {
        heroVisible = entry.isIntersecting;
        if (heroVisible) {
          updateSnowLifecycle();
        } else if (rafId !== null) {
          cancelAnimationFrame(rafId);
          rafId = null;
          lastFrame = 0;
        }
      },
      { threshold: 0.02 }
    );
    heroObserver.observe(heroSection);
  }

  if (heroSection && "ResizeObserver" in window) {
    let resizeTimer = null;
    const heroResizeObserver = new ResizeObserver(() => {
      clearTimeout(resizeTimer);
      resizeTimer = setTimeout(() => {
        if (isSeasonActive() && !reducedMotionQuery.matches) {
          resizeSnowCanvas();
        }
      }, 120);
    });
    heroResizeObserver.observe(heroSection);
  }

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
