import Foundation
import Observation

@Observable
final class ZahmaViewModel {
    let config: AppConfig?
    private let api: ZahmaAPIProtocol?
    private let networkMonitor: NetworkMonitor
    private var undoDismissTask: Task<Void, Never>?

    private(set) var session: AuthSession?
    private(set) var orders: [ZahmaOrder] = []
    private(set) var isAuthenticating: Bool = false
    private(set) var isLoadingOrders: Bool = false
    private(set) var isCreatingOrder: Bool = false
    private(set) var updatingOrderIDs: Set<UUID> = []
    private(set) var undoAction: OrderStatusUndoAction?

    var selectedQROrder: ZahmaOrder?
    var errorMessage: String?

    var isConfigured: Bool {
        config != nil && api != nil
    }

    var isSignedIn: Bool {
        session != nil
    }

    var isOffline: Bool {
        !networkMonitor.isConnected
    }

    var preparingCount: Int {
        orders.filter { $0.status == .preparing }.count
    }

    var readyCount: Int {
        orders.filter { $0.status == .ready }.count
    }

    var deliveredCount: Int {
        orders.filter { $0.status == .delivered }.count
    }

    init(
        config: AppConfig? = AppConfig.loadFromBundle(),
        api: ZahmaAPIProtocol? = nil,
        networkMonitor: NetworkMonitor = NetworkMonitor(),
        loadSavedSession: Bool = true
    ) {
        self.config = config
        self.networkMonitor = networkMonitor
        if let api {
            self.api = api
        } else if let config {
            self.api = SupabaseClient(config: config)
        } else {
            self.api = nil
        }

        if loadSavedSession, isConfigured {
            self.session = KeychainStore.load()
        }
    }

    // MARK: - Auth

    func signIn(email: String, password: String) async {
        errorMessage = nil
        guard let api else {
            errorMessage = ZahmaError.missingConfig.localizedDescription
            return
        }
        guard !isOffline else {
            errorMessage = ZahmaError.offline.localizedDescription
            return
        }

        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !password.isEmpty else {
            errorMessage = "اكتب البريد الإلكتروني وكلمة المرور."
            return
        }

        isAuthenticating = true
        defer { isAuthenticating = false }

        do {
            let newSession = try await api.signIn(email: trimmedEmail, password: password)
            session = newSession
            KeychainStore.save(newSession)
            await loadTodayOrders()
        } catch {
            errorMessage = friendlyMessage(for: error)
        }
    }

    func signOut() async {
        cancelUndoTimer()
        let currentToken = session?.accessToken
        session = nil
        orders = []
        selectedQROrder = nil
        undoAction = nil
        errorMessage = nil
        KeychainStore.clear()

        if let currentToken, let api, !isOffline {
            await api.signOut(accessToken: currentToken)
        }
    }

    // MARK: - Orders

    func loadTodayOrders() async {
        guard !isOffline else {
            errorMessage = ZahmaError.offline.localizedDescription
            return
        }
        guard let api else { return }

        isLoadingOrders = true
        defer { isLoadingOrders = false }

        do {
            let token = try await validAccessToken(using: api)
            orders = try await api.fetchTodayOrders(accessToken: token)
            errorMessage = nil
        } catch {
            handle(error)
        }
    }

    func createNextOrder() async {
        errorMessage = nil
        // مهم جداً: لا نعرض أي QR قديم أو وهمي إذا فشل الطلب أو انقطع النت
        selectedQROrder = nil

        guard let api, let config else {
            errorMessage = ZahmaError.missingConfig.localizedDescription
            return
        }
        guard !isOffline else {
            errorMessage = ZahmaError.offline.localizedDescription
            return
        }

        isCreatingOrder = true
        defer { isCreatingOrder = false }

        do {
            let token = try await validAccessToken(using: api)
            let newOrder = try await api.createNextOrder(accessToken: token)
            guard config.orderURL(for: newOrder.publicToken) != nil else {
                errorMessage = ZahmaError.invalidOrderURL.localizedDescription
                return
            }

            orders.removeAll { $0.id == newOrder.id }
            orders.insert(newOrder, at: 0)
            orders.sort { $0.orderNumber > $1.orderNumber }
            selectedQROrder = newOrder
        } catch {
            selectedQROrder = nil
            handle(error)
        }
    }

