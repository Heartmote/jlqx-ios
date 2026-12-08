import SwiftUI

// ===== 钱包 / 订单 / 骑行卡 面板（1:1 对齐 Android WalletDialog.kt）=====
// 三个 Tab：余额 —— 余额+押金；订单 —— 历史订单；骑行卡 —— 我持有的卡
// 充值 / 购卡功能两端都下线（微信支付 JSAPI 参数与小程序 appid 强绑定，独立 App 调不起）
struct WalletSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0
    private let tabs = ["余额", "订单", "骑行卡"]

    var body: some View {
        VStack(spacing: 0) {
            // ---- 标题栏 ----
            HStack {
                Text("我的钱包")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                Spacer()
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 15))
                        .foregroundColor(Theme.textTertiary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 8)

            // ---- Tab 切换 ----
            HStack(spacing: 8) {
                ForEach(tabs.indices, id: \.self) { i in
                    Button(action: { tab = i }) {
                        Text(tabs[i])
                            .font(.system(size: 14, weight: tab == i ? .semibold : .regular))
                            .foregroundColor(tab == i ? .white : Theme.textSecondary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(tab == i ? Theme.accent : Color.clear)
                            )
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)

            if app.walletLoading {
                ProgressView()
                    .padding(.top, 24)
            }

            // ---- 内容区 ----
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch tab {
                    case 0: balanceTab
                    case 1: ordersTab
                    default: cardsTab
                    }
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
            }
        }
        .background(Theme.cardBg)
        .task { await app.loadWallet() }
        .onChange(of: tab) { _, newTab in
            Task {
                switch newTab {
                case 0: await app.loadWallet()
                case 1: await app.loadOrders()
                default: await app.loadCards()
                }
            }
        }
    }

    // MARK: - 余额
    private var balanceTab: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("账户余额")
                .font(.system(size: 12))
                .foregroundColor(Theme.textTertiary)
            Spacer().frame(height: 6)
            Text(String(format: "¥ %.2f", app.balance))
                .font(.system(size: 36, weight: .light))
                .foregroundColor(Theme.textPrimary)
            if app.deposit > 0 {
                Spacer().frame(height: 4)
                Text(String(format: "押金 ¥%.2f", app.deposit))
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textTertiary)
            }
            Spacer().frame(height: 22)
            // 充值功能暂时下线：微信支付 JSAPI 参数与小程序 appid 强绑定，
            // 独立 App 无法调起；App 支付又要求企业主体 + 上架应用市场。
            // 所以这里只展示余额，充值请在官方小程序内完成。
        }
    }

    // MARK: - 订单
    private var ordersTab: some View {
        VStack(alignment: .leading, spacing: 9) {
            if app.orders.isEmpty {
                Text("暂无订单记录")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.textTertiary)
            } else {
                ForEach(app.orders) { o in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(o.carId.isEmpty ? "订单" : "车号 \(o.carId)")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(Theme.textPrimary)
                            Spacer()
                            Text(String(format: "¥%.2f", o.amount))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(Theme.accent)
                        }
                        Text("\(o.startTime.isEmpty ? "--" : o.startTime)  →  \(o.endTime.isEmpty ? "进行中" : o.endTime)")
                            .font(.system(size: 11))
                            .foregroundColor(Theme.textTertiary)
                            .lineLimit(1)
                        if !o.orderId.isEmpty {
                            Text("单号 \(o.orderId)")
                                .font(.system(size: 10))
                                .foregroundColor(Theme.textTertiary.opacity(0.7))
                        }
                    }
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Theme.canvasBg))
                }
            }
        }
    }

    // MARK: - 骑行卡
    private var cardsTab: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("我的骑行卡")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Theme.textPrimary)
            Spacer().frame(height: 8)
            if app.myCards.isEmpty {
                Text("暂无骑行卡")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textTertiary)
            } else {
                ForEach(app.myCards) { c in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(c.name.isEmpty ? "骑行卡" : c.name)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(Theme.textPrimary)
                            if c.remainTimes > 0 {
                                Text("今日剩余 \(c.remainTimes) 次")
                                    .font(.system(size: 12))
                                    .foregroundColor(Theme.accent)
                            }
                        }
                        if !c.desc.isEmpty {
                            Text(c.desc)
                                .font(.system(size: 12))
                                .foregroundColor(Theme.textSecondary)
                        }
                        if !c.expireText.isEmpty {
                            Text("有效期至 \(c.expireText)")
                                .font(.system(size: 11))
                                .foregroundColor(Theme.textTertiary)
                        }
                    }
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Theme.accentSoft))
                    .padding(.bottom, 8)
                }
            }
            // 购买骑行卡暂时下线：下单接口能通，但支付环节在小程序外无法完成。
        }
    }
}
