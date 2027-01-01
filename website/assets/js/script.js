/* ---------- App Version & Netlify Releases Config ---------- */
const RELEASES_API_URL = "/api/releases";
const FALLBACK_APK_URL = "/api/download";
const RELEASE_CACHE_KEY = "verso-latest-apk-v3";
const RELEASE_CACHE_TTL_MS = 15 * 60 * 1000;

/* ---------- Download links ---------- */
const DOWNLOADS = {
  android: FALLBACK_APK_URL,
  windows: "#faq-platforms",
  source:  "#"
};

function applyAndroidDownload(url) {
  document.querySelectorAll('[data-dl="android"]').forEach(a => {
    a.href = url;
  });
}

document.querySelectorAll("[data-dl]").forEach(a => {
  const url = DOWNLOADS[a.dataset.dl];
  if (url) a.href = url;
});

document.querySelectorAll("[data-open-faq]").forEach(a => {
  a.addEventListener("click", () => {
    const target = document.getElementById(a.dataset.openFaq);
    if (target && target.tagName === "DETAILS") target.open = true;
  });
});

const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
const isTouchDevice = window.matchMedia("(hover: none) and (pointer: coarse)").matches;
const safeGet = k => { try { return localStorage.getItem(k); } catch { return null; } };
const safeSet = (k, v) => { try { localStorage.setItem(k, v); } catch {} };

async function resolveLatestApk() {
  try {
    const cachedRaw = safeGet(RELEASE_CACHE_KEY);
    if (cachedRaw) {
      const cached = JSON.parse(cachedRaw);
      if (cached && cached.url && Date.now() - cached.ts < RELEASE_CACHE_TTL_MS) {
        applyAndroidDownload(cached.url);
        return;
      }
    }

    const res = await fetch(RELEASES_API_URL);
    if (!res.ok) return;

    const data = await res.json();
    const items = Array.isArray(data.items) ? data.items : [];
    const latestWithApk = items.find(item => item && typeof item.apkUrl === "string" && item.apkUrl);
    if (latestWithApk) {
      applyAndroidDownload(latestWithApk.apkUrl);
      safeSet(RELEASE_CACHE_KEY, JSON.stringify({
        url: latestWithApk.apkUrl,
        ts: Date.now()
      }));
    }
  } catch {
    // Keep /api/download fallback silently on network errors
  }
}
resolveLatestApk();

/* ---------- Hero: field of chapters that fill in ---------- */
const field = document.getElementById("field");
let lastFieldWidth = window.innerWidth;
function buildField() {
  field.innerHTML = "";
  const size = window.innerWidth <= 960 ? 48 : 34;
  const cols = Math.max(10, Math.floor(window.innerWidth / size));
  const rows = Math.max(7, Math.floor(window.innerHeight / size));
  field.style.setProperty("--cols", cols);
  const frag = document.createDocumentFragment();
  const cells = [];
  for (let i = 0; i < cols * rows; i++) {
    const c = document.createElement("i");
    frag.appendChild(c);
    cells.push(c);
  }
  field.appendChild(frag);
  fillField(cells, cols);
}
let fieldTimer;
function fillField(cells, cols) {
  clearInterval(fieldTimer);
  const order = cells.map((_, i) => i);
  // fill in reading order with a little jitter, like working through a book
  order.sort((a, b) => (a + Math.random() * cols * 2) - (b + Math.random() * cols * 2));
  const target = Math.floor(cells.length * 0.34);
  if (reduced) { order.slice(0, target).forEach(i => cells[i].classList.add("on")); return; }
  let n = 0;
  fieldTimer = setInterval(() => {
    for (let k = 0; k < 3 && n < target; k++, n++) cells[order[n]].classList.add("on");
    if (n >= target) clearInterval(fieldTimer);
  }, 40);
}
buildField();
let resizeT;
window.addEventListener("resize", () => {
  if (window.innerWidth === lastFieldWidth) return;
  lastFieldWidth = window.innerWidth;
  clearTimeout(resizeT);
  resizeT = setTimeout(buildField, 250);
});

/* ---------- Phone: ring, bars, mini grid ---------- */
const phGrid = document.getElementById("phGrid");
for (let i = 0; i < 40; i++) {
  const c = document.createElement("i");
  if (i < 14) c.style.transitionDelay = `${1 + i * 0.05}s`;
  phGrid.appendChild(c);
}
requestAnimationFrame(() => {
  document.getElementById("ring").classList.add("go");
  document.querySelector(".ph-bars").classList.add("go");
  [...phGrid.children].slice(0, 14).forEach(c => c.classList.add("on"));
});

