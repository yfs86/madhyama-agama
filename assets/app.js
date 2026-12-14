/* ==========================================================================
   中道・中阿含經漢巴對讀 — 全站互動腳本
   ========================================================================== */
(function () {
  "use strict";

  var ROOT = document.documentElement.getAttribute("data-root") || "./";
  var KEYS = {
    theme: "ma-theme",
    fontStep: "ma-font-step",
    layout: "ma-layout",
    favorites: "ma-favorites",
    lastSutra: "ma-last-sutra",
    ttsRate: "ma-tts-rate"
  };

  function lsGet(k, fallback) {
    try {
      var v = localStorage.getItem(k);
      return v === null ? fallback : v;
    } catch (e) {
      return fallback;
    }
  }

  function lsSet(k, v) {
    try {
      localStorage.setItem(k, v);
    } catch (e) {}
  }

  function lsGetJson(k, fallback) {
    try {
      var raw = localStorage.getItem(k);
      return raw ? JSON.parse(raw) : fallback;
    } catch (e) {
      return fallback;
    }
  }

  function lsSetJson(k, obj) {
    try {
      localStorage.setItem(k, JSON.stringify(obj));
    } catch (e) {}
  }

  function escapeHtml(s) {
    return String(s || "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }

  function pad3(n) {
    var s = String(n);
    while (s.length < 3) s = "0" + s;
    return s;
  }

  var DHARMAMITRA_MAX_LEN = 180;

  function buildDharmaMitraUrls(rawText, dictQuery) {
    var clean = String(rawText || "").replace(/\s+/g, " ").trim();
    var truncated = clean.length > DHARMAMITRA_MAX_LEN;
    var clipped = truncated ? clean.slice(0, DHARMAMITRA_MAX_LEN) : clean;
    var qDict = String(dictQuery !== undefined && dictQuery !== null ? dictQuery : clipped)
      .replace(/\s+/g, " ")
      .trim()
      .slice(0, 60);
    return {
      explore: "https://dharmamitra.org/zh-hant/explore?search_target_lang=modern-chinese&search_input=" + encodeURIComponent(clipped),
      grammar: "https://dharmamitra.org/zh-hant/translate?target_lang=modern-chinese&translate_mode=explain-grammar&input_sentence=" + encodeURIComponent(clipped),
      dictionary: "https://dictionary.dharmamitra.org/?q=" + encodeURIComponent(qDict) + "&par=sa",
      clipped: clipped,
      truncated: truncated
    };
  }

  function renderExternalSearchBox(qRaw) {
    var urls = buildDharmaMitraUrls(qRaw);
    return '<a class="search-external-box" href="' + urls.explore + '" target="_blank" rel="noopener">' +
      '<div style="font-size:0.8rem;color:var(--ink-muted);margin-bottom:0.2rem;">想看《雜阿含》、巴利藏或論書怎麼說？</div>' +
      '<div style="font-weight:600;color:var(--accent);">前往 DharmaMitra Explore 跨漢巴梵藏語意檢索「' + escapeHtml(qRaw) + '」↗</div>' +
    '</a>';
  }

  // Toast helper
  var toastTimer = null;
  function showToast(msg, actionLabel, actionFn) {
    var el = document.getElementById("ma-toast");
    if (!el) {
      el = document.createElement("div");
      el.id = "ma-toast";
      el.className = "toast";
      document.body.appendChild(el);
    }
    el.innerHTML = "";
    var span = document.createElement("span");
    span.textContent = msg;
    el.appendChild(span);
    if (actionLabel && typeof actionFn === "function") {
      var btn = document.createElement("button");
      btn.type = "button";
      btn.textContent = actionLabel;
      btn.addEventListener("click", function () {
        el.classList.remove("open");
        actionFn();
      });
      el.appendChild(btn);
    }
    el.classList.add("open");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(function () {
      el.classList.remove("open");
    }, actionLabel ? 6500 : 2800);
  }

  // =========================================================================
  // Theme, Font Size, Layout
  // =========================================================================
  function applyTheme(theme) {
    document.documentElement.setAttribute("data-theme", theme);
    var btn = document.getElementById("theme-toggle-btn");
    if (btn) {
      btn.textContent = theme === "dark" ? "☀" : "☾";
      btn.setAttribute("aria-label", theme === "dark" ? "切換淺色模式" : "切換深色模式");
    }
  }

  function applyFontStep(step) {
    var clamped = Math.max(-2, Math.min(4, step));
    var px = (19 + clamped * 1.6).toFixed(2) + "px";
    document.documentElement.style.setProperty("--reading-base", px);
    lsSet(KEYS.fontStep, String(clamped));
    return clamped;
  }

  function applyLayout(mode) {
    var html = document.documentElement;
    if (mode === "stacked") {
      html.classList.remove("layout-parallel");
      html.classList.add("layout-stacked");
    } else {
      html.classList.remove("layout-stacked");
      html.classList.add("layout-parallel");
      mode = "parallel";
    }
    lsSet(KEYS.layout, mode);
    var btn = document.getElementById("layout-toggle-btn");
    if (btn) {
      var isPar = mode === "parallel";
      btn.textContent = isPar ? "上下排版" : "左右對照";
      btn.setAttribute("aria-pressed", String(isPar));
    }
  }

  // Init preferences early
  var initTheme = lsGet(KEYS.theme, "");
  if (!initTheme) {
    initTheme = window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light";
  }
  applyTheme(initTheme);

  var fontStep = parseInt(lsGet(KEYS.fontStep, "0"), 10);
  if (isNaN(fontStep)) fontStep = 0;
  applyFontStep(fontStep);

  var initLayout = lsGet(KEYS.layout, "parallel");
  applyLayout(initLayout);

  // =========================================================================
  // Search Index Cache & Global Search
  // =========================================================================
  var indexPromise = null;
  function loadSearchIndex() {
    if (!indexPromise) {
      indexPromise = fetch(ROOT + "assets/search-index.json").then(function (r) {
        if (!r.ok) throw new Error("Failed to load search index");
        return r.json();
      });
    }
    return indexPromise;
  }

  function normalizeToTrad(q) {
    return (q || "").trim();
  }

  function openSearchOverlay() {
    var ov = document.getElementById("search-overlay");
    if (!ov) return;
    ov.classList.add("open");
    var input = document.getElementById("search-input");
    if (input) {
      setTimeout(function () { input.focus(); input.select(); }, 30);
    }
    loadSearchIndex().catch(function () {});
  }

  function closeSearchOverlay() {
    var ov = document.getElementById("search-overlay");
    if (ov) ov.classList.remove("open");
  }

  function runGlobalSearch(rawQuery) {
    var resultsEl = document.getElementById("search-results");
    if (!resultsEl) return;
    var qRaw = (rawQuery || "").trim();
    if (!qRaw) {
      resultsEl.innerHTML = '<div class="search-hint">可輸入經號（如 <span class="mono">98</span>、<span class="mono">MA221</span>）、巴利對應經號（如 <span class="mono">MN10</span>、<span class="mono">MN 63</span>、<span class="mono">AN 7.68</span>），或繁體中文關鍵字（如「四念處」「毒箭」）。</div>';
      return;
    }

    loadSearchIndex().then(function (items) {
      var hits = [];
      var qUpper = qRaw.toUpperCase().replace(/\s+/g, "");
      var qTrad = normalizeToTrad(qRaw);

      // 1. Direct MA number match
      var maMatch = qUpper.match(/^(?:MA)?0*(\d{1,3})$/);
      if (maMatch) {
        var targetNum = parseInt(maMatch[1], 10);
        if (targetNum >= 1 && targetNum <= 222) {
          for (var i = 0; i < items.length; i++) {
            if (items[i].num === targetNum) {
              hits.push({ item: items[i], snippet: items[i].incipit, matchType: "經號", hl: "" });
              break;
            }
          }
        }
      }

      // 2. Pali parallel ID match (e.g., MN10, MN 63, AN7.68, DN22, SN56.11)
      var paliMatch = qUpper.match(/^(MN|DN|SN|AN|ITI|UD|DHP|SNP)\s*(\d+(?:\.\d+)?)$/);
      if (paliMatch) {
        var normPali = (paliMatch[1] + paliMatch[2]).toUpperCase();
        for (var j = 0; j < items.length; j++) {
          var pArr = items[j].pali || [];
          var matchedPali = null;
          for (var k = 0; k < pArr.length; k++) {
            if (pArr[k].toUpperCase().replace(/\s+/g, "") === normPali ||
                pArr[k].toUpperCase().replace(/\s+/g, "").indexOf(normPali) === 0) {
              matchedPali = pArr[k];
              break;
            }
          }
          if (matchedPali) {
            hits.push({ item: items[j], snippet: items[j].incipit, matchType: "南傳 " + matchedPali, hl: "" });
          }
        }
      }

      // 3. Chinese text search (2+ chars, or 1 char if explicit title match)
      if (qTrad.length >= 2 || (qTrad.length === 1 && hits.length === 0)) {
        var seenIds = Object.create(null);
        for (var h = 0; h < hits.length; h++) seenIds[hits[h].item.id] = true;

        for (var m = 0; m < items.length; m++) {
          var it = items[m];
          if (seenIds[it.id]) continue;
          var score = 0;
          var snippet = "";
          if (it.title.indexOf(qTrad) !== -1) {
            score += 100;
            snippet = it.incipit;
          }
          var idxV = it.vText ? it.vText.indexOf(qTrad) : -1;
          if (idxV !== -1) {
            score += 40;
            var sStart = Math.max(0, idxV - 24);
            snippet = (sStart > 0 ? "⋯" : "") + it.vText.slice(sStart, idxV + qTrad.length + 46) + "⋯";
          }
          var idxO = it.text ? it.text.indexOf(qTrad) : -1;
          if (idxO !== -1) {
            score += 20;
            if (!snippet) {
              var oStart = Math.max(0, idxO - 24);
              snippet = (oStart > 0 ? "⋯" : "") + it.text.slice(oStart, idxO + qTrad.length + 46) + "⋯";
            }
          }
          if (score > 0) {
            seenIds[it.id] = true;
            hits.push({ item: it, snippet: snippet, matchType: idxV !== -1 ? "白話/原文" : "原文", hl: qTrad, score: score });
          }
        }
      }

      hits.sort(function (a, b) {
        return (b.score || 1000) - (a.score || 1000);
      });

      if (hits.length === 0) {
        resultsEl.innerHTML = '<div class="search-hint">沒有找到「' + escapeHtml(qRaw) + '」的相關結果。請試試其他關鍵字、經號（1–222）或南傳編號（如 MN10）。</div>' + renderExternalSearchBox(qRaw);
        return;
      }

      var total = hits.length;
      var shown = hits.slice(0, 30);
      var html = '<div class="search-hint">找到 ' + total + ' 筆結果' + (total > 30 ? '（顯示前 30 筆）' : '') + '：</div>';
      for (var r = 0; r < shown.length; r++) {
        var hit = shown[r];
        var it = hit.item;
        var href = ROOT + "sutras/" + it.id + ".html" + (hit.hl ? "?hl=" + encodeURIComponent(hit.hl) : "");
        var snipHtml = escapeHtml(hit.snippet);
        if (hit.hl) {
          var safeHl = escapeHtml(hit.hl);
          snipHtml = snipHtml.split(safeHl).join("<mark>" + safeHl + "</mark>");
        }
        var paliBadges = (it.pali || []).slice(0, 2).map(function (p) {
          return '<span class="badge badge-pali">' + escapeHtml(p) + '</span>';
        }).join(" ");
        html +=
          '<a class="search-result-item" href="' + href + '">' +
            '<div style="display:flex;flex-wrap:wrap;align-items:center;gap:0.4rem;margin-bottom:0.25rem;">' +
              '<span class="mono" style="color:var(--accent);font-weight:700;">' + it.id + '</span>' +
              '<strong>第 ' + it.num + ' 經・' + escapeHtml(it.title) + '</strong>' +
              '<span class="badge">卷' + it.juan + '</span>' +
              (it.hasVernacular ? '<span class="badge badge-vernacular">白話</span>' : '') +
              paliBadges +
            '</div>' +
            '<div style="font-size:0.85rem;color:var(--ink-soft);">' + snipHtml + '</div>' +
          '</a>';
      }
      html += renderExternalSearchBox(qRaw);
      resultsEl.innerHTML = html;
    }).catch(function () {
      resultsEl.innerHTML = '<div class="search-hint">搜尋索引載入失敗，請確認以靜態伺服器（如 server.ps1）開啟網站。</div>';
    });
  }

  // =========================================================================
  // Random Sutra Navigation
  // =========================================================================
  function goToRandomSutra() {
    var num = Math.floor(Math.random() * 222) + 1;
    window.location.href = ROOT + "sutras/MA" + pad3(num) + ".html";
  }

  // =========================================================================
  // Favorites & Continue Reading
  // =========================================================================
  function getFavorites() {
    return lsGetJson(KEYS.favorites, []);
  }

  function toggleFavorite(sutraInfo) {
    var list = getFavorites();
    var idx = -1;
    for (var i = 0; i < list.length; i++) {
      if (list[i].id === sutraInfo.id) { idx = i; break; }
    }
    var added = false;
    if (idx !== -1) {
      list.splice(idx, 1);
    } else {
      list.unshift({
        id: sutraInfo.id,
        num: sutraInfo.num,
        title: sutraInfo.title,
        juan: sutraInfo.juan
      });
      added = true;
    }
    lsSetJson(KEYS.favorites, list);
    return added;
  }

  // =========================================================================
  // Homepage Hydration (Daily Sutra, Continue Reading, Favorites, Jump Form)
  // =========================================================================
  function initHomePage() {
    var dailyCard = document.getElementById("daily-sutra-card");
    if (!dailyCard) return;

    // Daily sutra deterministic selection
    var now = new Date();
    var dateKey = now.getFullYear() * 10000 + (now.getMonth() + 1) * 100 + now.getDate();
    // Prefer featured vernacular sutras on odd/even or rotate across all 222 cleanly
    var dailyNum = ((dateKey * 37) % 222) + 1;

    loadSearchIndex().then(function (items) {
      var daily = null;
      for (var i = 0; i < items.length; i++) {
        if (items[i].num === dailyNum) { daily = items[i]; break; }
      }
      if (!daily && items.length) daily = items[0];
      if (daily) {
        var paliTags = (daily.pali || []).slice(0, 3).map(function (p) {
          return '<span class="badge badge-pali">' + escapeHtml(p) + '</span>';
        }).join(" ");
        dailyCard.innerHTML =
          '<div>' +
            '<span class="daily-badge">今日的一經・' + now.getFullYear() + '/' + (now.getMonth() + 1) + '/' + now.getDate() + '</span>' +
            '<h3 class="daily-title">第 ' + daily.num + ' 經《' + escapeHtml(daily.title) + '》</h3>' +
            '<div class="daily-meta">卷第 ' + daily.juan + ' ・ ' + escapeHtml(daily.pinName) + ' ' + paliTags + '</div>' +
            '<p class="daily-incipit">' + escapeHtml(daily.incipit) + '</p>' +
          '</div>' +
          '<div><a class="btn btn-primary" href="' + ROOT + 'sutras/' + daily.id + '.html">立即閱讀 →</a></div>';
      }
    }).catch(function () {});

    // Continue reading & Favorites
    var personalWrap = document.getElementById("home-personal");
    var last = lsGetJson(KEYS.lastSutra, null);
    var favs = getFavorites();
    if (personalWrap && (last || favs.length > 0)) {
      var html = '<div class="grid-2">';
      if (last && last.id) {
        html +=
          '<div class="card">' +
            '<div class="daily-badge">繼續上次的閱讀</div>' +
            '<h3 style="margin:0.2rem 0 0.3rem;">第 ' + last.num + ' 經《' + escapeHtml(last.title) + '》</h3>' +
            '<p style="margin:0 0 0.85rem;font-family:var(--font-sans);font-size:0.86rem;color:var(--ink-muted);">上次閱讀進度約 ' + (last.scrollPct || 0) + '%</p>' +
            '<a class="btn btn-primary" href="' + ROOT + 'sutras/' + last.id + '.html">繼續閱讀 →</a>' +
          '</div>';
      }
      if (favs.length > 0) {
        var favItems = favs.slice(0, 6).map(function (f) {
          return '<a class="fav-item" href="' + ROOT + 'sutras/' + f.id + '.html">' +
            '<span><strong>' + f.id + '</strong> ' + escapeHtml(f.title) + '</span>' +
            '<span class="badge">卷' + f.juan + '</span>' +
          '</a>';
        }).join("");
        html +=
          '<div class="card">' +
            '<div class="daily-badge">我的收藏（' + favs.length + '）</div>' +
            '<div style="display:grid;gap:0.45rem;margin-top:0.4rem;">' + favItems + '</div>' +
          '</div>';
      }
      html += '</div>';
      personalWrap.innerHTML = html;
      personalWrap.hidden = false;
    }

    // Jump form
    var jumpForm = document.getElementById("jump-sutra-form");
    if (jumpForm) {
      jumpForm.addEventListener("submit", function (e) {
        e.preventDefault();
        var input = document.getElementById("jump-sutra-num");
        var n = parseInt(input ? input.value : "", 10);
        if (isNaN(n) || n < 1 || n > 222) {
          showToast("請輸入 1 到 222 之間的經號");
          return;
        }
        window.location.href = ROOT + "sutras/MA" + pad3(n) + ".html";
      });
    }
  }

  // =========================================================================
  // Sutra Reading Page Features
  // =========================================================================
  var ttsActive = false;
  var ttsPaused = false;
  var ttsNodes = [];
  var ttsIndex = 0;

  function stopTts() {
    ttsActive = false;
    ttsPaused = false;
    if ("speechSynthesis" in window) {
      window.speechSynthesis.cancel();
    }
    for (var i = 0; i < ttsNodes.length; i++) {
      ttsNodes[i].classList.remove("tts-active");
    }
    var btn = document.getElementById("tts-btn");
    if (btn) btn.textContent = "🔊 朗讀本經";
    var bar = document.getElementById("floating-tts");
    if (bar) bar.classList.remove("active");
  }

  function speakNext() {
    if (!ttsActive || ttsIndex >= ttsNodes.length) {
      stopTts();
      return;
    }
    for (var i = 0; i < ttsNodes.length; i++) {
      ttsNodes[i].classList.remove("tts-active");
    }
    var el = ttsNodes[ttsIndex];
    el.classList.add("tts-active");
    el.scrollIntoView({ behavior: "smooth", block: "center" });

    var text = (el.innerText || el.textContent || "").trim();
    if (!text) {
      ttsIndex++;
      speakNext();
      return;
    }

    var utter = new SpeechSynthesisUtterance(text);
    utter.lang = "zh-TW";
    var rate = parseFloat(lsGet(KEYS.ttsRate, "1.0"));
    utter.rate = isNaN(rate) ? 1.0 : rate;
    utter.onend = function () {
      if (ttsActive) {
        ttsIndex++;
        speakNext();
      }
    };
    utter.onerror = function () {
      stopTts();
    };
    window.speechSynthesis.speak(utter);
  }

  function initSutraPage() {
    var sutraMetaEl = document.getElementById("sutra-meta-data");
    if (!sutraMetaEl) return;

    var sutraInfo = {
      id: sutraMetaEl.getAttribute("data-id"),
      num: parseInt(sutraMetaEl.getAttribute("data-num"), 10),
      title: sutraMetaEl.getAttribute("data-title"),
      juan: parseInt(sutraMetaEl.getAttribute("data-juan"), 10),
      cbeta: sutraMetaEl.getAttribute("data-cbeta"),
      prevUrl: sutraMetaEl.getAttribute("data-prev"),
      nextUrl: sutraMetaEl.getAttribute("data-next")
    };

    // Layout toggle
    var layoutBtn = document.getElementById("layout-toggle-btn");
    if (layoutBtn) {
      layoutBtn.addEventListener("click", function () {
        var cur = lsGet(KEYS.layout, "parallel");
        applyLayout(cur === "parallel" ? "stacked" : "parallel");
      });
    }

    // Favorite button
    var favBtn = document.getElementById("fav-btn");
    function refreshFavBtn() {
      if (!favBtn) return;
      var favs = getFavorites();
      var isFav = favs.some(function (f) { return f.id === sutraInfo.id; });
      favBtn.setAttribute("aria-pressed", String(isFav));
      favBtn.textContent = isFav ? "★ 已收藏" : "☆ 收藏";
      if (isFav) favBtn.classList.add("active"); else favBtn.classList.remove("active");
    }
    refreshFavBtn();
    if (favBtn) {
      favBtn.addEventListener("click", function () {
        var added = toggleFavorite(sutraInfo);
        refreshFavBtn();
        showToast(added ? "已加入收藏清單" : "已從收藏清單移除");
      });
    }

    // Reading progress bar & scroll persistence
    var progBar = document.getElementById("reading-progress");
    var prevSaved = lsGetJson(KEYS.lastSutra, null);
    if (prevSaved && prevSaved.id === sutraInfo.id && prevSaved.scrollPct >= 10 && prevSaved.scrollPct <= 92) {
      showToast("上次讀到約 " + prevSaved.scrollPct + "% 的位置", "跳回該處", function () {
        var maxScroll = document.documentElement.scrollHeight - window.innerHeight;
        window.scrollTo({ top: Math.round((prevSaved.scrollPct / 100) * maxScroll), behavior: "smooth" });
      });
    }

    var saveTick = null;
    function updateProgress() {
      var docH = document.documentElement.scrollHeight - window.innerHeight;
      var pct = docH > 0 ? Math.min(100, Math.max(0, Math.round((window.scrollY / docH) * 100))) : 0;
      if (progBar) progBar.style.width = pct + "%";
      clearTimeout(saveTick);
      saveTick = setTimeout(function () {
        lsSetJson(KEYS.lastSutra, {
          id: sutraInfo.id,
          num: sutraInfo.num,
          title: sutraInfo.title,
          scrollPct: pct,
          ts: Date.now()
        });
      }, 250);
    }
    window.addEventListener("scroll", updateProgress, { passive: true });
    updateProgress();

    // Search highlight param (?hl=...) using safe DOM text-node walking
    try {
      var params = new URLSearchParams(window.location.search);
      var hl = params.get("hl");
      if (hl) {
        var panes = document.querySelectorAll(".pane-body p");
        var firstTarget = null;
        for (var p = 0; p < panes.length; p++) {
          if (panes[p].textContent.indexOf(hl) === -1) continue;
          var walker = document.createTreeWalker(panes[p], NodeFilter.SHOW_TEXT, null);
          var textNodes = [];
          var tn;
          while ((tn = walker.nextNode())) {
            if (tn.nodeValue && tn.nodeValue.indexOf(hl) !== -1) {
              textNodes.push(tn);
            }
          }
          for (var t = 0; t < textNodes.length; t++) {
            var node = textNodes[t];
            var parts = node.nodeValue.split(hl);
            var frag = document.createDocumentFragment();
            for (var k = 0; k < parts.length; k++) {
              if (parts[k]) frag.appendChild(document.createTextNode(parts[k]));
              if (k < parts.length - 1) {
                var mark = document.createElement("mark");
                mark.style.background = "var(--highlight)";
                mark.style.padding = "0 2px";
                mark.textContent = hl;
                frag.appendChild(mark);
                if (!firstTarget) firstTarget = mark;
              }
            }
            node.parentNode.replaceChild(frag, node);
          }
          if (!firstTarget) firstTarget = panes[p];
          if (firstTarget) {
            firstTarget.scrollIntoView({ behavior: "smooth", block: "center" });
            break;
          }
        }
      }
    } catch (e) {}

    // Glossary inline popover
    var popEl = document.getElementById("glossary-popover");
    var glossaryMapPromise = null;
    function getGlossaryMap() {
      if (!glossaryMapPromise) {
        glossaryMapPromise = fetch(ROOT + "assets/glossary.json").then(function (r) { return r.json(); }).then(function (data) {
          var m = Object.create(null);
          var terms = data.terms || [];
          for (var i = 0; i < terms.length; i++) m[terms[i].term] = terms[i];
          return m;
        });
      }
      return glossaryMapPromise;
    }

    document.addEventListener("click", function (e) {
      var trigger = e.target.closest ? e.target.closest(".gloss-term") : null;
      if (trigger && popEl) {
        e.stopPropagation();
        var termKey = trigger.getAttribute("data-term");
        getGlossaryMap().then(function (gMap) {
          var entry = gMap[termKey];
          if (!entry) return;
          var primaryTerm = entry.term.split(/[（\/]/)[0].trim();
          var paliFirst = entry.pali ? entry.pali.split("/")[0].trim() : "";
          var dmUrls = buildDharmaMitraUrls(paliFirst ? (primaryTerm + " " + paliFirst) : primaryTerm, paliFirst || primaryTerm);
          popEl.innerHTML =
            '<div class="popover-head">' +
              '<span class="popover-title">' + escapeHtml(entry.term) + '</span>' +
              '<button type="button" class="icon-btn" id="close-popover-btn" aria-label="關閉">✕</button>' +
            '</div>' +
            (entry.pali ? '<div class="popover-pali">' + escapeHtml(entry.pali) + '</div>' : '') +
            '<div style="margin-bottom:0.55rem;">' + escapeHtml(entry.short) + '</div>' +
            '<a href="' + ROOT + 'glossary/index.html#' + encodeURIComponent(entry.term) + '">在詞彙表查看完整解析 →</a>' +
            '<div class="popover-ext-links">' +
              '<a href="' + dmUrls.explore + '" target="_blank" rel="noopener">🔍 在 DharmaMitra 探索跨藏用法 ↗</a>' +
              '<a href="' + dmUrls.dictionary + '" target="_blank" rel="noopener">📚 查 MITRA 梵／藏詞典 ↗</a>' +
            '</div>';
          popEl.classList.add("open");

          var rect = trigger.getBoundingClientRect();
          var top = rect.bottom + 8;
          var left = Math.min(rect.left, window.innerWidth - 360);
          if (left < 12) left = 12;
          if (top + 265 > window.innerHeight) {
            top = Math.max(12, rect.top - 255);
          }
          popEl.style.top = top + "px";
          popEl.style.left = left + "px";

          var closeB = document.getElementById("close-popover-btn");
          if (closeB) closeB.addEventListener("click", function () { popEl.classList.remove("open"); });
        }).catch(function () {});
        return;
      }
      if (popEl && popEl.classList.contains("open") && !e.target.closest("#glossary-popover")) {
        popEl.classList.remove("open");
      }
    });

    // Floating cross-canon selection toolbar in #original-pane
    var origPane = document.querySelector("#original-pane .pane-body");
    if (origPane) {
      var selBar = document.createElement("div");
      selBar.id = "selection-toolbar";
      selBar.className = "selection-toolbar";
      selBar.setAttribute("role", "toolbar");
      selBar.setAttribute("aria-label", "跨典對照工具列");
      document.body.appendChild(selBar);

      function hideSelectionToolbar() {
        selBar.classList.remove("open");
      }

      function updateSelectionToolbar() {
        var sel = window.getSelection ? window.getSelection() : null;
        if (!sel || sel.isCollapsed || sel.rangeCount === 0) {
          hideSelectionToolbar();
          return;
        }
        var range = sel.getRangeAt(0);
        if (!origPane.contains(range.commonAncestorContainer)) {
          hideSelectionToolbar();
          return;
        }
        var clean = sel.toString().replace(/\s+/g, " ").trim();
        if (clean.length < 2) {
          hideSelectionToolbar();
          return;
        }
        var urls = buildDharmaMitraUrls(clean);
        selBar.innerHTML =
          '<a href="' + urls.explore + '" target="_blank" rel="noopener">🔍 跨典找平行段</a>' +
          '<a href="' + urls.grammar + '" target="_blank" rel="noopener">📖 語法／深究</a>' +
          '<a href="' + urls.dictionary + '" target="_blank" rel="noopener">📚 查梵藏詞典</a>' +
          (urls.truncated ? '<span class="sel-note" title="選取文字超過 180 字，已自動截取前 180 字帶入">前180字</span>' : '');
        selBar.classList.add("open");

        var rect = range.getBoundingClientRect();
        var barW = selBar.offsetWidth;
        var barH = selBar.offsetHeight;
        var top = rect.top - barH - 10;
        if (rect.top < barH + 16) {
          top = rect.bottom + 10;
        }
        var left = rect.left + (rect.width / 2) - (barW / 2);
        var maxLeft = Math.max(12, window.innerWidth - barW - 12);
        if (left < 12) left = 12;
        if (left > maxLeft) left = maxLeft;
        selBar.style.top = Math.round(top) + "px";
        selBar.style.left = Math.round(left) + "px";

        if (urls.truncated) {
          var links = selBar.querySelectorAll("a");
          for (var li = 0; li < links.length; li++) {
            links[li].addEventListener("click", function () {
              showToast("選取超過 180 字，已截取前 180 字帶入 DharmaMitra");
            });
          }
        }
      }

      origPane.addEventListener("mouseup", function () {
        setTimeout(updateSelectionToolbar, 10);
      });
      origPane.addEventListener("touchend", function () {
        setTimeout(updateSelectionToolbar, 10);
      });
      document.addEventListener("mousedown", function (e) {
        if (!e.target.closest || !e.target.closest("#selection-toolbar")) {
          hideSelectionToolbar();
        }
      });
      window.addEventListener("scroll", hideSelectionToolbar, { passive: true });
    }

    // Web Speech API TTS
    var ttsBtn = document.getElementById("tts-btn");
    var speedBtns = document.querySelectorAll(".tts-speed button");
    var curRate = lsGet(KEYS.ttsRate, "1.0");
    for (var s = 0; s < speedBtns.length; s++) {
      if (speedBtns[s].getAttribute("data-rate") === curRate) speedBtns[s].classList.add("active");
      speedBtns[s].addEventListener("click", function () {
        var r = this.getAttribute("data-rate");
        lsSet(KEYS.ttsRate, r);
        for (var k = 0; k < speedBtns.length; k++) speedBtns[k].classList.remove("active");
        this.classList.add("active");
      });
    }

    if (ttsBtn) {
      ttsBtn.addEventListener("click", function () {
        if (!("speechSynthesis" in window)) {
          showToast("此瀏覽器不支援語音朗讀功能");
          return;
        }
        if (ttsActive) {
          stopTts();
          return;
        }
        var vNodes = document.querySelectorAll("#vernacular-pane .pane-body p");
        var oNodes = document.querySelectorAll("#original-pane .pane-body p");
        ttsNodes = [];
        for (var i = 0; i < oNodes.length; i++) ttsNodes.push(oNodes[i]);
        for (var j = 0; j < vNodes.length; j++) ttsNodes.push(vNodes[j]);
        if (ttsNodes.length === 0) return;

        ttsActive = true;
        ttsPaused = false;
        ttsIndex = 0;
        ttsBtn.textContent = "⏹ 停止朗讀";
        var bar = document.getElementById("floating-tts");
        if (bar) bar.classList.add("active");
        speakNext();
      });
    }

    var floatPause = document.getElementById("tts-pause-btn");
    var floatStop = document.getElementById("tts-stop-btn");
    if (floatPause) {
      floatPause.addEventListener("click", function () {
        if (!("speechSynthesis" in window)) return;
        if (ttsPaused) {
          window.speechSynthesis.resume();
          ttsPaused = false;
          floatPause.textContent = "暫停";
        } else {
          window.speechSynthesis.pause();
          ttsPaused = true;
          floatPause.textContent = "繼續";
        }
      });
    }
    if (floatStop) {
      floatStop.addEventListener("click", stopTts);
    }

    // Citation & Share
    var citationText = "《中阿含經》卷第" + sutraInfo.juan + "〈第" + sutraInfo.num + "經 " + sutraInfo.title + "〉（CBETA, " + sutraInfo.cbeta + "）";
    var copyCiteBtn = document.getElementById("copy-cite-btn");
    if (copyCiteBtn) {
      copyCiteBtn.addEventListener("click", function () {
        navigator.clipboard.writeText(citationText + " " + window.location.href).then(function () {
          showToast("已複製學術引用格式");
        });
      });
    }

    var shareBtn = document.getElementById("share-btn");
    var shareOverlay = document.getElementById("share-overlay");
    if (shareBtn && shareOverlay) {
      shareBtn.addEventListener("click", function () {
        if (navigator.share && window.innerWidth < 768) {
          navigator.share({
            title: "中阿含第 " + sutraInfo.num + " 經《" + sutraInfo.title + "》",
            text: citationText,
            url: window.location.href
          }).catch(function () {});
          return;
        }
        shareOverlay.classList.add("open");
      });
    }

    var shareCopyLink = document.getElementById("share-copy-link");
    if (shareCopyLink) {
      shareCopyLink.addEventListener("click", function () {
        navigator.clipboard.writeText(window.location.href).then(function () {
          showToast("已複製經文連結");
        });
      });
    }
    var shareCopyCite = document.getElementById("share-copy-cite");
    if (shareCopyCite) {
      shareCopyCite.addEventListener("click", function () {
        navigator.clipboard.writeText(citationText + " " + window.location.href).then(function () {
          showToast("已複製引用資訊");
        });
      });
    }

    // Keyboard prev / next sutra
    document.addEventListener("keydown", function (e) {
      if (e.target && (e.target.tagName === "INPUT" || e.target.tagName === "TEXTAREA")) return;
      if (e.key === "ArrowLeft" && sutraInfo.prevUrl) {
        window.location.href = sutraInfo.prevUrl;
      } else if (e.key === "ArrowRight" && sutraInfo.nextUrl) {
        window.location.href = sutraInfo.nextUrl;
      }
    });
  }

  // =========================================================================
  // Catalog Filters (Volumes, Parallels Table, Glossary)
  // =========================================================================
  function initCatalogFilters() {
    // Volume / Pin filter pills
    var filterBtns = document.querySelectorAll("[data-filter-vernacular]");
    if (filterBtns.length) {
      for (var i = 0; i < filterBtns.length; i++) {
        filterBtns[i].addEventListener("click", function () {
          var mode = this.getAttribute("data-filter-vernacular");
          for (var k = 0; k < filterBtns.length; k++) filterBtns[k].classList.remove("active");
          this.classList.add("active");
          var rows = document.querySelectorAll("[data-has-vernacular]");
          for (var r = 0; r < rows.length; r++) {
            var hasV = rows[r].getAttribute("data-has-vernacular") === "1";
            rows[r].style.display = (mode === "only" && !hasV) ? "none" : "";
          }
        });
      }
    }

    // Parallels master table filter
    var parFilter = document.getElementById("parallels-filter-input");
    if (parFilter) {
      parFilter.addEventListener("input", function () {
        var q = normalizeToTrad(this.value).toUpperCase().trim();
        var rows = document.querySelectorAll("#parallels-tbody tr");
        var shown = 0;
        for (var i = 0; i < rows.length; i++) {
          var txt = (rows[i].getAttribute("data-search") || "").toUpperCase();
          var ok = !q || txt.indexOf(q) !== -1;
          rows[i].style.display = ok ? "" : "none";
          if (ok) shown++;
        }
        var countEl = document.getElementById("parallels-count");
        if (countEl) countEl.textContent = "顯示 " + shown + " / " + rows.length + " 經";
      });
    }

    // Glossary live search
    var glossInput = document.getElementById("glossary-filter-input");
    if (glossInput) {
      glossInput.addEventListener("input", function () {
        var q = normalizeToTrad(this.value).toLowerCase().trim();
        var sections = document.querySelectorAll("main section.section-block");
        for (var s = 0; s < sections.length; s++) {
          var cards = sections[s].querySelectorAll(".glossary-card");
          var visCount = 0;
          for (var i = 0; i < cards.length; i++) {
            var hay = (cards[i].textContent || "").toLowerCase();
            var match = !q || hay.indexOf(q) !== -1;
            cards[i].style.display = match ? "" : "none";
            if (match) visCount++;
          }
          sections[s].style.display = (!q || visCount > 0) ? "" : "none";
        }
      });
    }
  }

  // =========================================================================
  // Wire Global UI Controls on DOMContentLoaded
  // =========================================================================
  document.addEventListener("DOMContentLoaded", function () {
    // Theme toggle
    var themeBtn = document.getElementById("theme-toggle-btn");
    if (themeBtn) {
      applyTheme(document.documentElement.getAttribute("data-theme") || "light");
      themeBtn.addEventListener("click", function () {
        var next = document.documentElement.getAttribute("data-theme") === "dark" ? "light" : "dark";
        applyTheme(next);
        lsSet(KEYS.theme, next);
      });
    }

    // Font +/- buttons
    var fontDec = document.getElementById("font-dec-btn");
    var fontInc = document.getElementById("font-inc-btn");
    if (fontDec) fontDec.addEventListener("click", function () { fontStep = applyFontStep(fontStep - 1); });
    if (fontInc) fontInc.addEventListener("click", function () { fontStep = applyFontStep(fontStep + 1); });

    // Mobile drawer
    var menuToggle = document.getElementById("menu-toggle");
    var mobileDrawer = document.getElementById("mobile-drawer");
    if (menuToggle && mobileDrawer) {
      menuToggle.addEventListener("click", function () {
        mobileDrawer.classList.toggle("open");
      });
    }

    // Search modal triggers
    var searchBtn = document.getElementById("search-btn");
    var searchClose = document.getElementById("search-close-btn");
    var searchOverlay = document.getElementById("search-overlay");
    var searchInput = document.getElementById("search-input");
    if (searchBtn) searchBtn.addEventListener("click", openSearchOverlay);
    if (searchClose) searchClose.addEventListener("click", closeSearchOverlay);
    if (searchOverlay) {
      searchOverlay.addEventListener("click", function (e) {
        if (e.target === searchOverlay) closeSearchOverlay();
      });
    }
    if (searchInput) {
      var debounce = null;
      searchInput.addEventListener("input", function () {
        var val = this.value;
        clearTimeout(debounce);
        debounce = setTimeout(function () { runGlobalSearch(val); }, 120);
      });
    }

    // Share overlay close
    var shareOverlay = document.getElementById("share-overlay");
    var shareClose = document.getElementById("share-close-btn");
    if (shareClose && shareOverlay) {
      shareClose.addEventListener("click", function () { shareOverlay.classList.remove("open"); });
    }
    if (shareOverlay) {
      shareOverlay.addEventListener("click", function (e) {
        if (e.target === shareOverlay) shareOverlay.classList.remove("open");
      });
    }

    // Global random sutra buttons
    var randBtns = document.querySelectorAll("[data-random-sutra]");
    for (var i = 0; i < randBtns.length; i++) {
      randBtns[i].addEventListener("click", goToRandomSutra);
    }

    // Back to top button
    var backTop = document.getElementById("back-top-btn");
    if (backTop) {
      window.addEventListener("scroll", function () {
        if (window.scrollY > 400) backTop.classList.add("visible");
        else backTop.classList.remove("visible");
      }, { passive: true });
      backTop.addEventListener("click", function () {
        window.scrollTo({ top: 0, behavior: "smooth" });
      });
    }

    // Global keyboard shortcuts
    document.addEventListener("keydown", function (e) {
      if (e.key === "Escape") {
        closeSearchOverlay();
        if (shareOverlay) shareOverlay.classList.remove("open");
        var pop = document.getElementById("glossary-popover");
        if (pop) pop.classList.remove("open");
        var selBarEl = document.getElementById("selection-toolbar");
        if (selBarEl) selBarEl.classList.remove("open");
        if (ttsActive) stopTts();
        return;
      }
      if (e.key === "/" && !(e.target && (e.target.tagName === "INPUT" || e.target.tagName === "TEXTAREA"))) {
        e.preventDefault();
        openSearchOverlay();
      }
    });

    initHomePage();
    initSutraPage();
    initCatalogFilters();
  });
})();
