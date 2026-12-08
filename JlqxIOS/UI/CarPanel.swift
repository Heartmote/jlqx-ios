import SwiftUI

// ===== 车辆详情面板（与 Android CarDetailSheet 对齐的按钮逻辑）=====
struct CarPanel: View {
    @EnvironmentObject var app: AppState
    let car: Car
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(car.carId)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(Theme.textPrimary)
                    HStack(spacing: 6) {
                        stateChip
                        Text("电量 \(car.battery)%")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.textSecondary)
                        if car.mileage > 0 {
                            Text("续航 \(car.mileage)km")
                                .font(.system(size: 12))
                                .foregroundColor(Theme.textSecondary)
                        }
                    }
                }
                Spacer()
            }
            
            HStack(spacing: 10) {
                if app.riding && !app.tempParked {
                    actionButton("临时锁车", icon: "pause.circle", color: Theme.warning) { app.tempPark() }
                } else if app.riding && app.tempParked {
                    actionButton("恢复骑行", icon: "play.circle", color: Theme.success) { app.tempUnlock() }
                } else {
                    actionButton("远程开锁", icon: "lock.open", color: Theme.accent) { app.openLock() }
                }
                actionButton(app.ringing ? "唤铃中…" : "唤铃", icon: "bell", color: Theme.textSecondary) { app.ringBike() }
                    .disabled(app.ringing)
                if app.riding {
                    actionButton("还车", icon: "arrow.down.circle", color: Theme.danger) { app.returnBike() }
                }
            }
        }
        .padding(16)
        .background(Theme.cardBg)
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.08), radius: 8, y: -2)
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }
    
    private var stateChip: some View {
        Text(app.riding ? (app.tempParked ? "已临停" : "骑行中") : car.stateText)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(app.riding ? (app.tempParked ? Theme.warning : Theme.success) : Theme.textSecondary)
            .cornerRadius(6)
    }
    
    private func actionButton(_ title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                Text(title)
                    .font(.system(size: 12))
            }
            .foregroundColor(color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(color.opacity(0.08))
            .cornerRadius(10)
        }
    }
}