/* ---------- Count-up numbers ---------- */
function countUp(el) {
  const to = +el.dataset.count;
  const suffix = el.dataset.suffix || "";
  if (reduced) { el.textContent = to + suffix; return; }
  const start = performance.now(), dur = 1600;
  const tick = now => {
    const t = Math.min(1, (now - start) / dur);
    el.textContent = Math.round(to * (1 - Math.pow(1 - t, 3))) + suffix;
    if (t < 1) requestAnimationFrame(tick);
  };
  requestAnimationFrame(tick);
}
document.querySelectorAll(".phone [data-count]").forEach(el => setTimeout(() => countUp(el), 700));

const io = new IntersectionObserver(entries => {
  entries.forEach(e => {
    if (!e.isIntersecting) return;
    const el = e.target;
    if (el.dataset.count) countUp(el);
    if (el.classList.contains("bars")) el.classList.add("go");
    io.unobserve(el);
  });
}, { threshold: 0.4 });
document.querySelectorAll(".t-streak [data-count], .bars").forEach(el => io.observe(el));

/* ---------- Genesis try-it ---------- */
const chapters = document.getElementById("chapters");
const readCount = document.getElementById("readCount");
const KEY = "verso-demo-genesis";
let saved = [];
try { saved = JSON.parse(safeGet(KEY) || "[]"); } catch { saved = []; }
for (let n = 1; n <= 50; n++) {
  const b = document.createElement("button");
  b.type = "button";
  b.textContent = n;
  b.setAttribute("aria-label", `Genesis chapter ${n}`);
  b.setAttribute("aria-pressed", saved.includes(n) ? "true" : "false");
  b.addEventListener("click", () => {
    b.setAttribute("aria-pressed", b.getAttribute("aria-pressed") === "true" ? "false" : "true");
    update();
  });
  chapters.appendChild(b);
}
function update() {
  const on = [...chapters.children].filter(b => b.getAttribute("aria-pressed") === "true");
  readCount.textContent = on.length;
  safeSet(KEY, JSON.stringify(on.map(b => +b.textContent)));
}
document.getElementById("resetChapters").addEventListener("click", () => {
  [...chapters.children].forEach(b => b.setAttribute("aria-pressed", "false"));
  update();
});
update();

/* ---------- Theme switch ---------- */
const sw = document.getElementById("themeSwitch");
function setTheme(light) {
  document.documentElement.dataset.theme = light ? "light" : "dark";
  const metaTheme = document.querySelector('meta[name="theme-color"]');
  if (metaTheme) metaTheme.content = light ? "#f4f1fa" : "#1b1830";
  sw.setAttribute("aria-checked", String(light));
  safeSet("verso-theme", light ? "light" : "dark");
}
setTheme(safeGet("verso-theme") === "light");
sw.addEventListener("click", () => setTheme(sw.getAttribute("aria-checked") !== "true"));

document.getElementById("year").textContent = new Date().getFullYear();

/* ---------- Interactive Pinned Walkthrough (#journey) ---------- */
const journeyEl = document.getElementById("journey");
const journeyListEl = document.querySelector(".journey-list");
const jSteps = [...document.querySelectorAll(".j-step")];
const stPanels = [...document.querySelectorAll(".st-panel")];
const stagePhone = document.getElementById("stagePhone");
const jMobileTitle = document.getElementById("jMobileTitle");
const jMobileDesc = document.getElementById("jMobileDesc");
const jMobileDetail = document.getElementById("journeyMobileDetail");
const jDots = [...document.querySelectorAll("#jDots span")];
let activeStepIdx = 0;

