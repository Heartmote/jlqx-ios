import SwiftUI
import MapKit

// ===== 主界面：全屏地图 + 顶部标题栏 + 浮动登录卡片 + 车号搜索条 =====
// 结构 1:1 对齐 Android MainScreen.kt：地图铺满，控件浮在上面
struct ContentView: View {
    @EnvironmentObject var app: AppState
    @State private var showTokenDialog = false
    @State private var showSettings = false

    var body: some View {
        ZStack(alignment: .top) {
            // ---- 底层：全屏地图 ----
            Map(
                coordinateRegion: .constant(region),
                annotationItems: mapCars
            ) { car in
                MapAnnotation(coordinate: CLLocationCoordinate2D(latitude: car.lat, longitude: car.lng)) {
                    carMarker(car)
                }
            }
            .ignoresSafeArea()

            // ---- 上层：顶部栏 + 卡片 + 搜索条 ----
            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                ScrollView {
                    VStack(spacing: 8) {
                        // 登录卡片：未登录时显示（对齐 Android: st.needToken || account.isBlank）
                        if !app.isLoggedIn {
                            LoginCard(onTokenTap: { showTokenDialog = true })
                        }

                        // 车辆详情面板（已登录且有选中车辆时）
                        if app.isLoggedIn, let car = app.car {
                            CarPanel(car: car)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
                .scrollBounceBehavior(.basedOnSize)

                Spacer(minLength: 0)

                // 车号搜索条（浮在地图上方）
                searchBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)

                if !app.locationQuality.isEmpty {
                    Text(app.locationQuality)
                        .font(.system(size: 9))
                        .foregroundColor(Theme.textTertiary)
                        .padding(.bottom, 6)
                }
            }

            // 定位按钮（右下角悬浮）
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Button(action: { Task { await app.scanAroundMe() } }) {
                        Image(systemName: "location.fill")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(Theme.accent)
                            .frame(width: 48, height: 48)
                            .background(Circle().fill(Theme.cardBg))
                            .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
                    }
                    .padding(.trailing, 20)
                    .padding(.bottom, 100)
                }
            }
        }
        .task {
            if app.isLoggedIn { await app.scanAroundMe() }
        }
        .sheet(isPresented: $showTokenDialog) {
            TokenSheet()
                .environmentObject(app)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet()
                .environmentObject(app)
        }
        .alert(isPresented: .init(get: { !app.message.isEmpty }, set: { _ in app.message = "" })) {
            Alert(
                title: Text(app.messageOk ? "提示" : "错误"),
                message: Text(app.message),
                dismissButton: .default(Text("好"))
            )
        }
    }

    // MARK: - 顶部标题栏（对齐 MainScreen.kt:105-143）
    private var topBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("精灵骑行助手")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                Text(app.account.isEmpty ? "未登录" : app.account)
                    .font(.system(size: 11))
                    .foregroundColor(app.account.isEmpty ? Theme.textTertiary : Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 10)
            HStack(spacing: 6) {
                iconAction("creditcard") { }
                iconAction("key") { showTokenDialog = true }
                iconAction("gearshape") { showSettings = true }
            }
        }
        .padding(.vertical, 6)
    }

    private func iconAction(_ systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18))
                .foregroundColor(Theme.textSecondary)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.cardBg.opacity(0.9)))
        }
    }

    // MARK: - 车号搜索条（对齐 MainScreen.kt:346+）
    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15))
                .foregroundColor(Theme.textTertiary)
            TextField("输入 9 位车号", text: $app.carId)
                .keyboardType(.numberPad)
                .font(.system(size: 15))
                .foregroundColor(Theme.textPrimary)
                .onSubmit { Task { await app.queryCarById(app.carId) } }
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.cardBg)
        )
        .shadow(color: .black.opacity(0.1), radius: 8, y: 3)
    }

    // MARK: - 地图
    private var region: MKCoordinateRegion {
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: app.centerLat, longitude: app.centerLng),
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        )
    }

    // 骑行中只显示自己那辆，否则显示全部附近车辆（对齐 Android MainScreen.kt:176-200）
    private var mapCars: [NearCar] {
        if app.riding && !app.ridingCarId.isEmpty {
            let own = app.nearby.filter { $0.carId == app.ridingCarId }
            if !own.isEmpty { return own }
            if let d = app.car, d.carId == app.ridingCarId, d.lat != 0, d.lng != 0 {
                return [NearCar(carId: d.carId, lat: d.lat, lng: d.lng,
                               battery: d.battery, mileage: d.mileage, distance: 0)]
            }
            return own
        }
        return app.nearby
    }

    private func carMarker(_ car: NearCar) -> some View {
        VStack(spacing: 2) {
            Image(systemName: "bicycle")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 32, height: 32)
                .background(car.carId == app.ridingCarId ? Theme.accent : Theme.success)
                .clipShape(Circle())
                .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
        }
    }
}