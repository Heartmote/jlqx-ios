import SwiftUI
import UIKit

// ===== 令牌登录弹窗（对齐 Android 登录令牌对话框）=====
struct TokenSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var text: String = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("用自己的账号登录「精灵骑行」小程序后，抓取 accessToken 填入。")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.textSecondary)

                Text("建议：直接粘贴整段 JSON。里面含 refreshToken，App 会在令牌过期时自动续登（28 天内不用再发短信）。")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textTertiary)

                TextEditor(text: $text)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(minHeight: 160)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Theme.inkBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Theme.cardBorder, lineWidth: 1)
                    )

                Button(action: {
                    app.applyToken(text)
                    dismiss()
                }) {
                    Text("保存")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(text.isEmpty ? Color(hex: 0xE3E7ED) : Theme.accent)
                        )
                }
                .disabled(text.isEmpty)

                Button(action: { Task { await app.restoreLogin() }; dismiss() }) {
                    Text("恢复登录")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.success)
                        .frame(maxWidth: .infinity)
                }

                Spacer()
            }
            .padding(20)
            .navigationTitle("登录令牌")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}

// ===== 设置弹窗 =====
struct SettingsSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("账号") {
                    HStack {
                        Text("当前账号")
                        Spacer()
                        Text(app.account.isEmpty ? "未登录" : app.account)
                            .foregroundColor(Theme.textSecondary)
                    }
                    HStack {
                        Text("登录状态")
                        Spacer()
                        Text(app.isLoggedIn ? "已登录" : "未登录")
                            .foregroundColor(app.isLoggedIn ? Theme.success : Theme.textTertiary)
                    }
                    Button("刷新账号") {
                        Task { await app.refreshAccount() }
                    }
                    Button("检查会话（自愈）") {
                        Task { await app.ensureSession() }
                    }
                }

                // 令牌导出（对齐 Android exportToken）
                Section("令牌") {
                    Button("复制登录令牌") {
                        UIPasteboard.general.string = app.exportToken()
                        app.show("令牌已复制到剪贴板")
                    }
                    .disabled(!app.isLoggedIn)
                }

                Section("刷新") {
                    HStack {
                        Text("自动刷新")
                        Spacer()
                        Text(app.riding ? "骑行中 20 秒/次" : "60 秒/次")
                            .foregroundColor(Theme.textTertiary)
                    }
                }

                Section {
                    Button("退出登录", role: .destructive) {
                        app.logout()
                        dismiss()
                    }
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}