function setJourneyStep(idx) {
  const clamped = Math.max(0, Math.min(3, idx));
  if (journeyListEl) {
    journeyListEl.style.setProperty("--j-progress", String((clamped + 1) / 4));
  }
  if (clamped === activeStepIdx && jSteps[clamped]?.classList.contains("is-active")) return;
  activeStepIdx = clamped;
  jSteps.forEach((btn, i) => {
    const on = i === clamped;
    btn.classList.toggle("is-active", on);
    btn.setAttribute("aria-selected", String(on));
  });
  jDots.forEach((dot, i) => dot.classList.toggle("is-on", i === clamped));

  const activeBtn = jSteps[clamped];
  if (activeBtn && jMobileTitle && jMobileDesc) {
    const h3 = activeBtn.querySelector("h3");
    const p = activeBtn.querySelector("p");
    if (h3) jMobileTitle.textContent = h3.textContent;
    if (p) jMobileDesc.textContent = p.textContent;
    if (jMobileDetail && !reduced && window.gsap) {
      window.gsap.fromTo(
        [jMobileTitle, jMobileDesc],
        { y: 6, opacity: 0.4 },
        { y: 0, opacity: 1, duration: 0.28, stagger: 0.04, ease: "power2.out", clearProps: "transform,opacity" }
      );
    }
  }

  stPanels.forEach((panel, i) => {
    const on = i === clamped;
    panel.classList.toggle("is-active", on);
    if (on && !reduced && window.gsap) {
      window.gsap.fromTo(
        panel.children,
        { y: 12, opacity: 0 },
        { y: 0, opacity: 1, duration: 0.36, stagger: 0.05, ease: "power2.out", overwrite: "auto", clearProps: "transform,opacity" }
      );
    }
  });
}

document.getElementById("jPrev")?.addEventListener("click", () => {
  setJourneyStep((activeStepIdx + 3) % 4);
});
document.getElementById("jNext")?.addEventListener("click", () => {
  setJourneyStep((activeStepIdx + 1) % 4);
});

if (stagePhone) {
  let touchStartX = 0;
  let touchStartY = 0;
  stagePhone.addEventListener("touchstart", e => {
    const t = e.touches[0];
    if (!t) return;
    touchStartX = t.clientX;
    touchStartY = t.clientY;
  }, { passive: true });
  stagePhone.addEventListener("touchend", e => {
    const t = e.changedTouches[0];
    if (!t) return;
    const dx = t.clientX - touchStartX;
    const dy = t.clientY - touchStartY;
    if (Math.abs(dx) > 42 && Math.abs(dx) > Math.abs(dy) * 1.4) {
      setJourneyStep(dx < 0 ? (activeStepIdx + 1) % 4 : (activeStepIdx + 3) % 4);
    }
  }, { passive: true });
}

// Panel 0: Canon & Language preview
const CANON_DATA = {
  catholic: {
    title: "Catholic Canon \u2022 73 Books",
    en: { book: "Psalms \u2022 150 chapters", sub: "Old Testament \u2022 Progress kept across canons" },
    ml: { book: "\u0D38\u0D19\u0D4D\u0D15\u0D40\u0D7C\u0D24\u0D4D\u0D24\u0D28\u0D19\u0D4D\u0D19\u0D7E \u2022 150 \u0D05\u0D27\u0D4D\u0D2F\u0D3E\u0D2F\u0D19\u0D4D\u0D19\u0D7E", sub: "\u0D2A\u0D34\u0D2F \u0D28\u0D3F\u0D2F\u0D2E\u0D02 \u2022 POC Malayalam" }
  },
  protestant: {
    title: "Protestant Canon \u2022 66 Books",
    en: { book: "Genesis \u2022 50 chapters", sub: "Old Testament \u2022 Switch anytime without data loss" },
    ml: { book: "\u0D09\u0D32\u0D4D\u0D2A\u0D24\u0D4D\u0D24\u0D3F \u2022 50 \u0D05\u0D27\u0D4D\u0D2F\u0D3E\u0D2F\u0D19\u0D4D\u0D19\u0D7E", sub: "\u0D2A\u0D34\u0D2F \u0D28\u0D3F\u0D2F\u0D2E\u0D02 \u2022 BSI Malayalam" }
  },
  orthodox: {
    title: "Orthodox Canon \u2022 77 Books",
    en: { book: "Psalm 151 \u2022 1 chapter", sub: "Eastern Orthodox \u2022 Full canon support" },
    ml: { book: "\u0D38\u0D19\u0D4D\u0D15\u0D40\u0D7C\u0D24\u0D4D\u0D24\u0D28\u0D02 151 \u2022 1 \u0D05\u0D27\u0D4D\u0D2F\u0D3E\u0D2F\u0D02", sub: "Orthodox Tradition \u2022 Bilingual" }
  }
};
let previewCanon = "catholic";
let previewLang = "en";

