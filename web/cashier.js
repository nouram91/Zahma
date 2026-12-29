(function () {
  "use strict";

  const SESSION_KEY = "zahma_cashier_session_v1";
  const STATUS_META = {
    preparing: { label: "قيد التحضير", hint: "اضغط لتحويله إلى جاهز", next: "ready", nextLabel: "جاهز" },
    ready: { label: "جاهز", hint: "اضغط لتأكيد التسليم", next: "delivered", nextLabel: "تم التسليم" },
    delivered: { label: "تم التسليم", hint: "مكتمل", next: null, nextLabel: null },
  };

  const config = window.ZAHMA_CONFIG || null;

  const els = {
    setupScreen: document.getElementById("setup-screen"),
    loginScreen: document.getElementById("login-screen"),
    dashboardScreen: document.getElementById("dashboard-screen"),
    loginForm: document.getElementById("login-form"),
    loginOffline: document.getElementById("login-offline"),
    emailInput: document.getElementById("email-input"),
    passwordInput: document.getElementById("password-input"),
    togglePasswordBtn: document.getElementById("toggle-password-btn"),
    loginError: document.getElementById("login-error"),
    loginSubmitBtn: document.getElementById("login-submit-btn"),
    todayDate: document.getElementById("today-date"),
    connectionPill: document.getElementById("connection-pill"),
    connectionText: document.getElementById("connection-text"),
    refreshBtn: document.getElementById("refresh-orders-btn"),
    logoutBtn: document.getElementById("logout-btn"),
    offlineBanner: document.getElementById("offline-banner"),
    dashboardError: document.getElementById("dashboard-error"),
    dashboardErrorText: document.getElementById("dashboard-error-text"),
    dismissErrorBtn: document.getElementById("dismiss-error-btn"),
    nextOrderBtn: document.getElementById("next-order-btn"),
    nextBtnTitle: document.getElementById("next-btn-title"),
    statPreparing: document.getElementById("stat-preparing"),
    statReady: document.getElementById("stat-ready"),
    statDelivered: document.getElementById("stat-delivered"),
    filterButtons: Array.from(document.querySelectorAll(".filter-pill")),
    ordersLoading: document.getElementById("orders-loading"),
    ordersEmpty: document.getElementById("orders-empty"),
    emptyTitle: document.getElementById("empty-title"),
    emptySubtitle: document.getElementById("empty-subtitle"),
    ordersGrid: document.getElementById("orders-grid"),
    undoBar: document.getElementById("undo-bar"),
    undoText: document.getElementById("undo-text"),
    undoBtn: document.getElementById("undo-btn"),
    undoDismissBtn: document.getElementById("undo-dismiss-btn"),
    qrModal: document.getElementById("qr-modal"),
    qrCloseBtn: document.getElementById("qr-close-btn"),
    qrOrderNumber: document.getElementById("qr-order-number"),
    qrStatusBadge: document.getElementById("qr-status-badge"),
    qrStatusText: document.getElementById("qr-status-text"),
    qrCanvas: document.getElementById("qr-canvas"),
    qrCopyBtn: document.getElementById("qr-copy-btn"),
    qrOpenLink: document.getElementById("qr-open-link"),
  };

  let session = null;
  let orders = [];
  let currentFilter = "all";
  let updatingIds = new Set();
  let undoAction = null;
  let undoTimer = null;
  let currentQROrder = null;
  let isOnline = navigator.onLine !== false;

  function isConfigValid(cfg) {
    if (!cfg || typeof cfg.SUPABASE_URL !== "string" || typeof cfg.SUPABASE_ANON_KEY !== "string") {
      return false;
    }
    const url = cfg.SUPABASE_URL.trim();
    const key = cfg.SUPABASE_ANON_KEY.trim();
    if (!url || !key) return false;
    if (url.includes("YOUR_PROJECT_REF") || key.includes("YOUR_SUPABASE_ANON")) return false;
    return url.startsWith("https://") || url.startsWith("http://");
  }

  function orderBaseURL() {
    if (config && typeof config.ORDER_PAGE_BASE_URL === "string" && config.ORDER_PAGE_BASE_URL.trim()) {
      return config.ORDER_PAGE_BASE_URL.trim();
    }
    return new URL("./index.html", window.location.href).href;
  }

  function buildOrderURL(token) {
    const u = new URL(orderBaseURL());
    u.searchParams.set("t", token);
    return u.href;
  }

  function formatRiyadhDate() {
    try {
      return (
        new Intl.DateTimeFormat("ar-SA", {
          timeZone: "Asia/Riyadh",
          weekday: "long",
          day: "numeric",
          month: "long",
          year: "numeric",
        }).format(new Date()) + " • بتوقيت الرياض"
      );
    } catch (_err) {
      return "بتوقيت الرياض";
    }
  }

  function formatRiyadhTime(isoString) {
    try {
      return new Intl.DateTimeFormat("ar-SA", {
        timeZone: "Asia/Riyadh",
        hour: "numeric",
        minute: "2-digit",
      }).format(new Date(isoString));
    } catch (_err) {
      return "";
    }
  }

  function saveSession(s) {
    session = s;
    try {
      sessionStorage.setItem(SESSION_KEY, JSON.stringify(s));
    } catch (_err) {
      // Ignore storage errors
    }
  }

  function loadSession() {
    try {
      const raw = sessionStorage.getItem(SESSION_KEY);
      if (!raw) return null;
      const parsed = JSON.parse(raw);
      if (parsed && parsed.access_token && parsed.refresh_token && parsed.expires_at) {
        return parsed;
      }
    } catch (_err) {
      // Ignore parse errors
    }
    return null;
  }

  function clearSession() {
    session = null;
    try {
      sessionStorage.removeItem(SESSION_KEY);
    } catch (_err) {
      // Ignore
    }
  }

  function showScreen(screen) {
    els.setupScreen.classList.add("hidden");
    els.loginScreen.classList.add("hidden");
    els.dashboardScreen.classList.add("hidden");
    screen.classList.remove("hidden");
  }

  function showDashboardError(message) {
    if (!message) {
      els.dashboardError.classList.add("hidden");
      els.dashboardErrorText.textContent = "";
      return;
    }
    els.dashboardErrorText.textContent = message;
    els.dashboardError.classList.remove("hidden");
  }

  function showLoginError(message) {
    if (!message) {
      els.loginError.classList.add("hidden");
      els.loginError.textContent = "";
      return;
    }
    els.loginError.textContent = message;
    els.loginError.classList.remove("hidden");
  }

  function updateOnlineUI() {
    isOnline = navigator.onLine !== false;
    els.loginOffline.classList.toggle("hidden", isOnline);
    els.offlineBanner.classList.toggle("hidden", isOnline);
    els.connectionPill.classList.toggle("is-offline", !isOnline);
    els.connectionText.textContent = isOnline ? "متصل" : "غير متصل";
    els.nextOrderBtn.classList.toggle("is-offline", !isOnline);
  }

  async function apiRequest(path, body, bearerToken, isAuth) {
    const base = config.SUPABASE_URL.replace(/\/+$/, "");
    const response = await fetch(base + path, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Accept: "application/json",
        apikey: config.SUPABASE_ANON_KEY,
        Authorization: "Bearer " + bearerToken,
      },
      body: JSON.stringify(body || {}),
      cache: "no-store",
    });

    if (response.ok) {
      const text = await response.text();
      return text ? JSON.parse(text) : null;
    }

    let errPayload = null;
    try {
      errPayload = await response.json();
    } catch (_err) {
      errPayload = null;
    }

    if (isAuth && response.status === 400) {
      throw Object.assign(new Error("البريد الإلكتروني أو كلمة المرور غير صحيحة."), { code: "invalid_credentials" });
    }
    if (response.status === 401 || response.status === 403) {
      throw Object.assign(new Error("انتهت جلسة الدخول. سجّل دخولك مرة ثانية."), { code: "unauthorized" });
    }

    const msg = (errPayload && (errPayload.message || errPayload.error_description || errPayload.msg)) || "";
    throw new Error(msg || "حدث خطأ من السيرفر (رمز " + response.status + ").");
  }

  async function ensureValidAccessToken() {
    if (!session) {
      throw Object.assign(new Error("انتهت جلسة الدخول."), { code: "unauthorized" });
    }
    if (Date.now() + 60000 < session.expires_at) {
      return session.access_token;
    }
    const refreshed = await apiRequest(
      "/auth/v1/token?grant_type=refresh_token",
      { refresh_token: session.refresh_token },
      config.SUPABASE_ANON_KEY,
      true
    );
    saveSession({
      access_token: refreshed.access_token,
      refresh_token: refreshed.refresh_token,
      expires_at: Date.now() + (refreshed.expires_in || 3600) * 1000,
      email: refreshed.user && refreshed.user.email,
    });
    return session.access_token;
  }

  function handleError(err) {
    if (err && err.code === "unauthorized") {
      clearSession();
      orders = [];
      closeQRModal();
      clearUndo();
      showScreen(els.loginScreen);
      showLoginError("انتهت جلسة الدخول. سجّل دخولك مرة ثانية.");
      return;
    }
    if (err && err.name === "TypeError") {
      showDashboardError("انقطع الاتصال بالإنترنت. تأكد من الشبكة وحاول مرة ثانية.");
      return;
    }
    showDashboardError((err && err.message) || "حدث خطأ غير متوقع.");
  }

  function updateStats() {
    els.statPreparing.textContent = String(orders.filter((o) => o.status === "preparing").length);
    els.statReady.textContent = String(orders.filter((o) => o.status === "ready").length);
    els.statDelivered.textContent = String(orders.filter((o) => o.status === "delivered").length);
  }

  function renderOrders() {
    updateStats();
    const visible = orders.filter((o) => currentFilter === "all" || o.status === currentFilter);
    els.ordersGrid.innerHTML = "";

    if (visible.length === 0) {
      els.ordersEmpty.classList.remove("hidden");
      els.emptyTitle.textContent = currentFilter === "all" ? "ما فيه طلبات اليوم بعد" : "ما فيه طلبات في هذا القسم";
      els.emptySubtitle.textContent = currentFilter === "all" ? "اضغط زر «التالي» فوق عشان تنشئ أول طلب لليوم." : "";
      return;
    }

    els.ordersEmpty.classList.add("hidden");

    visible.forEach((order) => {
      const meta = STATUS_META[order.status] || STATUS_META.preparing;
      const card = document.createElement("article");
      card.className = "order-card" + (order.status === "ready" ? " is-ready" : "") + (updatingIds.has(order.id) ? " is-updating" : "");

      const top = document.createElement("div");
      top.className = "order-card-top";

      const num = document.createElement("div");
      num.className = "order-num";
      num.textContent = "#" + order.order_number;

      const badge = document.createElement("span");
      badge.className = "status-badge status-" + order.status;
      const dot = document.createElement("span");
      dot.className = "dot dot-" + order.status;
      const badgeText = document.createElement("span");
      badgeText.textContent = meta.label;
      badge.appendChild(dot);
      badge.appendChild(badgeText);

      top.appendChild(num);
      top.appendChild(badge);

      const metaRow = document.createElement("div");
      metaRow.className = "order-meta";
      const hint = document.createElement("span");
      hint.textContent = meta.hint;
      const time = document.createElement("span");
      time.textContent = formatRiyadhTime(order.created_at);
      metaRow.appendChild(hint);
      metaRow.appendChild(time);

      const divider = document.createElement("div");
      divider.className = "order-divider";

      const actions = document.createElement("div");
      actions.className = "order-actions";

      const qrBtn = document.createElement("button");
      qrBtn.type = "button";
      qrBtn.className = "card-btn" + (meta.next ? "" : " card-btn-full");
      qrBtn.textContent = "عرض QR";
      qrBtn.addEventListener("click", (e) => {
        e.stopPropagation();
        openQRModal(order);
      });
      actions.appendChild(qrBtn);

      if (meta.next) {
        const advBtn = document.createElement("button");
        advBtn.type = "button";
        advBtn.className = "card-btn " + (meta.next === "ready" ? "card-btn-ready" : "card-btn-delivered");
        advBtn.textContent = meta.nextLabel;
        advBtn.addEventListener("click", (e) => {
          e.stopPropagation();
          changeOrderStatus(order, meta.next, true);
        });
        actions.appendChild(advBtn);
      }

      card.addEventListener("click", () => {
        if (meta.next && !updatingIds.has(order.id)) {
          changeOrderStatus(order, meta.next, true);
        }
      });

      card.appendChild(top);
      card.appendChild(metaRow);
      card.appendChild(divider);
      card.appendChild(actions);
      els.ordersGrid.appendChild(card);
    });
  }

  function openQRModal(order) {
    showDashboardError("");
    if (!navigator.onLine) {
      closeQRModal();
      showDashboardError("انقطع الاتصال بالإنترنت. ما نقدر نعرض رمز QR والنت مقطوع.");
      return;
    }
    const url = buildOrderURL(order.public_token);
    currentQROrder = order;

    const meta = STATUS_META[order.status] || STATUS_META.preparing;
    els.qrOrderNumber.textContent = "#" + order.order_number;
    els.qrStatusBadge.className = "status-badge status-" + order.status;
    els.qrStatusBadge.innerHTML = "";
    const dot = document.createElement("span");
    dot.className = "dot dot-" + order.status;
    const text = document.createElement("span");
    text.textContent = meta.label;
    els.qrStatusBadge.appendChild(dot);
    els.qrStatusBadge.appendChild(text);

    els.qrOpenLink.href = url;
    els.qrCopyBtn.textContent = "نسخ الرابط";
    els.qrCopyBtn.onclick = async () => {
      try {
        await navigator.clipboard.writeText(url);
        els.qrCopyBtn.textContent = "تم النسخ!";
        window.setTimeout(() => {
          els.qrCopyBtn.textContent = "نسخ الرابط";
        }, 2000);
      } catch (_err) {
        window.prompt("انسخ رابط الطلب:", url);
      }
    };

    window.ZahmaQR.drawToCanvas(els.qrCanvas, url, 4);
    els.qrModal.classList.remove("hidden");
  }

  function closeQRModal() {
    currentQROrder = null;
    els.qrModal.classList.add("hidden");
  }

  function clearUndo() {
    if (undoTimer) {
      window.clearTimeout(undoTimer);
      undoTimer = null;
    }
    undoAction = null;
    els.undoBar.classList.add("hidden");
  }

  function setUndo(action) {
    clearUndo();
    undoAction = action;
    const label = STATUS_META[action.newStatus].label;
    els.undoText.textContent = `تم تغيير طلب #${action.orderNumber} إلى «${label}»`;
    els.undoBar.classList.remove("hidden");
    undoTimer = window.setTimeout(clearUndo, 10000);
  }

  async function loadTodayOrders() {
    if (!navigator.onLine) {
      showDashboardError("انقطع الاتصال بالإنترنت. تأكد من الشبكة وحاول مرة ثانية.");
      return;
    }
    if (orders.length === 0) els.ordersLoading.classList.remove("hidden");
    try {
      const token = await ensureValidAccessToken();
      const rows = await apiRequest("/rest/v1/rpc/get_today_orders", {}, token, false);
      orders = Array.isArray(rows) ? rows : [];
      showDashboardError("");
      renderOrders();
    } catch (err) {
      handleError(err);
    } finally {
      els.ordersLoading.classList.add("hidden");
    }
  }

  async function createNextOrder() {
    showDashboardError("");
    closeQRModal();

    if (!navigator.onLine) {
      showDashboardError("انقطع الاتصال بالإنترنت. ما راح ننشئ طلب أو نعرض QR بدون نت.");
      return;
    }

    els.nextOrderBtn.disabled = true;
    els.nextBtnTitle.textContent = "جاري إنشاء الطلب...";
    try {
      const token = await ensureValidAccessToken();
      const rows = await apiRequest("/rest/v1/rpc/create_next_order", {}, token, false);
      if (!Array.isArray(rows) || rows.length === 0) {
        throw new Error("وصل رد غير متوقع من السيرفر.");
      }
      const order = rows[0];
      orders = orders.filter((o) => o.id !== order.id);
      orders.unshift(order);
      orders.sort((a, b) => b.order_number - a.order_number);
      renderOrders();
      openQRModal(order);
    } catch (err) {
      closeQRModal();
      handleError(err);
    } finally {
      els.nextOrderBtn.disabled = false;
      els.nextBtnTitle.textContent = "التالي";
    }
  }

  async function changeOrderStatus(order, newStatus, recordUndo) {
    if (updatingIds.has(order.id)) return;
    if (!navigator.onLine) {
      showDashboardError("انقطع الاتصال بالإنترنت. ما قدرنا نحدّث حالة الطلب.");
      return;
    }

    const oldStatus = order.status;
    updatingIds.add(order.id);
    renderOrders();

    try {
      const token = await ensureValidAccessToken();
      const rows = await apiRequest(
        "/rest/v1/rpc/set_order_status",
        { p_order_id: order.id, p_new_status: newStatus },
        token,
        false
      );
      if (!Array.isArray(rows) || rows.length === 0) {
        throw new Error("وصل رد غير متوقع من السيرفر.");
      }
      const updated = rows[0];
      orders = orders.map((o) => (o.id === updated.id ? updated : o));
      showDashboardError("");

      if (currentQROrder && currentQROrder.id === updated.id) {
        openQRModal(updated);
      }
      if (recordUndo) {
        setUndo({ orderId: updated.id, orderNumber: updated.order_number, previousStatus: oldStatus, newStatus: updated.status });
      }
    } catch (err) {
      handleError(err);
    } finally {
      updatingIds.delete(order.id);
      renderOrders();
    }
  }

  async function handleLoginSubmit(e) {
    e.preventDefault();
    showLoginError("");

    if (!navigator.onLine) {
      showLoginError("انقطع الاتصال بالإنترنت. ما تقدر تسجل دخول بدون نت.");
      return;
    }

    const email = els.emailInput.value.trim();
    const password = els.passwordInput.value;
    if (!email || !password) {
      showLoginError("اكتب البريد الإلكتروني وكلمة المرور.");
      return;
    }

    els.loginSubmitBtn.disabled = true;
    els.loginSubmitBtn.textContent = "جاري الدخول...";
    try {
      const data = await apiRequest(
        "/auth/v1/token?grant_type=password",
        { email, password },
        config.SUPABASE_ANON_KEY,
        true
      );
      saveSession({
        access_token: data.access_token,
        refresh_token: data.refresh_token,
        expires_at: Date.now() + (data.expires_in || 3600) * 1000,
        email: data.user && data.user.email,
      });
      els.passwordInput.value = "";
      showScreen(els.dashboardScreen);
      await loadTodayOrders();
    } catch (err) {
      if (err && err.name === "TypeError") {
        showLoginError("انقطع الاتصال بالإنترنت. تأكد من الشبكة وحاول مرة ثانية.");
      } else {
        showLoginError((err && err.message) || "تعذّر تسجيل الدخول.");
      }
    } finally {
      els.loginSubmitBtn.disabled = false;
      els.loginSubmitBtn.textContent = "تسجيل الدخول";
    }
  }

  async function handleLogout() {
    const oldToken = session && session.access_token;
    clearSession();
    clearUndo();
    closeQRModal();
    orders = [];
    showDashboardError("");
    showScreen(els.loginScreen);

    if (oldToken && navigator.onLine) {
      try {
        await apiRequest("/auth/v1/logout", {}, oldToken, true);
      } catch (_err) {
        // Ignore logout network error
      }
    }
  }

  function init() {
    updateOnlineUI();
    window.addEventListener("online", updateOnlineUI);
    window.addEventListener("offline", updateOnlineUI);

    if (!isConfigValid(config)) {
      showScreen(els.setupScreen);
      return;
    }

    els.todayDate.textContent = formatRiyadhDate();

    els.togglePasswordBtn.addEventListener("click", () => {
      const isHidden = els.passwordInput.type === "password";
      els.passwordInput.type = isHidden ? "text" : "password";
      els.togglePasswordBtn.textContent = isHidden ? "إخفاء" : "إظهار";
    });

    els.loginForm.addEventListener("submit", handleLoginSubmit);
    els.refreshBtn.addEventListener("click", loadTodayOrders);
    els.logoutBtn.addEventListener("click", handleLogout);
    els.dismissErrorBtn.addEventListener("click", () => showDashboardError(""));
    els.nextOrderBtn.addEventListener("click", createNextOrder);

    els.filterButtons.forEach((btn) => {
      btn.addEventListener("click", () => {
        currentFilter = btn.dataset.filter || "all";
        els.filterButtons.forEach((b) => b.classList.toggle("is-active", b === btn));
        renderOrders();
      });
    });

    els.undoBtn.addEventListener("click", async () => {
      if (!undoAction) return;
      const target = orders.find((o) => o.id === undoAction.orderId);
      if (!target) {
        clearUndo();
        return;
      }
      const prev = undoAction.previousStatus;
      clearUndo();
      await changeOrderStatus(target, prev, false);
    });
    els.undoDismissBtn.addEventListener("click", clearUndo);

    els.qrCloseBtn.addEventListener("click", closeQRModal);
    els.qrModal.addEventListener("click", (e) => {
      if (e.target === els.qrModal) closeQRModal();
    });

    session = loadSession();
    if (session) {
      showScreen(els.dashboardScreen);
      loadTodayOrders();
    } else {
      showScreen(els.loginScreen);
    }
  }

  init();
})();
