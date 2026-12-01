(function () {
  "use strict";

  var THEME_KEY = "cartoria-theme";
  var root = document.documentElement;
  var darkMedia = window.matchMedia
    ? window.matchMedia("(prefers-color-scheme: dark)")
    : null;

  function getSavedTheme() {
    try {
      var val = localStorage.getItem(THEME_KEY);
      if (val === "light" || val === "dark") return val;
    } catch (e) {}
    return "system";
  }

  function updateMetaThemeColor(effectiveDark) {
    var lightColor = root.getAttribute("data-theme-color-light") || "#a0432b";
    var darkColor = root.getAttribute("data-theme-color-dark") || "#1a110f";
    var metas = document.querySelectorAll('meta[name="theme-color"]');
    for (var i = 0; i < metas.length; i++) {
      if (!metas[i].hasAttribute("media")) {
        metas[i].setAttribute("content", effectiveDark ? darkColor : lightColor);
      }
    }
  }

  function applyTheme(mode) {
    if (mode === "light" || mode === "dark") {
      root.setAttribute("data-theme", mode);
      try {
        localStorage.setItem(THEME_KEY, mode);
      } catch (e) {}
    } else {
      mode = "system";
      root.removeAttribute("data-theme");
      try {
        localStorage.removeItem(THEME_KEY);
      } catch (e) {}
    }

    var effectiveDark =
      mode === "dark" || (mode === "system" && darkMedia && darkMedia.matches);
    updateMetaThemeColor(effectiveDark);

    var buttons = document.querySelectorAll("[data-theme-option]");
    for (var i = 0; i < buttons.length; i++) {
      var opt = buttons[i].getAttribute("data-theme-option");
      buttons[i].setAttribute("aria-pressed", opt === mode ? "true" : "false");
    }
  }

  applyTheme(getSavedTheme());

  if (darkMedia && darkMedia.addEventListener) {
    darkMedia.addEventListener("change", function () {
      if (getSavedTheme() === "system") {
        applyTheme("system");
      }
    });
  }

  document.addEventListener("click", function (ev) {
    var btn = ev.target.closest("[data-theme-option]");
    if (!btn) return;
    applyTheme(btn.getAttribute("data-theme-option"));
  });

  // Scroll & focus to current entry in thread view when parent context is rendered above it
  var currentEntry = document.getElementById("current-entry");
  if (
    currentEntry &&
    currentEntry.getAttribute("data-has-ancestors") === "true" &&
    !window.location.hash
  ) {
    requestAnimationFrame(function () {
      currentEntry.scrollIntoView({ behavior: "auto", block: "start" });
      currentEntry.focus({ preventScroll: true });
    });
  }

  // Progressive enhancement: chunked reveal for unpaginated feeds & instant search
  var feed = document.getElementById("md-feed");
  var searchInput = document.getElementById("md-search");
  var pagination = document.getElementById("md-pagination");
  if (!feed) return;

  var pageSize = parseInt(feed.getAttribute("data-page-size") || "30", 10);
  var staticCards = Array.prototype.slice.call(feed.children);
  var revealedCount = staticCards.length;
  var loadMoreBtn = null;

  function revealNextBatch() {
    var nextLimit = Math.min(revealedCount + pageSize, staticCards.length);
    for (var i = revealedCount; i < nextLimit; i++) {
      staticCards[i].hidden = false;
    }
    revealedCount = nextLimit;
    if (loadMoreBtn) {
      if (revealedCount >= staticCards.length) {
        loadMoreBtn.hidden = true;
      } else {
        loadMoreBtn.textContent =
          "Show more (" + (staticCards.length - revealedCount) + " remaining)";
      }
    }
  }

  if (staticCards.length > pageSize) {
    for (var i = pageSize; i < staticCards.length; i++) {
      staticCards[i].hidden = true;
    }
    revealedCount = pageSize;
    loadMoreBtn = document.createElement("button");
    loadMoreBtn.type = "button";
    loadMoreBtn.className = "md-page-btn";
    loadMoreBtn.style.margin = "1rem auto 0";
    loadMoreBtn.textContent =
      "Show more (" + (staticCards.length - revealedCount) + " remaining)";
    loadMoreBtn.addEventListener("click", revealNextBatch);
    feed.insertAdjacentElement("afterend", loadMoreBtn);
  }

  if (!searchInput) return;

  function getSearchIndexUrl() {
    var explicit = root.getAttribute("data-search-index");
    if (explicit) return explicit;
    var base = root.getAttribute("data-baseurl") || "";
    return base.replace(/\/$/, "") + "/search-index.json";
  }

  function resolveSiteUrl(relPath) {
    if (!relPath) return "#";
    if (/^https?:\/\//i.test(relPath)) return relPath;
    var indexUrl = getSearchIndexUrl();
    var prefix = indexUrl.replace(/\/?search-index\.json(?:[?#].*)?$/, "");
    if (!prefix || prefix === "/") return relPath;
    return prefix + (relPath.charAt(0) === "/" ? relPath : "/" + relPath);
  }

  var searchIndexPromise = null;
  var resultsContainer = document.createElement("div");
  resultsContainer.className = "md-feed";
  resultsContainer.hidden = true;
  feed.insertAdjacentElement("afterend", resultsContainer);

  function loadSearchIndex() {
    if (!searchIndexPromise) {
      searchIndexPromise = fetch(getSearchIndexUrl())
        .then(function (r) {
          if (!r.ok) {
            throw new Error("HTTP " + r.status);
          }
          return r.json();
        })
        .then(function (data) {
          return Array.isArray(data) ? data : [];
        });
    }
    return searchIndexPromise;
  }

  function escHtml(str) {
    return String(str || "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }

  function clearSearch() {
    searchInput.value = "";
    resultsContainer.hidden = true;
    resultsContainer.innerHTML = "";
    feed.hidden = false;
    if (pagination) pagination.hidden = false;
    if (loadMoreBtn && revealedCount < staticCards.length) {
      loadMoreBtn.hidden = false;
    }
    try {
      var u = new URL(window.location.href);
      if (u.searchParams.has("q")) {
        u.searchParams.delete("q");
        window.history.replaceState(null, "", u.pathname + u.search + u.hash);
      }
    } catch (e) {}
  }

  function buildSnippet(item, terms) {
    var excerpt = item.x || item.t || "";
    var body = item.b || "";
    if (!body || !terms || !terms.length) return excerpt;

    var titleAndExcerpt = ((item.t || "") + " " + excerpt).toLowerCase();
    var bodyLower = body.toLowerCase();
    var deepIdx = -1;

    for (var i = 0; i < terms.length; i++) {
      if (titleAndExcerpt.indexOf(terms[i]) === -1) {
        var pos = bodyLower.indexOf(terms[i]);
        if (pos !== -1 && (deepIdx === -1 || pos < deepIdx)) {
          deepIdx = pos;
        }
      }
    }

    if (deepIdx === -1) return excerpt;

    var start = Math.max(0, deepIdx - 80);
    var end = Math.min(body.length, deepIdx + 160);
    var slice = body.slice(start, end).trim();
    return (start > 0 ? "…" : "") + slice + (end < body.length ? "…" : "");
  }

  function renderSearchResults(items, query, terms) {
    var statusText =
      items.length === 0
        ? 'No entries matching "' + escHtml(query) + '"'
        : items.length > 60
        ? "Showing first 60 of " +
          items.length +
          ' matches for "' +
          escHtml(query) +
          '"'
        : items.length +
          (items.length === 1 ? " match" : " matches") +
          ' for "' +
          escHtml(query) +
          '"';

    var html = [
      '<div class="md-search-status">' +
        "<span>" +
        statusText +
        "</span>" +
        '<button type="button" class="md-search-clear" data-clear-search>Clear</button>' +
        "</div>",
    ];

    var limit = Math.min(items.length, 60);
    for (var i = 0; i < limit; i++) {
      var it = items[i];
      var href = resolveSiteUrl(it.u);
      var meta = [it.sn, it.a ? "@" + it.a : "", it.d]
        .filter(Boolean)
        .join(" · ");
      var tagsHtml = "";
      if (Array.isArray(it.g) && it.g.length) {
        tagsHtml =
          '<div class="md-tags">' +
          it.g
            .map(function (t) {
              return '<span class="md-tag">#' + escHtml(t) + "</span>";
            })
            .join("") +
          "</div>";
      }
      html.push(
        '<article class="md-card">' +
          '<div class="md-card-header">' +
          '<div class="md-meta-stack">' +
          '<span class="md-submeta">' +
          escHtml(meta) +
          "</span>" +
          "</div>" +
          '<span class="md-kind-badge">' +
          escHtml(it.k || "note") +
          "</span>" +
          "</div>" +
          (it.xt
            ? '<h2 class="md-card-title"><a href="' +
              escHtml(href) +
              '">' +
              escHtml(it.t) +
              "</a></h2>"
            : "") +
          '<div class="md-card-body"><p>' +
          escHtml(buildSnippet(it, terms)) +
          "</p></div>" +
          '<div class="md-card-footer">' +
          tagsHtml +
          '<a href="' +
          escHtml(href) +
          '">Open entry →</a>' +
          "</div>" +
          "</article>"
      );
    }

    resultsContainer.innerHTML = html.join("");
  }

  function runSearch() {
    var rawQuery = searchInput.value.trim();
    if (!rawQuery) {
      clearSearch();
      return;
    }

    var terms = rawQuery.toLowerCase().split(/\s+/).filter(Boolean);
    var spaceFilter = (feed.getAttribute("data-space") || "").toLowerCase();
    var kindFilter = (feed.getAttribute("data-kind") || "").toLowerCase();
    var tagFilter = (feed.getAttribute("data-tag") || "").toLowerCase();

    try {
      var u = new URL(window.location.href);
      u.searchParams.set("q", rawQuery);
      window.history.replaceState(null, "", u.pathname + u.search + u.hash);
    } catch (e) {}

    loadSearchIndex()
      .then(function (records) {
        var matches = records.filter(function (r) {
          if (spaceFilter && String(r.s || "").toLowerCase() !== spaceFilter) {
            return false;
          }
          if (kindFilter && String(r.k || "").toLowerCase() !== kindFilter) {
            return false;
          }
          if (tagFilter) {
            var tags = Array.isArray(r.g) ? r.g : [];
            var hasTag = tags.some(function (t) {
              return String(t || "").toLowerCase() === tagFilter;
            });
            if (!hasTag) return false;
          }

          var hay = [
            r.t || "",
            r.x || "",
            r.b || "",
            r.l || "",
            r.sn || "",
            r.a || "",
            Array.isArray(r.g) ? r.g.join(" ") : "",
          ]
            .join(" ")
            .toLowerCase();

          for (var i = 0; i < terms.length; i++) {
            if (hay.indexOf(terms[i]) === -1) return false;
          }
          return true;
        });

        feed.hidden = true;
        if (pagination) pagination.hidden = true;
        if (loadMoreBtn) loadMoreBtn.hidden = true;
        resultsContainer.hidden = false;
        renderSearchResults(matches, rawQuery, terms);
      })
      .catch(function () {
        searchIndexPromise = null;
        feed.hidden = true;
        if (pagination) pagination.hidden = true;
        if (loadMoreBtn) loadMoreBtn.hidden = true;
        resultsContainer.hidden = false;
        resultsContainer.innerHTML =
          '<div class="md-search-status">' +
          "<span>Could not load search index.</span>" +
          '<button type="button" class="md-search-clear" data-clear-search>Clear</button>' +
          "</div>";
      });
  }

  resultsContainer.addEventListener("click", function (ev) {
    if (ev.target.closest("[data-clear-search]")) {
      clearSearch();
      searchInput.focus();
    }
  });

  var debounceTimer = null;
  searchInput.addEventListener("focus", function () {
    loadSearchIndex().catch(function () {
      searchIndexPromise = null;
    });
  });
  searchInput.addEventListener("input", function () {
    clearTimeout(debounceTimer);
    debounceTimer = setTimeout(runSearch, 120);
  });
  searchInput.addEventListener("search", runSearch);
  searchInput.addEventListener("keydown", function (ev) {
    if (ev.key === "Escape") {
      clearSearch();
    }
  });

  try {
    var initialQuery = new URL(window.location.href).searchParams.get("q");
    if (initialQuery && initialQuery.trim()) {
      searchInput.value = initialQuery.trim();
      runSearch();
    }
  } catch (e) {}
})();