function renderCanonPreview() {
  const titleEl = document.getElementById("stCanonTitle");
  const bookEl = document.getElementById("stBookName");
  const subEl = document.getElementById("stBookSub");
  const bookCard = bookEl?.closest(".st-book-card");
  const entry = CANON_DATA[previewCanon];
  if (!entry || !titleEl || !bookEl || !subEl) return;
  titleEl.textContent = entry.title;
  bookEl.textContent = entry[previewLang].book;
  subEl.textContent = entry[previewLang].sub;
  if (bookCard) bookCard.lang = previewLang;
}

document.querySelectorAll("[data-canon]").forEach(btn => {
  btn.addEventListener("click", () => {
    previewCanon = btn.dataset.canon;
    document.querySelectorAll("[data-canon]").forEach(b => b.classList.toggle("is-on", b === btn));
    renderCanonPreview();
  });
});
document.querySelectorAll("[data-lang]").forEach(btn => {
  btn.addEventListener("click", () => {
    previewLang = btn.dataset.lang;
    document.querySelectorAll("[data-lang]").forEach(b => b.classList.toggle("is-on", b === btn));
    renderCanonPreview();
  });
});

// Panel 1: Offline sample chapter checklist
const stChGrid = document.getElementById("stChGrid");
if (stChGrid) {
  const stHeading = document.getElementById("stChapterHeading");
  const stNtPct = document.getElementById("stNtPct");
  const stNtBar = document.getElementById("stNtBar");
  const updateStageChapters = () => {
    const checked = [...stChGrid.children].filter(b => b.getAttribute("aria-pressed") === "true").length;
    const pct = 49 + checked;
    if (stHeading) stHeading.textContent = `John \u2022 ${checked} of 8 read`;
    if (stNtPct) stNtPct.textContent = `${pct}%`;
    if (stNtBar) stNtBar.style.width = `${pct}%`;
  };
  for (let i = 1; i <= 8; i++) {
    const b = document.createElement("button");
    b.type = "button";
    b.textContent = i;
    b.setAttribute("aria-label", `John chapter ${i}`);
    b.setAttribute("aria-pressed", i <= 5 ? "true" : "false");
    b.addEventListener("click", () => {
      b.setAttribute("aria-pressed", b.getAttribute("aria-pressed") === "true" ? "false" : "true");
      updateStageChapters();
    });
    stChGrid.appendChild(b);
  }
  updateStageChapters();
}

// Panel 2: Streak Freeze interactive preview
const stFreezeToggle = document.getElementById("stFreezeToggle");
if (stFreezeToggle) {
  let frozen = false;
  const card = document.getElementById("stFreezeCard");
  const pill = document.getElementById("stStreakPill");
  const statusEl = document.getElementById("stFreezeStatus");
  const noteEl = document.getElementById("stFreezeNote");
  stFreezeToggle.addEventListener("click", () => {
    frozen = !frozen;
    if (card) card.classList.toggle("is-frozen", frozen);
    if (pill) {
      pill.classList.toggle("is-frozen", frozen);
      pill.textContent = frozen ? "Freeze active \u2022 21d" : "21-day streak";
    }
    if (statusEl) statusEl.textContent = frozen ? "Streak Freeze Active" : "Active daily streak";
    if (noteEl) {
      noteEl.textContent = frozen
        ? "Protected! Your 21-day streak stays safe until you read next."
        : "Tap to see how a streak freeze protects your progress on a busy day.";
    }
    stFreezeToggle.textContent = frozen ? "Reset Preview" : "Preview Streak Freeze";
  });
}

// Panel 3: Phone preview theme (Dark / AMOLED / Light)
document.querySelectorAll("[data-ptheme]").forEach(btn => {
  btn.addEventListener("click", () => {
    const mode = btn.dataset.ptheme;
    if (stagePhone) stagePhone.dataset.previewTheme = mode;
    document.querySelectorAll("[data-ptheme]").forEach(b => b.classList.toggle("is-on", b === btn));
  });
});

// Account pills micro-interaction in Bento grid
const acctPills = [...document.querySelectorAll(".acct-pill")];
if (acctPills.length > 1) {
  const acctTile = document.querySelector(".t-accounts");
  let acctIdx = 0;
  const swapAcct = () => {
    acctIdx = (acctIdx + 1) % acctPills.length;
    acctPills.forEach((p, i) => p.classList.toggle("is-on", i === acctIdx));
  };
  if (acctTile) {
    acctTile.addEventListener("mouseenter", swapAcct);
    acctTile.addEventListener("click", swapAcct);
  }
}

