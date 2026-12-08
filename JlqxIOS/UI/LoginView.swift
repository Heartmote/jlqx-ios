import SwiftUI
import UIKit

// ===== 登录卡片（1:1 对齐 Android MainScreen.kt:223-344 的 SurfaceCard）=====
// 结构：图标块 + 标题/副标题 + 手机号框 + 验证码框&获取按钮 + 登录按钮 + 令牌入口
struct LoginCard: View {
    @EnvironmentObject var app: AppState
    var onTokenTap: () -> Void

    private var canSend: Bool {
        !app.loggingIn && app.codeCountdown == 0 && app.loginPhone.count == 11
    }
    private var canLogin: Bool {
        !app.loggingIn && app.loginPhone.count == 11 && app.loginCode.count == 6
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // ---- 图标 + 标题 ----
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.accentSoft)
                        .frame(width: 34, height: 34)
                    Image(systemName: "iphone")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Theme.accent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("手机号登录")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.textPrimary)
                    Text("用你自己的账号，费用只算自己")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, 14)

            // ---- 手机号 ----
            inputField(
                text: $app.loginPhone,
                placeholder: "手机号",
                keyboard: .phonePad
            )
            .padding(.bottom, 10)

            // ---- 验证码 + 获取 ----
            HStack(spacing: 10) {
                inputField(
                    text: $app.loginCode,
                    placeholder: "6 位验证码",
                    keyboard: .numberPad
                )
                Button(action: app.sendCode) {
                    Text(app.codeCountdown > 0 ? "\(app.codeCountdown)s" : "获取")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(canSend ? Theme.accent : Theme.textTertiary)
                        .frame(width: 88, height: 56)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Theme.cardBorder, lineWidth: 1)
                        )
                }
                .disabled(!canSend)
            }
            .padding(.bottom, 12)

            // ---- 登录按钮 ----
            Button(action: app.login) {
                Group {
                    if app.loggingIn {
                        ProgressView().tint(.white)
                    } else {
                        Text("登录")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(canLogin ? .white : Theme.textTertiary)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(canLogin ? Theme.accent : Color(hex: 0xE3E7ED))
                )
            }
            .disabled(!canLogin)

            // ---- 令牌入口 ----
            Button(action: onTokenTap) {
                Text("或用令牌登录（抓包）")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textTertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.cardBorder, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.06), radius: 10, y: 2)
    }

    // 统一输入框样式：InkBg 填充 + 12 圆角 + CardBorder 边框（对齐 OutlinedTextField）
    @ViewBuilder
    private func inputField(text: Binding<String>, placeholder: String, keyboard: UIKeyboardType) -> some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.inkBg)
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.cardBorder, lineWidth: 1)
            TextField("", text: text)
                .keyboardType(keyboard)
                .font(.system(size: 16))
                .foregroundColor(Theme.textPrimary)
                .padding(.horizontal, 14)
            if text.wrappedValue.isEmpty {
                Text(placeholder)
                    .font(.system(size: 15))
                    .foregroundColor(Theme.textTertiary)
                    .padding(.horizontal, 14)
                    .allowsHitTesting(false)
            }
        }
        .frame(height: 56)
    }
}