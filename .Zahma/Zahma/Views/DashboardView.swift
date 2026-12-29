import SwiftUI

private enum OrderFilter: String, CaseIterable, Identifiable {
    case all = "الكل"
    case preparing = "قيد التحضير"
    case ready = "جاهز"
    case delivered = "تم التسليم"

    var id: String { rawValue }

    func matches(_ order: ZahmaOrder) -> Bool {
        switch self {
        case .all: return true
        case .preparing: return order.status == .preparing
        case .ready: return order.status == .ready
        case .delivered: return order.status == .delivered
        }
    }
}

struct DashboardView: View {
    @Bindable var viewModel: ZahmaViewModel
    @State private var selectedFilter: OrderFilter = .all
    @State private var showSignOutConfirm: Bool = false

    private let gridColumns = [
        GridItem(.adaptive(minimum: 260, maximum: 380), spacing: 18)
    ]

    private var filteredOrders: [ZahmaOrder] {
        viewModel.orders.filter { selectedFilter.matches($0) }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ZahmaTheme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 12)

                ScrollView {
                    VStack(spacing: 20) {
                        statusBanners

                        heroRow

                        filterBar

                        if viewModel.isLoadingOrders && viewModel.orders.isEmpty {
                            loadingState
                        } else if filteredOrders.isEmpty {
                            emptyState
                        } else {
                            ordersGrid
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, viewModel.undoAction == nil ? 32 : 110)
                }
                .refreshable {
                    await viewModel.loadTodayOrders()
                }
            }