// Scrolled navbar elevation
const navEl = document.querySelector(".nav");
if (navEl) {
  const syncNav = () => navEl.classList.toggle("is-scrolled", window.scrollY > 24);
  syncNav();
  window.addEventListener("scroll", syncNav, { passive: true });
}

/* ---------- Lenis Smooth Scroll (Desktop Fine-Pointer Only) & GSAP ---------- */
let lenis = null;
let journeyTrigger = null;
const useDesktopSmoothScroll = !reduced && !isTouchDevice && window.innerWidth >= 961;

if (useDesktopSmoothScroll && window.Lenis) {
  lenis = new window.Lenis({
    duration: 1.05,
    easing: t => Math.min(1, 1.001 - Math.pow(2, -10 * t)),
    smoothWheel: true
  });
}

function scrollToTarget(el, offset = -72) {
  if (!el) return;
  if (lenis) {
    lenis.scrollTo(el, { offset });
  } else {
    el.scrollIntoView({ behavior: reduced ? "auto" : "smooth" });
  }
}

document.querySelectorAll('a[href^="#"]').forEach(link => {
  const href = link.getAttribute("href");
  if (!href || href === "#") return;
  link.addEventListener("click", e => {
    const target = document.querySelector(href);
    if (!target) return;
    e.preventDefault();
    scrollToTarget(target, href === "#top" ? 0 : -72);
  });
});

jSteps.forEach((btn, idx) => {
  btn.addEventListener("click", () => {
    setJourneyStep(idx);
    if (journeyTrigger && !isTouchDevice && window.innerWidth >= 961) {
      const targetY = journeyTrigger.start + (idx / 3) * (journeyTrigger.end - journeyTrigger.start);
      if (lenis) {
        lenis.scrollTo(targetY);
      } else {
        window.scrollTo({ top: targetY, behavior: reduced ? "auto" : "smooth" });
      }
    }
  });
});

// Lightweight scroll progress bar across all devices (RAF-throttled)
const progressBar = document.querySelector("#scrollProgress span");
if (progressBar) {
  let progressTicking = false;
  const updateProgressBar = () => {
    progressTicking = false;
    const maxScroll = document.documentElement.scrollHeight - window.innerHeight;
    const ratio = maxScroll > 0 ? Math.min(1, Math.max(0, window.scrollY / maxScroll)) : 0;
    progressBar.style.transform = `scaleX(${ratio})`;
  };
  updateProgressBar();
  window.addEventListener("scroll", () => {
    if (!progressTicking) {
      progressTicking = true;
      requestAnimationFrame(updateProgressBar);
    }
  }, { passive: true });
}

