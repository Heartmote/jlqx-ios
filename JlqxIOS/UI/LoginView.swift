import SwiftUI

// ===== 登录页：手机号 + 短信验证码（与 Android 登录一致）=====
struct LoginView: View {
    @EnvironmentObject var app: AppState
    
    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("手机号登录")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(Theme.textPrimary)
                Text("使用精灵骑行账号登录，开锁计费只算在自己头上")
                    .font(.system(size: 14))
                    .foregroundColor(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 24)
            .padding(.horizontal, 24)
            
            VStack(spacing: 16) {
                TextField("请输入手机号", text: $app.loginPhone)
                    .keyboardType(.phonePad)
                    .textFieldStyle(.roundedBorder)
                
                HStack(spacing: 12) {
                    TextField("验证码", text: $app.loginCode)
                        .keyboardType(.numberPad)
                        .textFieldStyle(.roundedBorder)
                    Button(action: app.sendCode) {
                        Text(app.codeCountdown > 0 ? "\(app.codeCountdown)s" : "发送验证码")
                            .font(.system(size: 14))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(app.codeCountdown > 0 ? Theme.textTertiary : Theme.accent)
                            .cornerRadius(8)
                    }
                    .disabled(app.codeCountdown > 0 || app.loggingIn)
                }
                
                Button(action: app.login) {
                    if app.loggingIn {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 48)
                    } else {
                        Text("登录")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                }
                .background(Theme.accent)
                .cornerRadius(12)
            }
            .padding(24)
            
            Spacer()
        }
        .background(Theme.rootBg.ignoresSafeArea())
        .alert(isPresented: .init(get: { !app.message.isEmpty && !app.messageOk }, set: { _ in app.message = "" })) {
            Alert(title: Text("提示"), message: Text(app.message), dismissButton: .default(Text("好")))
        }
    }
}