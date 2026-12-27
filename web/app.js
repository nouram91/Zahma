(function () {
  "use strict";

  const STATUS_META = {
    preparing: {
      label: "قيد التحضير",
      message: "نجهّز طلبك الحين، خلك قريب وبتتحدث الصفحة لحالها أول ما يجهز.",
      className: "status-preparing",
    },
    ready: {
      label: "طلبك جاهز!",
      message: "تفضل استلم طلبك من الكاونتر الحين.",
      className: "status-ready",
    },
    delivered: {
      label: "تم التسليم",
      message: "بالعافية! تم تسليم طلبك بنجاح.",
      className: "status-delivered",
    },
  };

  const els = {
    card: document.getElementById("card"),
    loadingView: document.getElementById("loading-view"),
    orderView: document.getElementById("order-view"),
    errorView: document.getElementById("error-view"),
    orderNumber: document.getElementById("order-number"),
    statusBadge: document.getElementById("status-badge"),
    statusText: document.getElementById("status-text"),
    statusMessage: document.getElementById("status-message"),
    stepPreparing: document.getElementById("step-preparing"),
    stepReady: document.getElementById("step-ready"),
    stepDelivered: document.getElementById("step-delivered"),
    warning: document.getElementById("connection-warning"),
    liveIndicator: document.getElementById("live-indicator"),
    lastUpdated: document.getElementById("last-updated"),
    refreshBtn: document.getElementById("refresh-btn"),
    errorTitle: document.getElementById("error-title"),
    errorMessage: document.getElementById("error-message"),
    retryBtn: document.getElementById("retry-btn"),
  };

  const params = new URLSearchParams(window.location.search);
  const token = (params.get("t") || params.get("token") || "").trim();
  const config = window.ZAHMA_CONFIG || null;
  const pollIntervalMs =
    config && Number(config.POLL_INTERVAL_MS) >= 2000
      ? Number(config.POLL_INTERVAL_MS)
      : 4000;

  let pollTimer = null;
  let lastLoadedOrder = null;
  let previousStatus = null;
  let isFetching = false;

  function showOnly(viewEl) {
    els.loadingView.classList.add("hidden");
    els.orderView.classList.add("hidden");
    els.errorView.classList.add("hidden");
    viewEl.classList.remove("hidden");
  }

  function showError(title, message) {
    els.card.classList.remove("is-ready");
    els.errorTitle.textContent = title;
    els.errorMessage.textContent = message;
    showOnly(els.errorView);
  }

  function isConfigValid(cfg) {
    if (!cfg || typeof cfg.SUPABASE_URL !== "string" || typeof cfg.SUPABASE_ANON_KEY !== "string") {
      return false;
    }
    const url = cfg.SUPABASE_URL.trim();
    const key = cfg.SUPABASE_ANON_KEY.trim();
    if (!url || !key) return false;
    if (url.includes("YOUR_PROJECT_REF") || key.includes("YOUR_SUPABASE_ANON")) {
      return false;
    }
    return url.startsWith("https://") || url.startsWith("http://");
  }

  function formatRiyadhTime(date) {
    try {
      return new Intl.DateTimeFormat("ar-SA", {
        timeZone: "Asia/Riyadh",
        hour: "numeric",
        minute: "2-digit",
        second: "2-digit",
      }).format(date);
    } catch (_err) {
      return date.toLocaleTimeString();
    }
  }

  function updateStepper(status) {
    [els.stepPreparing, els.stepReady, els.stepDelivered].forEach((el) => {
      el.classList.remove("is-active", "is-ready-active", "is-done", "is-delivered-done");
    });

    if (status === "preparing") {
      els.stepPreparing.classList.add("is-active");
    } else if (status === "ready") {
      els.stepPreparing.classList.add("is-done");
      els.stepReady.classList.add("is-ready-active");
    } else if (status === "delivered") {
      els.stepPreparing.classList.add("is-delivered-done");
      els.stepReady.classList.add("is-delivered-done");
      els.stepDelivered.classList.add("is-delivered-done");
    }
  }

  function renderOrder(order) {
    const meta = STATUS_META[order.status] || STATUS_META.preparing;

    lastLoadedOrder = order;
    els.orderNumber.textContent = String(order.order_number);
    els.statusBadge.className = "status-badge " + meta.className;
    els.statusText.textContent = meta.label;
    els.statusMessage.textContent = meta.message;
    els.warning.classList.add("hidden");
    els.lastUpdated.textContent = "آخر تحديث: " + formatRiyadhTime(new Date());
    els.card.classList.toggle("is-ready", order.status === "ready");
    updateStepper(order.status);

    document.title = `زحمة — طلب #${order.order_number} (${meta.label})`;

    if (previousStatus !== "ready" && order.status === "ready" && "vibrate" in navigator) {
      try {
        navigator.vibrate([200, 100, 200]);
      } catch (_err) {
        // Ignore if browser blocks vibration
      }
    }
    previousStatus = order.status;

    if (order.status === "delivered") {
      stopPolling();
      els.liveIndicator.classList.add("is-paused");
      els.liveIndicator.lastChild.textContent = " اكتمل الطلب";
    } else {
      els.liveIndicator.classList.remove("is-paused");
      els.liveIndicator.lastChild.textContent = " يتحدث تلقائياً";
    }

    showOnly(els.orderView);
  }

  function stopPolling() {
    if (pollTimer !== null) {
      window.clearInterval(pollTimer);
      pollTimer = null;
    }
  }

  function startPolling() {
    stopPolling();
    pollTimer = window.setInterval(() => {
      if (document.visibilityState === "visible") {
        fetchStatus(false);
      }
    }, pollIntervalMs);
  }

  async function fetchStatus(isManual) {
    if (isFetching) return;
    isFetching = true;
    els.refreshBtn.disabled = true;
    els.retryBtn.disabled = true;

    const baseUrl = config.SUPABASE_URL.replace(/\/+$/, "");
    const endpoint = baseUrl + "/rest/v1/rpc/get_order_status_by_token";

    try {
      const response = await fetch(endpoint, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          apikey: config.SUPABASE_ANON_KEY,
          Authorization: "Bearer " + config.SUPABASE_ANON_KEY,
        },
        body: JSON.stringify({ p_token: token }),
        cache: "no-store",
      });

      if (!response.ok) {
        throw new Error("HTTP " + response.status);
      }

      const rows = await response.json();
      if (!Array.isArray(rows) || rows.length === 0) {
        stopPolling();
        showError("ما لقينا هذا الطلب", "تأكد إنك مسحت رمز QR الصحيح أو اطلب من الكاشير يعرضه لك مرة ثانية.");
        return;
      }

      const row = rows[0];
      if (typeof row.order_number !== "number" || typeof row.status !== "string") {
        throw new Error("Invalid RPC payload");
      }

      renderOrder({ order_number: row.order_number, status: row.status });
    } catch (_err) {
      if (lastLoadedOrder && !isManual) {
        els.warning.classList.remove("hidden");
      } else if (lastLoadedOrder && isManual) {
        els.warning.classList.remove("hidden");
        showOnly(els.orderView);
      } else {
        showError(
          "ما قدرنا نتصل بالإنترنت",
          "تأكد من اتصال الجوال بالإنترنت وحاول مرة ثانية."
        );
      }
    } finally {
      isFetching = false;
      els.refreshBtn.disabled = false;
      els.retryBtn.disabled = false;
    }
  }

  function init() {
    if (!token) {
      showError("رابط الطلب ناقص", "امسح رمز QR من شاشة الكاشير عشان تفتح صفحة طلبك.");
      return;
    }

    if (!isConfigValid(config)) {
      showError(
        "الصفحة مو مهيأة بعد",
        "يلزم إعداد ملف web/config.js برابط Supabase والمفتاح العام (anon/publishable)."
      );
      return;
    }

    els.refreshBtn.addEventListener("click", () => fetchStatus(true));
    els.retryBtn.addEventListener("click", () => {
      showOnly(els.loadingView);
      fetchStatus(true).then(() => {
        if (lastLoadedOrder && lastLoadedOrder.status !== "delivered") {
          startPolling();
        }
      });
    });

    document.addEventListener("visibilitychange", () => {
      if (document.visibilityState === "visible" && (!lastLoadedOrder || lastLoadedOrder.status !== "delivered")) {
        fetchStatus(false);
      }
    });

    window.addEventListener("online", () => {
      if (!lastLoadedOrder || lastLoadedOrder.status !== "delivered") {
        fetchStatus(false);
      }
    });

    fetchStatus(false).then(() => {
      if (!lastLoadedOrder || lastLoadedOrder.status !== "delivered") {
        startPolling();
      }
    });
  }

  init();
})();