if (!reduced && window.gsap && window.ScrollTrigger) {
  const { gsap, ScrollTrigger } = window;
  gsap.registerPlugin(ScrollTrigger);
  ScrollTrigger.config({ ignoreMobileResize: true });

  if (lenis) {
    lenis.on("scroll", ScrollTrigger.update);
    gsap.ticker.add(time => lenis.raf(time * 1000));
    gsap.ticker.lagSmoothing(0);
  }

  const mm = gsap.matchMedia();
  mm.add("(min-width: 961px) and (hover: hover) and (pointer: fine)", () => {
    // Hero subtle depth parallax on scroll (desktop fine pointer only)
    gsap.to(".hero .field", {
      yPercent: 16,
      ease: "none",
      scrollTrigger: {
        trigger: ".hero",
        start: "top top",
        end: "bottom top",
        scrub: 0.6
      }
    });

    gsap.to(".hero .hero-copy", {
      y: -24,
      ease: "none",
      scrollTrigger: {
        trigger: ".hero",
        start: "top top",
        end: "bottom top",
        scrub: 0.6
      }
    });

    // Pinned 4-step interactive walkthrough (desktop fine pointer only)
    if (journeyEl) {
      journeyTrigger = ScrollTrigger.create({
        trigger: journeyEl,
        start: "top top",
        end: "+=2000",
        pin: true,
        scrub: 0.4,
        snap: {
          snapTo: [0, 0.3333, 0.6666, 1],
          duration: { min: 0.2, max: 0.45 },
          ease: "power2.out"
        },
        onUpdate(self) {
          if (journeyListEl) {
            journeyListEl.style.setProperty("--j-progress", String(0.15 + self.progress * 0.85));
          }
          const step = Math.min(3, Math.floor(self.progress * 3.999));
          setJourneyStep(step);
        }
      });

      gsap.fromTo(
        "#stagePhone",
        { y: 14, rotate: -1.5, rotateY: -4, transformPerspective: 1000 },
        {
          y: -12,
          rotate: 1.5,
          rotateY: 4,
          transformPerspective: 1000,
          ease: "none",
          scrollTrigger: {
            trigger: journeyEl,
            start: "top top",
            end: "+=2000",
            scrub: 0.8
          }
        }
      );
    }

    return () => {
      journeyTrigger = null;
    };
  });

  // Fail-safe IntersectionObserver reveals (never leaves elements stuck at opacity: 0 on mobile/fast scroll)
  const revealTargets = [
    ...document.querySelectorAll(
      ".journey-intro > *, .features h2, .bento .tile, .about-header > *, .story-card, .about-card, .faq h2, .faq details, .dl-header > *, .dl-banner, .dl-card, .footer-brand, .footer-col, .foot-bottom"
    )
  ];

  const showRevealEl = (el, delay = 0) => {
    if (el.dataset.revealed === "1") return;
    el.dataset.revealed = "1";
    gsap.to(el, {
      y: 0,
      opacity: 1,
      duration: isTouchDevice ? 0.42 : 0.6,
      delay,
      ease: "power3.out",
      overwrite: "auto",
      clearProps: "transform,opacity"
    });
  };

  const pendingReveal = [];
  const viewH = window.innerHeight || 800;
  revealTargets.forEach(el => {
    const r = el.getBoundingClientRect();
    if (r.top <= viewH * 0.96) {
      el.dataset.revealed = "1";
    } else {
      gsap.set(el, { y: isTouchDevice ? 16 : 24, opacity: 0 });
      pendingReveal.push(el);
    }
  });

  if (pendingReveal.length && "IntersectionObserver" in window) {
    const revealIo = new IntersectionObserver(entries => {
      let batchIdx = 0;
      entries.forEach(entry => {
        if (!entry.isIntersecting) return;
        showRevealEl(entry.target, Math.min(batchIdx * 0.045, 0.22));
        batchIdx++;
        revealIo.unobserve(entry.target);
      });
    }, { rootMargin: "0px 0px -3% 0px", threshold: 0.01 });

    pendingReveal.forEach(el => revealIo.observe(el));

    // Safety sweep: if fast scroll / anchor jump skips past an element, reveal it immediately
    let sweepTimer = null;
    const sweepReveals = () => {
      const h = window.innerHeight || 800;
      pendingReveal.forEach(el => {
        if (el.dataset.revealed === "1") return;
        if (el.getBoundingClientRect().top <= h * 0.98) {
          showRevealEl(el, 0);
          revealIo.unobserve(el);
        }
      });
    };
    window.addEventListener("scroll", () => {
      clearTimeout(sweepTimer);
      sweepTimer = setTimeout(sweepReveals, 140);
    }, { passive: true });
    window.addEventListener("hashchange", () => setTimeout(sweepReveals, 80));
  } else {
    pendingReveal.forEach(el => gsap.set(el, { clearProps: "transform,opacity" }));
  }

  // Smooth GSAP open/close accordions for FAQ & Android install steps
  document.querySelectorAll(".faq details, .dl-help").forEach(details => {
    const summary = details.querySelector("summary");
    const content = details.querySelector(".ans, .dl-help-content");
    if (!summary || !content) return;

    details.classList.add("is-js-accordion");
    let anim = null;

    summary.addEventListener("click", e => {
      e.preventDefault();
      if (anim) anim.kill();

      if (details.open) {
        anim = gsap.to(content, {
          height: 0,
          marginTop: 0,
          paddingTop: 0,
          paddingBottom: 0,
          opacity: 0,
          duration: 0.28,
          ease: "power2.inOut",
          onComplete: () => {
            details.open = false;
            gsap.set(content, { clearProps: "height,marginTop,paddingTop,paddingBottom,opacity,overflow" });
          }
        });
      } else {
        details.open = true;
        gsap.set(content, { clearProps: "height,marginTop,paddingTop,paddingBottom,opacity,overflow" });
        const cs = getComputedStyle(content);
        const targetH = content.scrollHeight;
        const targetMt = parseFloat(cs.marginTop) || 0;
        const targetPt = parseFloat(cs.paddingTop) || 0;
        const targetPb = parseFloat(cs.paddingBottom) || 0;
        gsap.set(content, { height: 0, marginTop: 0, paddingTop: 0, paddingBottom: 0, opacity: 0, overflow: "hidden" });
        anim = gsap.to(content, {
          height: targetH,
          marginTop: targetMt,
          paddingTop: targetPt,
          paddingBottom: targetPb,
          opacity: 1,
          duration: 0.34,
          ease: "power3.out",
          onComplete: () => {
            gsap.set(content, { clearProps: "height,marginTop,paddingTop,paddingBottom,opacity,overflow" });
          }
        });

        const items = content.querySelectorAll("li");
        if (items.length) {
          gsap.fromTo(
            items,
            { x: -10, y: 8, opacity: 0 },
            { x: 0, y: 0, opacity: 1, duration: 0.35, stagger: 0.07, delay: 0.05, ease: "power3.out", clearProps: "transform,opacity" }
          );
          const badges = content.querySelectorAll(".step-num");
          if (badges.length) {
            gsap.fromTo(
              badges,
              { scale: 0.4, opacity: 0 },
              { scale: 1, opacity: 1, duration: 0.4, stagger: 0.07, delay: 0.07, ease: "back.out(2.2)", clearProps: "transform,opacity" }
            );
          }
        }
      }
    });
  });

  // Cursor spotlight on cards & ambient hero glow tracking for fine pointers
  if (window.matchMedia("(hover: hover) and (pointer: fine)").matches) {
    document.querySelectorAll(".bento .tile, .about-card, .dl-card, .dl-banner").forEach(card => {
      card.addEventListener("pointermove", e => {
        const r = card.getBoundingClientRect();
        card.style.setProperty("--mx", `${e.clientX - r.left}px`);
        card.style.setProperty("--my", `${e.clientY - r.top}px`);
      });
    });

    const heroEl = document.querySelector(".hero");
    const heroGlow = document.getElementById("heroGlow");
    if (heroEl && heroGlow) {
      heroEl.addEventListener("pointermove", e => {
        const r = heroEl.getBoundingClientRect();
        const xOff = ((e.clientX - r.left) / r.width - 0.5) * 32;
        const yOff = ((e.clientY - r.top) / r.height - 0.5) * 24;
        gsap.to(heroGlow, { x: xOff, y: yOff, duration: 0.9, ease: "power2.out", overwrite: "auto" });
      });
    }

    document.querySelectorAll(".btn.primary").forEach(btn => {
      btn.addEventListener("pointermove", e => {
        const r = btn.getBoundingClientRect();
        const dx = (e.clientX - (r.left + r.width / 2)) * 0.16;
        const dy = (e.clientY - (r.top + r.height / 2)) * 0.22;
        gsap.to(btn, { x: dx, y: dy, duration: 0.25, ease: "power2.out" });
      });
      btn.addEventListener("pointerleave", () => {
        gsap.to(btn, { x: 0, y: 0, duration: 0.4, ease: "elastic.out(1, 0.5)" });
      });
    });
  }

  if (document.fonts && document.fonts.ready) {
    document.fonts.ready.then(() => ScrollTrigger.refresh());
  }
} else if (lenis) {
  function raf(time) {
    lenis.raf(time);
    requestAnimationFrame(raf);
  }
  requestAnimationFrame(raf);
}

