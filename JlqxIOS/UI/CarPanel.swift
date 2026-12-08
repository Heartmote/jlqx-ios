import SwiftUI

// ===== 车辆卡片：信息 + 操作合一（1:1 对齐 Android CarDetailSheet.kt）=====
// 未开锁： [车号 + 状态] / [电量·续航·距离] / [远程开锁] [唤铃]
// 已开锁： [车号 + 状态] / [电量·续航·距离] / [临时锁车] [唤铃] [还车]
// 临停中： [车号 + 状态] / [电量·续航·距离] / [恢复骑行] [唤铃] [还车]
struct CarPanel: View {
    @EnvironmentObject var app: AppState
    let car: Car
    var onClose: (() -> Void)? = nil

    // 车辆在骑行中但不是我的 → 只提示，不给任何操作按钮
    private var occupiedByOthers: Bool { !app.riding && car.ridingState == 2 }

    private var distanceMeters: Double {
        guard app.myLat != 0, app.myLng != 0, car.lat != 0, car.lng != 0 else { return 0 }
        return JlqxApi.haversine(app.myLat, app.myLng, car.lat, car.lng)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // ===== 第一行：车号 + 状态 + 关闭 =====
            HStack(spacing: 9) {
                Text(car.carId)
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                    .kerning(-0.3)
                stateChip
                Spacer(minLength: 0)
                Button(action: { onClose?() }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Theme.inkBg))
                }
            }

            Spacer().frame(height: 9)

            // ===== 第二行：电量 · 续航 · 距离 =====
            HStack(spacing: 16) {
                infoChip("电量", "\(car.battery)%",
                         car.battery >= 60 ? Theme.textPrimary : Theme.warning)
                infoChip("续航", "\(car.mileage)km", Theme.textPrimary)
                infoChip("距离", distanceMeters > 0 ? "\(Int(distanceMeters))m" : "--",
                         Theme.textPrimary)
                Spacer(minLength: 0)
            }

            Spacer().frame(height: 12)

            // ===== 第三行：操作按钮（按状态切换）=====
            if occupiedByOthers {
                HStack(spacing: 8) {
                    Image(systemName: "lock.open")
                        .font(.system(size: 16))
                        .foregroundColor(Theme.warning)
                    Text("车辆正在骑行中，请换一辆")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Theme.warning)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Theme.warning.opacity(0.10)))
            } else if !app.riding && !app.tempParked {
                // 未开锁：开锁 + 唤铃
                HStack(spacing: 9) {
                    Button(action: { app.openLock() }) {
                        HStack(spacing: 6) {
                            Image(systemName: "lock.open").font(.system(size: 16))
                            Text("远程开锁").font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(app.loading ? Color(hex: 0xE3E7ED) : Theme.accent))
                    }
                    .disabled(app.loading)

                    ringButton(compact: false)
                }
            } else {
                // 已开锁 / 临停中：临时锁车(或恢复) + 唤铃 + 还车
                HStack(spacing: 9) {
                    Button(action: { app.tempParked ? app.tempUnlock() : app.tempPark() }) {
                        HStack(spacing: 6) {
                            Image(systemName: app.tempParked ? "lock.open" : "pause.circle")
                                .font(.system(size: 16))
                            Text(app.tempParked ? "恢复骑行" : "临时锁车")
                                .font(.system(size: 14, weight: .medium))
                        }
                        .foregroundColor(app.tempParked ? Theme.success : Theme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .stroke(app.tempParked ? Theme.success.opacity(0.45) : Theme.cardBorder,
                                    lineWidth: 1))
                    }
                    .disabled(app.loading)

                    ringButton(compact: true)

                    Button(action: { app.returnBike() }) {
                        Text("还车")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(app.loading ? Color(hex: 0xE3E7ED) : Theme.danger))
                    }
                    .disabled(app.loading)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Theme.cardBg)
            .shadow(color: .black.opacity(0.10), radius: 14, y: 4))
    }

    // 唤铃按钮（未开锁 / 骑行中都用；骑行中更紧凑）
    private func ringButton(compact: Bool) -> some View {
        Button(action: { app.ringBike() }) {
            HStack(spacing: compact ? 4 : 5) {
                if app.ringing {
                    ProgressView()
                        .scaleEffect(0.6)
                        .frame(width: 16, height: 16)
                } else {
                    Image(systemName: "bell.badge")
                        .font(.system(size: 16))
                }
                Text(app.ringing ? "唤铃中" : "唤铃")
                    .font(.system(size: compact ? 13 : 14, weight: .medium))
            }
            .foregroundColor(Theme.accent)
            .padding(.horizontal, compact ? 12 : 14)
            .frame(height: 46)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Theme.cardBorder, lineWidth: 1))
        }
        .disabled(app.loading || app.ringing)
    }

    // 状态胶囊
    private var stateChip: some View {
        let (text, color): (String, Color) = {
            if app.tempParked { return ("已临停", Theme.warning) }
            if app.riding { return ("骑行中", Theme.success) }
            return (car.stateText, Theme.textSecondary)
        }()
        return Text(text)
            .font(.system(size: 10, weight: .medium))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.12)))
    }

    // 小信息块
    private func infoChip(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(Theme.textTertiary)
            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(color)
        }
    }
}
