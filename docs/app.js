(() => {
  const STORAGE_KEY = "baixaai-theme";
  const colorMeta = document.querySelector('meta[name="color-scheme"]');
  const reduceMotion = () => window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  function systemIsDark() {
    return window.matchMedia("(prefers-color-scheme: dark)").matches;
  }

  function currentRenderedScheme() {
    const content = colorMeta?.getAttribute("content");
    if (content === "light" || content === "dark") return content;
    return systemIsDark() ? "dark" : "light";
  }

  function applyStoredScheme(value) {
    if (!colorMeta) return;
    colorMeta.setAttribute("content", value === "light" || value === "dark" ? value : "light dark");
  }

  document.querySelectorAll("[data-theme-toggle]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const target = currentRenderedScheme() === "dark" ? "light" : "dark";
      const matchesSystem = (target === "dark") === systemIsDark();

      try {
        if (matchesSystem) {
          localStorage.removeItem(STORAGE_KEY);
        } else {
          localStorage.setItem(STORAGE_KEY, target);
        }
      } catch (_) {}

      applyStoredScheme(matchesSystem ? "light dark" : target);
    });
  });

  window.addEventListener("storage", (event) => {
    if (event.key === STORAGE_KEY) {
      applyStoredScheme(event.newValue ?? "light dark");
    }
  });

  // Floating Pill Nav appears smoothly once Hero leaves viewport
  const heroSection = document.getElementById("hero-section");
  const floatingPill = document.getElementById("floating-pill");
  if (heroSection && floatingPill && "IntersectionObserver" in window) {
    let hideTimer = null;
    const pillObserver = new IntersectionObserver(
      ([entry]) => {
        const show = !entry.isIntersecting;
        clearTimeout(hideTimer);
        if (show) {
          floatingPill.hidden = false;
          requestAnimationFrame(() => floatingPill.classList.add("is-visible"));
        } else {
          floatingPill.classList.remove("is-visible");
          hideTimer = setTimeout(() => {
            if (!floatingPill.classList.contains("is-visible")) {
              floatingPill.hidden = true;
            }
          }, 280);
        }
      },
      { threshold: 0.08 }
    );
    pillObserver.observe(heroSection);
  }

  // Smooth scroll progress inside floating pill + subtle hero phone parallax
  const pillProgress = document.getElementById("pill-progress");
  const heroPhone = document.getElementById("hero-phone");
  let scrollRaf = null;

  function onScrollFrame() {
    scrollRaf = null;
    const maxScroll = Math.max(1, document.documentElement.scrollHeight - window.innerHeight);
    const ratio = Math.max(0, Math.min(1, window.scrollY / maxScroll));
    if (pillProgress) {
      pillProgress.style.transform = `scaleX(${ratio.toFixed(4)})`;
    }
    if (heroPhone) {
      if (!reduceMotion() && window.innerWidth >= 960 && window.scrollY < 750) {
        const offset = Math.min(26, window.scrollY * 0.055);
        heroPhone.style.transform = `translateY(${offset.toFixed(1)}px)`;
      } else {
        heroPhone.style.transform = "";
      }
    }
  }

  window.addEventListener("scroll", () => {
    if (!scrollRaf) scrollRaf = requestAnimationFrame(onScrollFrame);
  }, { passive: true });
  onScrollFrame();

  // Highlight active section inside Floating Pill Nav
  const pillLinks = Array.from(document.querySelectorAll(".pill-links a"));
  const trackedSections = pillLinks
    .map((link) => document.querySelector(link.getAttribute("href")))
    .filter(Boolean);

  if (trackedSections.length > 0 && "IntersectionObserver" in window) {
    const sectionObserver = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (!entry.isIntersecting) continue;
          const id = `#${entry.target.id}`;
          for (const link of pillLinks) {
            if (link.getAttribute("href") === id) {
              link.setAttribute("aria-current", "location");
            } else {
              link.removeAttribute("aria-current");
            }
          }
        }
      },
      { rootMargin: "-35% 0px -55% 0px" }
    );
    for (const sec of trackedSections) sectionObserver.observe(sec);
  }

  // Hero Phone Screen Tabs with gentle transition
  const phoneTabs = document.querySelectorAll(".phone-tab");
  const screenSlots = document.querySelectorAll(".screen-slot");

  function setPhoneMode(mode) {
    for (const slot of screenSlots) {
      const active = slot.dataset.screen === mode;
      slot.hidden = !active;
      slot.classList.toggle("is-active", active);
    }
    for (const tab of phoneTabs) {
      const active = tab.dataset.phoneMode === mode;
      tab.classList.toggle("is-active", active);
      tab.setAttribute("aria-selected", String(active));
    }
  }

  for (const tab of phoneTabs) {
    tab.addEventListener("click", () => setPhoneMode(tab.dataset.phoneMode));
  }

  // Interactive Claro vs Midnight Purple Compare Slider
  const compareRange = document.getElementById("theme-compare-range");
  const compareSlot = document.querySelector(".screen-compare");
  compareRange?.addEventListener("input", () => {
    if (compareSlot) {
      compareSlot.style.setProperty("--split", `${compareRange.value}%`);
    }
  });

  // Subtle Cursor Spotlight across all cards on the site
  if (window.matchMedia("(pointer: fine)").matches && !reduceMotion()) {
    const spotlightSelector = [
      ".mosaic-card",
      ".showcase-card",
      ".step-card",
      ".update-card",
      ".download-box",
      ".qr-download-card",
      ".install-steps-card",
      ".accordion details",
    ].join(", ");

    document.querySelectorAll(spotlightSelector).forEach((card) => {
      card.addEventListener("pointermove", (e) => {
        const rect = card.getBoundingClientRect();
        card.style.setProperty("--mx", `${(e.clientX - rect.left).toFixed(1)}px`);
        card.style.setProperty("--my", `${(e.clientY - rect.top).toFixed(1)}px`);
      }, { passive: true });
    });
  }

  // Interactive Live URL Tracker Cleaner Demo
  const linkCleaner = document.getElementById("link-cleaner");
  const cleanerBtn = document.getElementById("cleaner-btn");
  cleanerBtn?.addEventListener("click", () => {
    if (!linkCleaner) return;
    const cleaned = linkCleaner.classList.toggle("is-cleaned");
    cleanerBtn.textContent = cleaned ? "✓ Link limpo!" : "Testar limpeza";
  });

  // Share Site Button + Floating Toast
  const toastEl = document.getElementById("site-toast");
  let toastTimer = null;

  function showToast(message) {
    if (!toastEl) return;
    clearTimeout(toastTimer);
    toastEl.textContent = message;
    toastEl.hidden = false;
    requestAnimationFrame(() => toastEl.classList.add("is-visible"));
    toastTimer = setTimeout(() => {
      toastEl.classList.remove("is-visible");
      setTimeout(() => {
        if (!toastEl.classList.contains("is-visible")) toastEl.hidden = true;
      }, 240);
    }, 2600);
  }

  document.querySelectorAll("[data-share-site]").forEach((btn) => {
    btn.addEventListener("click", async () => {
      const shareUrl = location.hostname === "localhost" || location.hostname === "127.0.0.1"
        ? "https://psyduckx1.github.io/BaixaAi/"
        : location.href;
      const shareData = {
        title: "BaixaAí — Baixe vídeos direto no Android",
        text: "Baixe vídeos de redes sociais direto no celular, sem anúncios e 100% local.",
        url: shareUrl,
      };
      if (navigator.share) {
        try {
          await navigator.share(shareData);
          return;
        } catch (_) {}
      }
      try {
        await navigator.clipboard.writeText(shareUrl);
        showToast("✓ Link do BaixaAí copiado!");
      } catch (_) {
        showToast("Link: psyduckx1.github.io/BaixaAi/");
      }
    });
  });

  // Platforms Marquee Pause/Play control (WCAG 2.2.2)
  const marquee = document.getElementById("platforms-marquee");
  const marqueeToggle = document.getElementById("marquee-toggle");
  marqueeToggle?.addEventListener("click", () => {
    if (!marquee) return;
    const paused = marquee.classList.toggle("is-paused");
    marqueeToggle.textContent = paused ? "Retomar" : "Pausar";
    marqueeToggle.setAttribute(
      "aria-label",
      paused ? "Retomar faixa de plataformas" : "Pausar faixa de plataformas"
    );
  });

  // Showcase Carousel with markers + Prev/Next
  const track = document.getElementById("showcase-track");
  const prevBtn = document.getElementById("carousel-prev");
  const nextBtn = document.getElementById("carousel-next");
  const markersWrap = document.getElementById("carousel-markers");
  const statusEl = document.getElementById("carousel-status");

  if (track && markersWrap) {
    const slides = Array.from(track.querySelectorAll(".showcase-card"));
    let activeIdx = 0;
    let reachableCount = slides.length;
    let markers = [];

    function getReachableCount() {
      const maxScroll = Math.max(0, track.scrollWidth - track.clientWidth);
      if (maxScroll <= 4) return 1;
      const baseLeft = slides[0]?.offsetLeft ?? track.offsetLeft;
      let count = 1;
      for (let i = 1; i < slides.length; i++) {
        const pos = slides[i].offsetLeft - baseLeft;
        if (pos <= maxScroll + 16) {
          count = i + 1;
        }
      }
      return Math.max(1, count);
    }

    function buildMarkers() {
      const nextCount = getReachableCount();
      if (nextCount === reachableCount && markers.length === nextCount) return;
      reachableCount = nextCount;
      markersWrap.innerHTML = "";
      markers = [];
      for (let idx = 0; idx < reachableCount; idx++) {
        const dot = document.createElement("button");
        dot.type = "button";
        dot.setAttribute("aria-label", `Ir para posição ${idx + 1} de ${reachableCount}`);
        dot.addEventListener("click", () => scrollToSlide(idx));
        markersWrap.appendChild(dot);
        markers.push(dot);
      }
      syncCarouselState(Math.min(activeIdx, reachableCount - 1), false);
    }

    function scrollToSlide(idx) {
      const clamped = Math.max(0, Math.min(reachableCount - 1, idx));
      const slide = slides[clamped];
      if (!slide) return;
      const baseLeft = slides[0]?.offsetLeft ?? track.offsetLeft;
      const behavior = reduceMotion() ? "auto" : "smooth";
      track.scrollTo({ left: slide.offsetLeft - baseLeft, behavior });
      syncCarouselState(clamped, true);
    }

    function syncCarouselState(idx, announce) {
      activeIdx = Math.max(0, Math.min(reachableCount - 1, idx));
      markers.forEach((m, i) => {
        if (i === activeIdx) m.setAttribute("aria-current", "true");
        else m.removeAttribute("aria-current");
      });
      if (prevBtn) {
        const wasFocused = document.activeElement === prevBtn;
        prevBtn.disabled = activeIdx === 0;
        if (prevBtn.disabled && wasFocused && nextBtn && !nextBtn.disabled) nextBtn.focus();
      }
      if (nextBtn) {
        const wasFocused = document.activeElement === nextBtn;
        nextBtn.disabled = activeIdx >= reachableCount - 1;
        if (nextBtn.disabled && wasFocused && prevBtn && !prevBtn.disabled) prevBtn.focus();
      }
      if (announce && statusEl) {
        statusEl.textContent = `Posição ${activeIdx + 1} de ${reachableCount}`;
      }
    }

    prevBtn?.addEventListener("click", () => scrollToSlide(activeIdx - 1));
    nextBtn?.addEventListener("click", () => scrollToSlide(activeIdx + 1));

    let rafId = null;
    track.addEventListener("scroll", () => {
      if (rafId) return;
      rafId = requestAnimationFrame(() => {
        rafId = null;
        const left = track.scrollLeft;
        const baseLeft = slides[0]?.offsetLeft ?? track.offsetLeft;
        let nearest = 0;
        let minDist = Infinity;
        for (let i = 0; i < reachableCount; i++) {
          const dist = Math.abs((slides[i].offsetLeft - baseLeft) - left);
          if (dist < minDist) {
            minDist = dist;
            nearest = i;
          }
        }
        if (nearest !== activeIdx) syncCarouselState(nearest, false);
      });
    }, { passive: true });

    let resizeTimer = null;
    window.addEventListener("resize", () => {
      clearTimeout(resizeTimer);
      resizeTimer = setTimeout(buildMarkers, 120);
    });

    buildMarkers();
  }

  // Lightbox Dialog for Showcase Screenshots
  const lightbox = document.getElementById("screen-lightbox");
  const lightboxTitle = document.getElementById("lightbox-title");
  const lightboxDesc = document.getElementById("lightbox-desc");
  const lightboxDevice = document.getElementById("lightbox-device");

  document.querySelectorAll("[data-lightbox]").forEach((btn) => {
    btn.addEventListener("click", () => {
      if (!lightbox || !lightboxDevice) return;
      if (lightboxTitle) lightboxTitle.textContent = btn.dataset.title || "Tela do aplicativo";
      if (lightboxDesc) lightboxDesc.textContent = btn.dataset.desc || "";
      lightboxDevice.innerHTML = "";
      btn.querySelectorAll("img").forEach((img) => {
        const clone = img.cloneNode(true);
        clone.removeAttribute("loading");
        lightboxDevice.appendChild(clone);
      });
      lightbox.showModal();
    });
  });

  // Progressive enhancement for Invoker Commands (`commandfor` / `command`)
  if (!("commandForElement" in HTMLButtonElement.prototype)) {
    document.querySelectorAll("[data-open-dialog]").forEach((btn) => {
      btn.addEventListener("click", () => {
        document.getElementById(btn.dataset.openDialog)?.showModal();
      });
    });

    const toggleAllBtn = document.getElementById("faq-toggle-all");
    const faqAccordion = document.getElementById("faq-accordion");
    toggleAllBtn?.addEventListener("click", () => {
      if (!faqAccordion) return;
      const expand = toggleAllBtn.getAttribute("aria-expanded") !== "true";
      faqAccordion.querySelectorAll(":scope > details").forEach((d) => {
        d.open = expand;
      });
      toggleAllBtn.setAttribute("aria-expanded", String(expand));
    });
  } else {
    document.addEventListener("command", (event) => {
      if (event.command !== "--toggle-all") return;
      const expand = event.source.getAttribute("aria-expanded") !== "true";
      for (const details of event.target.querySelectorAll(":scope > details")) {
        details.open = expand;
      }
      event.source.setAttribute("aria-expanded", String(expand));
    }, { capture: true });
  }

  document.addEventListener("toggle", (event) => {
    const target = event.target;
    if (!(target instanceof HTMLDetailsElement) || !target.matches("#faq-accordion > details")) return;
    const btn = document.getElementById("faq-toggle-all");
    if (!btn) return;
    const items = target.parentElement.querySelectorAll(":scope > details");
    btn.setAttribute("aria-expanded", String(Array.prototype.every.call(items, (d) => d.open)));
  }, { capture: true });

  // Light-dismiss fallback for <dialog closedby="any">
  if (!("closedBy" in HTMLDialogElement.prototype)) {
    const outside = (e, dialog) => {
      const r = dialog.getBoundingClientRect();
      return e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom;
    };
    for (const dialog of document.querySelectorAll('dialog[closedby="any"]')) {
      let pressedOutside = false;
      dialog.addEventListener("pointerdown", (e) => {
        pressedOutside = outside(e, dialog);
      });
      dialog.addEventListener("pointerup", (e) => {
        if (pressedOutside && outside(e, dialog)) dialog.close();
      });
    }
  }

  // Production click tracking via GoatCounter (ignores localhost preview)
  if (location.hostname !== "localhost" && location.hostname !== "127.0.0.1") {
    const trackEvent = (path, title) => {
      if (window.goatcounter && typeof window.goatcounter.count === "function") {
        window.goatcounter.count({ path, title, event: true });
      }
    };

    const trackedSelectors = [
      ["[data-apk-download]", "click/baixar-apk", "Clique em Baixar APK"],
      ["[data-share-site]", "click/compartilhar-site", "Clique em Compartilhar site"],
      ['[data-open-dialog="install-dialog"]', "click/guia-instalacao", "Abriu guia de instalação"],
    ];

    for (const [selector, path, title] of trackedSelectors) {
      document.querySelectorAll(selector).forEach((el) => {
        el.addEventListener("click", () => trackEvent(path, title));
      });
    }
  } else {
    const previewDialog = document.getElementById("preview-notice-dialog");
    document.querySelectorAll("[data-apk-download]").forEach((link) => {
      link.addEventListener("click", (e) => {
        e.preventDefault();
        const installDialog = document.getElementById("install-dialog");
        if (installDialog?.open) installDialog.close();
        previewDialog?.showModal();
      });
    });
  }

  // Staggered scroll reveal when motion is allowed
  if (!reduceMotion() && "IntersectionObserver" in window) {
    document.documentElement.classList.add("js-reveal");
    const observer = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (entry.isIntersecting) {
            entry.target.classList.add("is-visible");
            observer.unobserve(entry.target);
          }
        }
      },
      { threshold: 0.1, rootMargin: "0px 0px -30px 0px" }
    );
    document.querySelectorAll("[data-reveal]").forEach((el) => observer.observe(el));
  }
})();