/* ---------- Seasonal Christmas Vibe (Auto-active in December) ---------- */
(function initChristmasSeason() {
  if (document.documentElement.dataset.season !== "christmas") return;

  const phHello = document.querySelector(".ph-hello");
  if (phHello) phHello.textContent = "Merry Christmas";

  const stVerseText = document.querySelector(".st-verse-card p");
  const stVerseCite = document.querySelector(".st-verse-card cite");
  if (stVerseText && stVerseCite) {
    stVerseText.textContent = "\u201CGlory to God in the highest, and on earth peace.\u201D";
    stVerseCite.textContent = "Luke 2:14";
  }

  const canvas = document.getElementById("snowCanvas");
  if (!canvas || reduced) return;

  const ctx = canvas.getContext("2d");
  if (!ctx) return;

  const isCompact = isTouchDevice || window.innerWidth <= 960;
  const count = isCompact ? 28 : 54;
  let width = 0;
  let height = 0;
  let rafId = null;

  const particles = Array.from({ length: count }, (_, idx) => {
    const kind = idx % 7 === 0 ? "star" : idx % 9 === 0 ? "ember" : idx % 5 === 0 ? "bokeh" : "snow";
    return {
      kind,
      x: Math.random(),
      y: Math.random(),
      r: kind === "bokeh" ? 3.2 + Math.random() * 2.2 : kind === "ember" ? 1.4 + Math.random() * 1.1 : 1.2 + Math.random() * 2.1,
      vyPx: kind === "ember" ? -(14 + Math.random() * 12) : kind === "bokeh" ? 18 + Math.random() * 14 : 24 + Math.random() * 22,
      swayAmp: kind === "bokeh" ? 14 + Math.random() * 14 : 9 + Math.random() * 13,
      swaySpeed: 0.00035 + Math.random() * 0.00045,
      phase: Math.random() * Math.PI * 2,
      opacity: kind === "bokeh" ? 0.09 + Math.random() * 0.09 : kind === "ember" ? 0.28 + Math.random() * 0.26 : 0.22 + Math.random() * 0.28
    };
  });

  function resizeCanvas() {
    const dpr = Math.min(window.devicePixelRatio || 1, 1.5);
    width = window.innerWidth;
    height = window.innerHeight;
    canvas.width = Math.floor(width * dpr);
    canvas.height = Math.floor(height * dpr);
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  }

  let lastResizeW = window.innerWidth;
  resizeCanvas();
  window.addEventListener("resize", () => {
    if (window.innerWidth === lastResizeW && isTouchDevice) return;
    lastResizeW = window.innerWidth;
    resizeCanvas();
  }, { passive: true });

  function drawStar(cx, cy, r) {
    ctx.beginPath();
    ctx.moveTo(cx, cy - r * 2.0);
    ctx.lineTo(cx + r * 0.45, cy - r * 0.45);
    ctx.lineTo(cx + r * 2.0, cy);
    ctx.lineTo(cx + r * 0.45, cy + r * 0.45);
    ctx.lineTo(cx, cy + r * 2.0);
    ctx.lineTo(cx - r * 0.45, cy + r * 0.45);
    ctx.lineTo(cx - r * 2.0, cy);
    ctx.lineTo(cx - r * 0.45, cy - r * 0.45);
    ctx.closePath();
    ctx.fill();
  }

  let lastTime = performance.now();
  function tick(now) {
    const dt = Math.min(48, now - lastTime);
    lastTime = now;

    ctx.clearRect(0, 0, width, height);
    const isLight = document.documentElement.dataset.theme === "light";
    const snowRgb = isLight ? "143, 161, 177" : "245, 239, 230";
    const starRgb = isLight ? "201, 139, 32" : "228, 169, 60";
    const emberRgb = isLight ? "196, 120, 42" : "247, 196, 107";

    for (const p of particles) {
      p.y += (p.vyPx * (dt / 1000)) / Math.max(height, 480);
      if (p.vyPx > 0 && p.y > 1.05) p.y = -0.05;
      if (p.vyPx < 0 && p.y < -0.05) p.y = 1.05;

      const x = p.x * width + Math.sin(now * p.swaySpeed + p.phase) * p.swayAmp;
      const y = p.y * height;

      if (p.kind === "star") {
        const twinkle = 0.68 + 0.32 * Math.sin(now * 0.0026 + p.phase);
        ctx.fillStyle = `rgba(${starRgb}, ${(p.opacity * 1.35 * twinkle).toFixed(3)})`;
        drawStar(x, y, p.r);
      } else if (p.kind === "ember") {
        const flicker = 0.65 + 0.35 * Math.sin(now * 0.0032 + p.phase);
        ctx.fillStyle = `rgba(${emberRgb}, ${(p.opacity * flicker).toFixed(3)})`;
        ctx.beginPath();
        ctx.arc(x, y, p.r, 0, Math.PI * 2);
        ctx.fill();
      } else {
        ctx.fillStyle = `rgba(${snowRgb}, ${p.opacity.toFixed(3)})`;
        ctx.beginPath();
        ctx.arc(x, y, p.r, 0, Math.PI * 2);
        ctx.fill();
      }
    }

    rafId = requestAnimationFrame(tick);
  }

  const start = () => {
    if (rafId || document.hidden) return;
    lastTime = performance.now();
    rafId = requestAnimationFrame(tick);
  };
  const stop = () => {
    if (!rafId) return;
    cancelAnimationFrame(rafId);
    rafId = null;
  };

  document.addEventListener("visibilitychange", () => {
    if (document.hidden) stop();
    else start();
  });

  start();
})();