            if let undo = viewModel.undoAction {
                undoBanner(undo)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: viewModel.undoAction)
        .sheet(item: $viewModel.selectedQROrder) { order in
            if let url = viewModel.orderURL(for: order) {
                QRModalView(order: order, orderURL: url) {
                    viewModel.selectedQROrder = nil
                }
            }
        }
        .confirmationDialog("تأكيد تسجيل الخروج؟", isPresented: $showSignOutConfirm, titleVisibility: .visible) {
            Button("تسجيل الخروج", role: .destructive) {
                Task { await viewModel.signOut() }
            }
            Button("إلغاء", role: .cancel) {}
        }
        .task {
            await viewModel.loadTodayOrders()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 16) {
            HStack(spacing: 12) {
                Text("ز")
                    .font(.system(size: 24, weight: .black))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(ZahmaTheme.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text("زحمة")
                        .font(.title2.weight(.black))
                        .foregroundStyle(ZahmaTheme.ink)
                    Text("\(RiyadhDateHelper.formattedToday()) • بتوقيت الرياض")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(ZahmaTheme.muted)
                }
            }

            Spacer()

            connectionPill

            Button {
                Task { await viewModel.loadTodayOrders() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.headline)
                    .foregroundStyle(ZahmaTheme.ink)
                    .frame(width: 44, height: 44)
                    .background(ZahmaTheme.surface, in: Circle())
                    .overlay(Circle().stroke(ZahmaTheme.border, lineWidth: 1))
            }
            .disabled(viewModel.isLoadingOrders)
            .accessibilityLabel("تحديث الطلبات")

            Button {
                showSignOutConfirm = true
            } label: {
                Label("خروج", systemImage: "rectangle.portrait.and.arrow.right")
                    .font(.subheadline.bold())
                    .foregroundStyle(ZahmaTheme.ink)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(ZahmaTheme.surface, in: Capsule())
                    .overlay(Capsule().stroke(ZahmaTheme.border, lineWidth: 1))
            }
        }
    }

    private var connectionPill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(viewModel.isOffline ? ZahmaTheme.dangerFG : ZahmaTheme.readyDot)
                .frame(width: 9, height: 9)
            Text(viewModel.isOffline ? "غير متصل" : "متصل")
                .font(.caption.bold())
                .foregroundStyle(viewModel.isOffline ? ZahmaTheme.dangerFG : ZahmaTheme.readyFG)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            viewModel.isOffline ? ZahmaTheme.dangerBG : ZahmaTheme.readyBG,
            in: Capsule()
        )
    }

    // MARK: - Banners

    @ViewBuilder
    private var statusBanners: some View {
        if viewModel.isOffline {
            HStack(spacing: 12) {
                Image(systemName: "wifi.slash")
                    .font(.title3)
                Text("انقطع الاتصال بالإنترنت. ما راح ننشئ طلبات أو نعرض QR لين يرجع النت.")
                    .font(.subheadline.bold())
                Spacer()
            }
            .foregroundStyle(ZahmaTheme.dangerFG)
            .padding(16)
            .background(ZahmaTheme.dangerBG, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(ZahmaTheme.dangerFG.opacity(0.25), lineWidth: 1)
            )
        }

        if let error = viewModel.errorMessage, !(viewModel.isOffline && error == ZahmaError.offline.localizedDescription) {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title3)
                Text(error)
                    .font(.subheadline.bold())
                Spacer()
                Button {
                    viewModel.errorMessage = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.bold())
                }
            }
            .foregroundStyle(ZahmaTheme.dangerFG)
            .padding(16)
            .background(ZahmaTheme.dangerBG, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    // MARK: - Hero ("التالي" + Today Stats)

    private var heroRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) {
                nextOrderButton
                    .frame(minWidth: 320, maxWidth: .infinity)

                HStack(spacing: 14) {
                    statCard(title: "قيد التحضير", count: viewModel.preparingCount, status: .preparing)
                    statCard(title: "جاهز", count: viewModel.readyCount, status: .ready)
                    statCard(title: "تم التسليم", count: viewModel.deliveredCount, status: .delivered)
                }
                .frame(minWidth: 420)
            }

            VStack(spacing: 14) {
                nextOrderButton
                HStack(spacing: 12) {
                    statCard(title: "قيد التحضير", count: viewModel.preparingCount, status: .preparing)
                    statCard(title: "جاهز", count: viewModel.readyCount, status: .ready)
                    statCard(title: "تم التسليم", count: viewModel.deliveredCount, status: .delivered)
                }
            }
        }
    }

    private var nextOrderButton: some View {
        Button {
            Task {
                await viewModel.createNextOrder()
            }
        } label: {
            HStack(spacing: 14) {
                if viewModel.isCreatingOrder {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(1.2)
                } else {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 34, weight: .bold))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.isCreatingOrder ? "جاري إنشاء الطلب..." : "التالي")
                        .font(.system(size: 30, weight: .black))
                    Text("ينشئ رقم جديد اليوم ويعرض QR للعميل")
                        .font(.subheadline.weight(.medium))
                        .opacity(0.85)
                }

                Spacer()

                Image(systemName: "qrcode")
                    .font(.system(size: 32, weight: .semibold))
                    .opacity(0.9)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, minHeight: 112)
            .background(
                viewModel.isOffline ? ZahmaTheme.muted : ZahmaTheme.ink,
                in: RoundedRectangle(cornerRadius: 26, style: .continuous)
            )
            .shadow(color: ZahmaTheme.ink.opacity(0.14), radius: 18, x: 0, y: 8)
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isCreatingOrder)
    }

    private func statCard(title: String, count: Int, status: OrderStatus) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle()
                    .fill(ZahmaTheme.dotColor(for: status))
                    .frame(width: 10, height: 10)
                Text(title)
                    .font(.subheadline.bold())
                    .foregroundStyle(ZahmaTheme.muted)
                    .lineLimit(1)
            }

            Text("\(count)")
                .font(.system(size: 36, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(ZahmaTheme.ink)
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
        .background(ZahmaTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(ZahmaTheme.border, lineWidth: 1)
        )
    }

    // MARK: - Filters

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(OrderFilter.allCases) { filter in
                    let isSelected = (selectedFilter == filter)
                    Button {
                        selectedFilter = filter
                    } label: {
                        Text(filter.rawValue)
                            .font(.subheadline.bold())
                            .foregroundStyle(isSelected ? .white : ZahmaTheme.ink)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(
                                isSelected ? ZahmaTheme.ink : ZahmaTheme.surface,
                                in: Capsule()
                            )
                            .overlay(
                                Capsule()
                                    .stroke(isSelected ? ZahmaTheme.ink : ZahmaTheme.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Orders Grid

    private var ordersGrid: some View {
        LazyVGrid(columns: gridColumns, spacing: 18) {
            ForEach(filteredOrders) { order in
                OrderCardView(
                    order: order,
                    isUpdating: viewModel.updatingOrderIDs.contains(order.id),
                    onTapAdvance: {
                        Task { await viewModel.advanceStatus(for: order) }
                    },
                    onShowQR: {
                        viewModel.showQR(for: order)
                    }
                )
            }
        }
    }

    private var loadingState: some View {
        VStack(spacing: 12) {
            ProgressView()
                .scaleEffect(1.3)
            Text("جاري تحميل طلبات اليوم...")
                .font(.headline)
                .foregroundStyle(ZahmaTheme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "tray")
                .font(.system(size: 46))
                .foregroundStyle(ZahmaTheme.muted.opacity(0.6))
            Text(selectedFilter == .all ? "ما فيه طلبات اليوم بعد" : "ما فيه طلبات في هذا القسم")
                .font(.title3.bold())
                .foregroundStyle(ZahmaTheme.ink)
            if selectedFilter == .all {
                Text("اضغط زر «التالي» فوق عشان تنشئ أول طلب لليوم.")
                    .font(.subheadline)
                    .foregroundStyle(ZahmaTheme.muted)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
        .background(ZahmaTheme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(ZahmaTheme.border, lineWidth: 1)
        )
    }

    // MARK: - Undo Banner

    private func undoBanner(_ undo: OrderStatusUndoAction) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "arrow.uturn.backward.circle.fill")
                .font(.title2)
                .foregroundStyle(.white)

            Text(undo.messageArabic)
                .font(.subheadline.bold())
                .foregroundStyle(.white)

            Spacer()

            Button {
                Task { await viewModel.undoLastStatusChange() }
            } label: {
                Text("تراجع")
                    .font(.subheadline.weight(.black))
                    .foregroundStyle(ZahmaTheme.ink)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Color.white, in: Capsule())
            }

            Button {
                viewModel.dismissUndo()
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(6)
            }
            .accessibilityLabel("إغلاق التراجع")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(maxWidth: 640)
        .background(ZahmaTheme.ink, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: ZahmaTheme.ink.opacity(0.22), radius: 20, x: 0, y: 8)
    }
}

private struct OrderCardView: View {
    let order: ZahmaOrder
    let isUpdating: Bool
    let onTapAdvance: () -> Void
    let onShowQR: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                Text("#\(order.orderNumber)")
                    .font(.system(size: 46, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(ZahmaTheme.ink)

                Spacer()

                HStack(spacing: 6) {
                    Circle()
                        .fill(ZahmaTheme.dotColor(for: order.status))
                        .frame(width: 9, height: 9)
                    Text(order.status.titleArabic)
                        .font(.caption.bold())
                }
                .foregroundStyle(ZahmaTheme.badgeForeground(for: order.status))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(ZahmaTheme.badgeBackground(for: order.status), in: Capsule())
            }

            HStack(spacing: 6) {
                Image(systemName: order.status.symbolName)
                    .foregroundStyle(ZahmaTheme.badgeForeground(for: order.status))
                Text(order.status.tapHintArabic)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ZahmaTheme.muted)
                Spacer()
                Text(RiyadhDateHelper.formattedTime(from: order.createdAt))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(ZahmaTheme.muted)
            }

            Divider()
                .background(ZahmaTheme.border)

            HStack(spacing: 10) {
                Button(action: onShowQR) {
                    Label("عرض QR", systemImage: "qrcode")
                        .font(.subheadline.bold())
                        .foregroundStyle(ZahmaTheme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(ZahmaTheme.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(ZahmaTheme.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                if let next = order.status.nextStatus {
                    Button(action: onTapAdvance) {
                        Label(next.titleArabic, systemImage: "chevron.left.circle.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(
                                next == .ready ? ZahmaTheme.readyDot : ZahmaTheme.deliveredDot,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(isUpdating)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ZahmaTheme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(
                    order.status == .ready ? ZahmaTheme.readyDot.opacity(0.55) : ZahmaTheme.border,
                    lineWidth: order.status == .ready ? 2 : 1
                )
        )
        .shadow(color: ZahmaTheme.ink.opacity(0.04), radius: 10, x: 0, y: 4)
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onTapGesture {
            if order.status.nextStatus != nil && !isUpdating {
                onTapAdvance()
            }
        }
        .overlay {
            if isUpdating {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color.white.opacity(0.65))
                    .overlay(ProgressView().scaleEffect(1.2))
            }
        }
    }
}