    func showQR(for order: ZahmaOrder) {
        errorMessage = nil
        guard let config else {
            errorMessage = ZahmaError.missingConfig.localizedDescription
            return
        }
        guard !isOffline else {
            selectedQROrder = nil
            errorMessage = ZahmaError.offline.localizedDescription
            return
        }
        guard config.orderURL(for: order.publicToken) != nil else {
            selectedQROrder = nil
            errorMessage = ZahmaError.invalidOrderURL.localizedDescription
            return
        }

        selectedQROrder = order
    }

    func orderURL(for order: ZahmaOrder) -> URL? {
        config?.orderURL(for: order.publicToken)
    }

    func advanceStatus(for order: ZahmaOrder) async {
        guard let nextStatus = order.status.nextStatus else { return }
        await changeStatus(of: order, to: nextStatus, recordUndo: true)
    }

    func undoLastStatusChange() async {
        guard let undo = undoAction else { return }
        guard let currentOrder = orders.first(where: { $0.id == undo.orderId }) else {
            undoAction = nil
            return
        }

        let previous = undo.previousStatus
        await changeStatus(of: currentOrder, to: previous, recordUndo: false)
        if errorMessage == nil {
            cancelUndoTimer()
            undoAction = nil
        }
    }

    func dismissUndo() {
        cancelUndoTimer()
        undoAction = nil
    }

    // MARK: - Private

    private func changeStatus(of order: ZahmaOrder, to newStatus: OrderStatus, recordUndo: Bool) async {
        guard !updatingOrderIDs.contains(order.id) else { return }
        guard let api else {
            errorMessage = ZahmaError.missingConfig.localizedDescription
            return
        }
        guard !isOffline else {
            errorMessage = ZahmaError.offline.localizedDescription
            return
        }

        let oldStatus = order.status
        updatingOrderIDs.insert(order.id)
        defer { updatingOrderIDs.remove(order.id) }

        do {
            let token = try await validAccessToken(using: api)
            let updated = try await api.setOrderStatus(accessToken: token, orderId: order.id, status: newStatus)
            if let index = orders.firstIndex(where: { $0.id == updated.id }) {
                orders[index] = updated
            }
            if selectedQROrder?.id == updated.id {
                selectedQROrder = updated
            }
            errorMessage = nil

            if recordUndo {
                undoAction = OrderStatusUndoAction(
                    orderId: updated.id,
                    orderNumber: updated.orderNumber,
                    previousStatus: oldStatus,
                    newStatus: updated.status
                )
                scheduleUndoDismiss()
            }
        } catch {
            handle(error)
        }
    }

    private func validAccessToken(using api: ZahmaAPIProtocol) async throws -> String {
        guard let current = session else {
            throw ZahmaError.unauthorized
        }
        if !current.isExpiringSoon {
            return current.accessToken
        }

        let refreshed = try await api.refreshSession(refreshToken: current.refreshToken)
        session = refreshed
        KeychainStore.save(refreshed)
        return refreshed.accessToken
    }

    private func handle(_ error: Error) {
        if let zahmaError = error as? ZahmaError, zahmaError == .unauthorized {
            session = nil
            orders = []
            selectedQROrder = nil
            KeychainStore.clear()
            errorMessage = zahmaError.localizedDescription
            return
        }
        errorMessage = friendlyMessage(for: error)
    }

    private func friendlyMessage(for error: Error) -> String {
        if let localized = error as? LocalizedError, let text = localized.errorDescription {
            return text
        }
        return "حدث خطأ غير متوقع. حاول مرة ثانية."
    }

    private func scheduleUndoDismiss() {
        cancelUndoTimer()
        undoDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            self?.undoAction = nil
        }
    }

    private func cancelUndoTimer() {
        undoDismissTask?.cancel()
        undoDismissTask = nil
    }
}
