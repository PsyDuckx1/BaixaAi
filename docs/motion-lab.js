/* =========================================================
   BaixaAí — Motion Lab JS (camada experimental isolada)
   Roda em cima do site clonado sem quebrar o app.js original.
   ========================================================= */
(() => {
  const root = document.documentElement;
  const reduceMotion = () => window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const finePointer = () => window.matchMedia("(pointer: fine)").matches;
  const labEnabled = () => true;

  // ---------------------------------------------------------
  // 1. Circular View Transition on Theme Toggle (capture phase)
  // ---------------------------------------------------------
  const STORAGE_KEY = "baixaai-theme";
  const colorMeta = document.querySelector('meta[name="color-scheme"]');

  function systemIsDark() {
    return window.matchMedia("(prefers-color-scheme: dark)").matches;
  }

  function currentRenderedScheme() {
    const content = colorMeta?.getAttribute("content");
    if (content === "light" || content === "dark") return content;
    return systemIsDark() ? "dark" : "light";
  }

  function commitThemeFlip() {
    const target = currentRenderedScheme() === "dark" ? "light" : "dark";
    const matchesSystem = (target === "dark") === systemIsDark();
    try {
      if (matchesSystem) localStorage.removeItem(STORAGE_KEY);
      else localStorage.setItem(STORAGE_KEY, target);
    } catch (_) {}
    colorMeta?.setAttribute("content", matchesSystem ? "light dark" : target);
  }

  // Pre-decode hero & already-loaded opposite-theme screenshots on idle (avoids decode hitch on theme flip without wasting mobile data)
  const predecodeScreens = () => {
    document.querySelectorAll(".screen-light, .screen-dark").forEach((img) => {
      if (!(img instanceof HTMLImageElement) || typeof img.decode !== "function") return;
      if (img.closest("#hero-phone")) {
        img.loading = "eager";
        img.decode().catch(() => {});
      } else if (img.complete && img.naturalWidth > 0) {
        img.decode().catch(() => {});
      }
    });
  };
  if ("requestIdleCallback" in window) {
    requestIdleCallback(predecodeScreens, { timeout: 1800 });
  } else {
    setTimeout(predecodeScreens, 900);
  }

  let activeThemeTransition = null;

  document.querySelectorAll("[data-theme-toggle]").forEach((btn) => {
    btn.addEventListener(
      "click",
      (event) => {
        if (!labEnabled() || reduceMotion() || typeof document.startViewTransition !== "function") {
          return; // fall back to original app.js listener
        }

        event.stopImmediatePropagation();

        // Guard against rapid double-clicks piling up transitions
        if (activeThemeTransition) {
          try { activeThemeTransition.skipTransition(); } catch (_) {}
          activeThemeTransition = null;
        }

        const rect = btn.getBoundingClientRect();
        const cx = event.clientX || rect.left + rect.width / 2;
        const cy = event.clientY || rect.top + rect.height / 2;
        const maxRadius = Math.hypot(
          Math.max(cx, window.innerWidth - cx),
          Math.max(cy, window.innerHeight - cy)
        );

        root.classList.add("is-theme-switching");
        const cleanup = () => {
          root.classList.remove("is-theme-switching");
          activeThemeTransition = null;
        };

        try {
          const transition = document.startViewTransition(() => {
            commitThemeFlip();
          });
          activeThemeTransition = transition;

          transition.ready
            .then(() => {
              root.animate(
                {
                  clipPath: [
                    `circle(0px at ${cx.toFixed(1)}px ${cy.toFixed(1)}px)`,
                    `circle(${Math.ceil(maxRadius)}px at ${cx.toFixed(1)}px ${cy.toFixed(1)}px)`,
                  ],
                },
                {
                  duration: 380,
                  easing: "cubic-bezier(0.22, 1, 0.36, 1)",
                  pseudoElement: "::view-transition-new(root)",
                }
              );
            })
            .catch(() => {});

          transition.finished.then(cleanup, cleanup);
        } catch (_) {
          commitThemeFlip();
          cleanup();
        }
      },
      true
    );
  });

  // ---------------------------------------------------------
  // 2. Sliding Capsule Glider in Floating Pill Navigation
  //    (locked strictly to active section — never pulled by hover)
  // ---------------------------------------------------------
  const pillLinksWrap = document.querySelector(".pill-links");
  const pillLinks = pillLinksWrap ? Array.from(pillLinksWrap.querySelectorAll("a")) : [];
  let pillGlider = null;

  function moveGlider(glider, container, targetEl) {
    if (!glider || !container || !targetEl) return;
    const cRect = container.getBoundingClientRect();
    const tRect = targetEl.getBoundingClientRect();
    if (cRect.width === 0 || tRect.width === 0) {
      glider.style.opacity = "0";
      return;
    }
    const x = tRect.left - cRect.left;
    glider.style.width = `${tRect.width}px`;
    glider.style.transform = `translate3d(${x}px, 0, 0)`;
    glider.style.opacity = "1";
  }

  function syncPillGlider() {
    if (!pillGlider || !pillLinksWrap || !labEnabled()) return;
    const active =
      pillLinks.find((a) => a.getAttribute("aria-current") === "location") ||
      pillLinks[0];
    moveGlider(pillGlider, pillLinksWrap, active);
  }

  if (pillLinksWrap && pillLinks.length > 0) {
    pillGlider = document.createElement("span");
    pillGlider.className = "pill-glider";
    pillGlider.setAttribute("aria-hidden", "true");
    pillLinksWrap.prepend(pillGlider);

    const mo = new MutationObserver(() => syncPillGlider());
    pillLinks.forEach((link) => mo.observe(link, { attributes: true, attributeFilter: ["aria-current"] }));

    // Reliable scrollspy fallback so gap sections like #como-funciona keep the previous nav item active
    const pillSections = pillLinks
      .map((link) => ({ link, el: document.querySelector(link.getAttribute("href")) }))
      .filter((item) => item.el);

    const syncScrollSpy = () => {
      if (!labEnabled() || pillSections.length === 0) return;
      const probeY = window.scrollY + window.innerHeight * 0.36;
      let current = pillSections[0];
      for (const item of pillSections) {
        if (item.el.offsetTop <= probeY) current = item;
      }
      pillLinks.forEach((link) => {
        const isCurrent = link === current.link;
        if (isCurrent && link.getAttribute("aria-current") !== "location") {
          link.setAttribute("aria-current", "location");
        } else if (!isCurrent && link.hasAttribute("aria-current")) {
          link.removeAttribute("aria-current");
        }
      });
    };
    window.addEventListener("scroll", () => requestAnimationFrame(syncScrollSpy), { passive: true });
    requestAnimationFrame(syncScrollSpy);

    const floatingPill = document.getElementById("floating-pill");
    if (floatingPill) {
      const pmo = new MutationObserver(() => {
        if (floatingPill.classList.contains("is-visible")) {
          requestAnimationFrame(syncPillGlider);
        }
      });
      pmo.observe(floatingPill, { attributes: true, attributeFilter: ["class", "hidden"] });
    }

    window.addEventListener("resize", () => requestAnimationFrame(syncPillGlider));
    requestAnimationFrame(syncPillGlider);
  }

  // ---------------------------------------------------------
  // 3. Sliding Capsule Glider in Hero Phone Tabs
  // ---------------------------------------------------------
  const phoneTabsWrap = document.querySelector(".phone-tabs");
  const phoneTabs = phoneTabsWrap ? Array.from(phoneTabsWrap.querySelectorAll(".phone-tab")) : [];
  let tabGlider = null;

  function syncTabGlider() {
    if (!tabGlider || !phoneTabsWrap || !labEnabled()) return;
    const active = phoneTabs.find((t) => t.classList.contains("is-active")) || phoneTabs[0];
    moveGlider(tabGlider, phoneTabsWrap, active);
  }

  if (phoneTabsWrap && phoneTabs.length > 0) {
    tabGlider = document.createElement("span");
    tabGlider.className = "tab-glider";
    tabGlider.setAttribute("aria-hidden", "true");
    phoneTabsWrap.prepend(tabGlider);

    const tmo = new MutationObserver(() => syncTabGlider());
    phoneTabs.forEach((tab) => tmo.observe(tab, { attributes: true, attributeFilter: ["class"] }));

    window.addEventListener("resize", () => requestAnimationFrame(syncTabGlider));
    requestAnimationFrame(syncTabGlider);
    // Sync again once fonts settle
    if (document.fonts?.ready) {
      document.fonts.ready.then(() => requestAnimationFrame(syncTabGlider));
    }
  }

  // ---------------------------------------------------------
  // 4. Hero Phone Gentle 3D Tilt + Dynamic Specular Gloss
  // ---------------------------------------------------------
  const phoneStage = document.querySelector(".phone-stage");
  const phoneFrame = document.getElementById("hero-phone");
  const phoneScreenStage = phoneFrame?.querySelector(".phone-screen-stage");
  const compareRange = document.getElementById("theme-compare-range");
  let draggingCompare = false;
  let tiltRaf = null;
  let targetRx = 0;
  let targetRy = 0;
  let targetGx = 50;
  let targetGy = 22;
  let targetGloss = 0;
  let currentRx = 0;
  let currentRy = 0;

  if (phoneScreenStage) {
    const gloss = document.createElement("div");
    gloss.className = "phone-gloss";
    gloss.setAttribute("aria-hidden", "true");
    phoneScreenStage.appendChild(gloss);
  }

  function getScrollOffsetY() {
    if (!phoneFrame || reduceMotion() || window.innerWidth < 960 || window.scrollY >= 750) return 0;
    return Math.min(26, window.scrollY * 0.055);
  }

  function stepTilt() {
    if (!phoneFrame || !labEnabled() || reduceMotion()) {
      tiltRaf = null;
      return;
    }
    currentRx += (targetRx - currentRx) * 0.16;
    currentRy += (targetRy - currentRy) * 0.16;

    const settled = Math.abs(targetRx - currentRx) < 0.04 && Math.abs(targetRy - currentRy) < 0.04;
    if (settled) {
      currentRx = targetRx;
      currentRy = targetRy;
    }

    const py = getScrollOffsetY();
    phoneFrame.style.setProperty("--gx", `${targetGx.toFixed(1)}%`);
    phoneFrame.style.setProperty("--gy", `${targetGy.toFixed(1)}%`);
    phoneFrame.style.setProperty("--gloss-o", String(targetGloss));
    phoneFrame.style.transform =
      currentRx === 0 && currentRy === 0
        ? py > 0
          ? `translateY(${py.toFixed(1)}px)`
          : ""
        : `translateY(${py.toFixed(1)}px) rotateX(${currentRx.toFixed(2)}deg) rotateY(${currentRy.toFixed(2)}deg)`;

    if (!settled) {
      tiltRaf = requestAnimationFrame(stepTilt);
    } else {
      tiltRaf = null;
    }
  }

  function kickTilt() {
    if (!tiltRaf) tiltRaf = requestAnimationFrame(stepTilt);
  }

  function resetTilt() {
    targetRx = 0;
    targetRy = 0;
    targetGloss = 0;
    if (phoneFrame) {
      phoneFrame.style.setProperty("--gloss-o", "0");
    }
    kickTilt();
  }

  compareRange?.addEventListener("pointerdown", () => {
    draggingCompare = true;
    resetTilt();
  });
  window.addEventListener("pointerup", () => {
    draggingCompare = false;
  });

  if (phoneStage && phoneFrame && finePointer()) {
    phoneStage.addEventListener("pointermove", (e) => {
      if (!labEnabled() || reduceMotion() || draggingCompare) return;
      const rect = phoneFrame.getBoundingClientRect();
      const nx = Math.max(-1, Math.min(1, ((e.clientX - rect.left) / rect.width) * 2 - 1));
      const ny = Math.max(-1, Math.min(1, ((e.clientY - rect.top) / rect.height) * 2 - 1));
      targetRy = nx * 6.5;
      targetRx = -ny * 5.5;
      targetGx = ((nx + 1) / 2) * 100;
      targetGy = ((ny + 1) / 2) * 100;
      targetGloss = 0.85;
      phoneFrame.classList.add("is-tilting");
      kickTilt();
    });

    phoneStage.addEventListener("pointerleave", () => {
      phoneFrame.classList.remove("is-tilting");
      resetTilt();
    });
  }

  // ---------------------------------------------------------
  // 5. Magnetic Pull on Primary CTAs
  // ---------------------------------------------------------
  if (finePointer() && !reduceMotion()) {
    document.querySelectorAll(".hero-cta .btn-primary, .download-box .btn-primary").forEach((btn) => {
      btn.addEventListener("pointermove", (e) => {
        if (!labEnabled()) return;
        const rect = btn.getBoundingClientRect();
        const x = (e.clientX - rect.left - rect.width / 2) / (rect.width / 2);
        const y = (e.clientY - rect.top - rect.height / 2) / (rect.height / 2);
        btn.style.transform = `translate3d(${(x * 4.5).toFixed(1)}px, ${(y * 3.5).toFixed(1)}px, 0)`;
      });
      btn.addEventListener("pointerleave", () => {
        btn.style.transform = "";
      });
    });
  }

  // ---------------------------------------------------------
  // 6. Scroll-Driven Connector Rail in #como-funciona
  // ---------------------------------------------------------
  const stepsGrid = document.querySelector(".steps-grid");
  if (stepsGrid) {
    const rail = document.createElement("div");
    rail.className = "steps-rail";
    rail.setAttribute("aria-hidden", "true");
    rail.innerHTML = `<span class="steps-rail-fill"></span>`;
    stepsGrid.prepend(rail);

    const fill = rail.querySelector(".steps-rail-fill");
    const hasViewTimeline = CSS.supports("(animation-timeline: view()) and (animation-range: entry)");
    if (!hasViewTimeline && fill && !reduceMotion()) {
      const updateRail = () => {
        if (!labEnabled()) return;
        const rect = stepsGrid.getBoundingClientRect();
        const vh = window.innerHeight;
        const raw = (vh * 0.78 - rect.top) / (vh * 0.45 + rect.height * 0.4);
        const progress = Math.max(0, Math.min(1, raw));
        fill.style.transform = `scaleX(${progress.toFixed(3)})`;
      };
      window.addEventListener("scroll", updateRail, { passive: true });
      updateRail();
    }
  }

  // ---------------------------------------------------------
  // 7. NumberFlow-inspired Metric Roll on Hero Metrics
  // ---------------------------------------------------------
  const metricStrongs = Array.from(document.querySelectorAll(".hero-metrics strong"));
  if (metricStrongs.length > 0 && !reduceMotion() && "IntersectionObserver" in window) {
    const runCountUp = (el) => {
      const finalText = el.dataset.finalText || el.textContent.trim();
      el.dataset.finalText = finalText;
      const match = finalText.match(/^([^\d]*)(\d+)(.*)$/);
      if (!match) return;
      const [, prefix, numStr, suffix] = match;
      const target = Number(numStr);
      if (!Number.isFinite(target) || target === 0) return;

      const duration = 760;
      const start = performance.now();
      const frame = (now) => {
        if (!labEnabled()) {
          el.textContent = finalText;
          return;
        }
        const t = Math.min(1, (now - start) / duration);
        const eased = 1 - Math.pow(1 - t, 3);
        const value = Math.round(eased * target);
        el.textContent = `${prefix}${value}${suffix}`;
        if (t < 1) requestAnimationFrame(frame);
        else el.textContent = finalText;
      };
      requestAnimationFrame(frame);
    };

    const metricObs = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (!entry.isIntersecting) return;
          runCountUp(entry.target);
          metricObs.unobserve(entry.target);
        });
      },
      { threshold: 0.5 }
    );
    metricStrongs.forEach((el) => metricObs.observe(el));
  }

  // ---------------------------------------------------------
  // 8. NumberFlow-style Per-Digit Vertical Roll on Countdown
  // ---------------------------------------------------------
  function buildDigitReel(strongEl) {
    const unit = strongEl.closest(".ny-unit");
    if (!unit) return;
    const reel = document.createElement("span");
    reel.className = "ny-reel";
    reel.setAttribute("aria-hidden", "true");

    // Match typography of original <strong>
    const syncReelFont = () => {
      const cs = getComputedStyle(strongEl);
      reel.style.fontSize = cs.fontSize;
      reel.style.fontWeight = cs.fontWeight;
    };
    strongEl.insertAdjacentElement("afterend", reel);
    unit.classList.add("has-reel");

    let prevText = strongEl.textContent.trim();
    const renderStatic = (text) => {
      reel.innerHTML = "";
      for (const ch of text) {
        const slot = document.createElement("span");
        slot.className = "ny-digit";
        const cur = document.createElement("span");
        cur.className = "ny-d-cur";
        cur.textContent = ch;
        slot.appendChild(cur);
        reel.appendChild(slot);
      }
    };

    syncReelFont();
    renderStatic(prevText);

    const rollTo = (nextText) => {
      if (nextText === prevText) return;
      if (!labEnabled() || reduceMotion() || nextText.length !== prevText.length) {
        prevText = nextText;
        renderStatic(nextText);
        return;
      }

      const slots = Array.from(reel.querySelectorAll(".ny-digit"));
      const changedIndices = [];
      for (let i = 0; i < nextText.length; i++) {
        if (nextText[i] !== prevText[i]) changedIndices.push(i);
      }

      changedIndices.forEach((idx, order) => {
        const slot = slots[idx];
        if (!slot) return;
        const oldCh = prevText[idx];
        const newCh = nextText[idx];
        const delay = (changedIndices.length - 1 - order) * 42; // subtle right-to-left stagger

        slot.innerHTML = "";
        const outEl = document.createElement("span");
        outEl.className = "ny-d-out";
        outEl.style.animationDelay = `${delay}ms`;
        outEl.textContent = oldCh;

        const inEl = document.createElement("span");
        inEl.className = "ny-d-in";
        inEl.style.animationDelay = `${delay}ms`;
        inEl.textContent = newCh;

        slot.appendChild(outEl);
        slot.appendChild(inEl);

        setTimeout(() => {
          if (slot.contains(inEl)) {
            slot.innerHTML = "";
            const settled = document.createElement("span");
            settled.className = "ny-d-cur";
            settled.textContent = newCh;
            slot.appendChild(settled);
          }
        }, 420 + delay);
      });

      prevText = nextText;
    };

    const mo = new MutationObserver(() => {
      rollTo(strongEl.textContent.trim());
    });
    mo.observe(strongEl, { childList: true, characterData: true, subtree: true });
  }

  document.querySelectorAll(".ny-unit > strong").forEach(buildDigitReel);

  // ---------------------------------------------------------
  // 9. Carousel Scroll-Driven Depth Fallback (non-timeline browsers)
  // ---------------------------------------------------------
  if (
    !CSS.supports("(animation-timeline: view()) and (animation-range: entry)") &&
    !reduceMotion()
  ) {
    const scroller = document.getElementById("showcase-track");
    const cards = scroller ? Array.from(scroller.querySelectorAll(".showcase-card")) : [];
    if (scroller && cards.length > 0) {
      const tick = () => {
        if (!labEnabled()) {
          cards.forEach((c) => {
            c.style.scale = "";
            c.style.opacity = "";
          });
          return;
        }
        const sRect = scroller.getBoundingClientRect();
        cards.forEach((card) => {
          const r = card.getBoundingClientRect();
          const center = r.left + r.width / 2;
          const rel = (center - sRect.left) / sRect.width;
          const edgeDist = Math.min(rel, 1 - rel);
          const factor = Math.max(0, Math.min(1, edgeDist / 0.18));
          card.style.scale = (0.91 + 0.09 * factor).toFixed(3);
          card.style.opacity = (0.62 + 0.38 * factor).toFixed(3);
        });
      };
      scroller.addEventListener("scroll", tick, { passive: true });
      window.addEventListener("resize", tick);
      tick();
    }
  }
})();
