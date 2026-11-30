/* Cartoria Material 3 Progressive Enhancement */
(function () {
  const root = document.documentElement;
  const savedTheme = localStorage.getItem("cartoria-theme");
  if (savedTheme === "dark" || savedTheme === "light") {
    root.setAttribute("data-theme", savedTheme);
  }

  let snackbarTimer = null;
  function showSnackbar(message) {
    let bar = document.getElementById("md-snackbar");
    if (!bar) {
      bar = document.createElement("div");
      bar.id = "md-snackbar";
      bar.className = "md-snackbar";
      bar.setAttribute("role", "status");
      document.body.appendChild(bar);
    }
    bar.textContent = message;
    bar.classList.add("visible");
    clearTimeout(snackbarTimer);
    snackbarTimer = setTimeout(function () {
      bar.classList.remove("visible");
    }, 2200);
  }

  const themeBtn = document.getElementById("theme-toggle");
  const sunSvg = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 7c-2.76 0-5 2.24-5 5s2.24 5 5 5 5-2.24 5-5-2.24-5-5-5zM2 13h2c.55 0 1-.45 1-1s-.45-1-1-1H2c-.55 0-1 .45-1 1s.45 1 1 1zm18 0h2c.55 0 1-.45 1-1s-.45-1-1-1h-2c-.55 0-1 .45-1 1s.45 1 1 1zM11 2v2c0 .55.45 1 1 1s1-.45 1-1V2c0-.55-.45-1-1-1s-1 .45-1 1zm0 18v2c0 .55.45 1 1 1s1-.45 1-1v-2c0-.55-.45-1-1-1s-1 .45-1 1zM5.99 4.58a.996.996 0 0 0-1.41 0 .996.996 0 0 0 0 1.41l1.06 1.06c.39.39 1.03.39 1.41 0s.39-1.03 0-1.41L5.99 4.58zm12.37 12.37a.996.996 0 0 0-1.41 0 .996.996 0 0 0 0 1.41l1.06 1.06c.39.39 1.03.39 1.41 0a.996.996 0 0 0 0-1.41l-1.06-1.06zm1.06-10.96a.996.996 0 0 0 0-1.41.996.996 0 0 0-1.41 0l-1.06 1.06c-.39.39-.39 1.03 0 1.41s1.03.39 1.41 0l1.06-1.06zM7.05 18.36a.996.996 0 0 0 0-1.41.996.996 0 0 0-1.41 0l-1.06 1.06c-.39.39-.39 1.03 0 1.41s1.03.39 1.41 0l1.06-1.06z"/></svg>';
  const moonSvg = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3a9 9 0 1 0 9 9c0-.46-.04-.92-.1-1.36a5.389 5.389 0 0 1-4.4 2.26 5.403 5.403 0 0 1-3.14-9.8c-.44-.06-.9-.1-1.36-.1z"/></svg>';

  function isDarkMode() {
    const explicit = root.getAttribute("data-theme");
    if (explicit) return explicit === "dark";
    return window.matchMedia("(prefers-color-scheme: dark)").matches;
  }

  function syncThemeBtn() {
    if (!themeBtn) return;
    const dark = isDarkMode();
    themeBtn.innerHTML = dark ? sunSvg : moonSvg;
    themeBtn.title = dark ? "Switch to light theme" : "Switch to dark theme";
  }
  syncThemeBtn();

  if (themeBtn) {
    themeBtn.addEventListener("click", function () {
      const next = isDarkMode() ? "light" : "dark";
      root.setAttribute("data-theme", next);
      localStorage.setItem("cartoria-theme", next);
      syncThemeBtn();
    });
  }

  const tones = ["primary", "secondary", "tertiary"];
  document.querySelectorAll("[data-seed]").forEach(function (el) {
    const seed = el.getAttribute("data-seed") || "C";
    let hash = 0;
    for (let i = 0; i < seed.length; i++) {
      hash = (hash * 31 + seed.charCodeAt(i)) >>> 0;
    }
    el.setAttribute("data-tone", tones[hash % tones.length]);
  });

  document.querySelectorAll(".copy-btn[data-url]").forEach(function (btn) {
    btn.addEventListener("click", function () {
      const rel = btn.getAttribute("data-url") || "";
      const full = new URL(rel, window.location.origin).href;
      if (navigator.clipboard) {
        navigator.clipboard.writeText(full).then(function () {
          showSnackbar("Link copied to clipboard");
        });
      }
    });
  });

  const cards = Array.from(document.querySelectorAll(".md-stream > .md-card[data-kind]"));
  if (!cards.length) return;

  let activeKind = "all";
  let searchQuery = "";

  const countEl = document.getElementById("feed-count");
  const searchInput = document.getElementById("feed-search");
  const kindChips = Array.from(document.querySelectorAll(".md-filter-chip[data-filter-kind]"));

  function applyFilters() {
    let visible = 0;
    const q = searchQuery.trim().toLowerCase();
    cards.forEach(function (card) {
      const kind = (card.getAttribute("data-kind") || "note").toLowerCase();
      const hay = (card.getAttribute("data-search") || "").toLowerCase();
      const matchKind = activeKind === "all" || kind === activeKind;
      const matchQuery = !q || hay.includes(q);
      if (matchKind && matchQuery) {
        card.classList.remove("hidden");
        visible++;
      } else {
        card.classList.add("hidden");
      }
    });
    if (countEl) {
      countEl.textContent = visible + (visible === 1 ? " entry" : " entries");
    }
  }

  kindChips.forEach(function (chip) {
    chip.addEventListener("click", function () {
      activeKind = chip.getAttribute("data-filter-kind") || "all";
      kindChips.forEach(function (c) { c.classList.remove("active"); });
      chip.classList.add("active");
      applyFilters();
    });
  });

  if (searchInput) {
    searchInput.addEventListener("input", function () {
      searchQuery = searchInput.value || "";
      applyFilters();
    });
  }
})();