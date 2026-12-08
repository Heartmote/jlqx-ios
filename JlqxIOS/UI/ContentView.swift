import SwiftUI
import MapKit

// ===== 主界面：地图 + 车辆列表 + 底部详情面板 ======
struct ContentView: View {
    @EnvironmentObject var app: AppState
    @State private var showLogin = false
    
    var body: some View {
        Group {
            if app.isLoggedIn {
                mainMap
            } else {
                LoginView()
            }
        }
        .task {
            if app.isLoggedIn { await app.scanAroundMe() }
        }
    }
    
    // 地图上显示的车辆：骑行中只保留自己那辆，否则显示附近全部
    private var mapCars: [NearCar] {
        if app.riding && !app.ridingCarId.isEmpty {
            let own = app.nearby.filter { $0.carId == app.ridingCarId }
            if !own.isEmpty { return own }
            // 兜底：用详情对象构造（临停后车不在附近列表里）
            if let d = app.car, d.carId == app.ridingCarId, d.lat != 0, d.lng != 0 {
                return [NearCar(carId: d.carId, lat: d.lat, lng: d.lng, battery: d.battery, mileage: d.mileage, distance: 0)]
            }
            return own
        }
        return app.nearby
    }
    
    private var mainMap: some View {
        ZStack(alignment: .bottom) {
            Map(
                coordinateRegion: .constant(region),
                annotationItems: mapCars
            ) { car in
                MapAnnotation(coordinate: CLLocationCoordinate2D(latitude: car.lat, longitude: car.lng)) {
                    carMarker(car)
                }
            }
            .ignoresSafeArea()
            
            // 顶部搜索栏
            VStack(spacing: 8) {
                searchBar
                if app.locationQuality.isEmpty == false {
                    Text(app.locationQuality)
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Theme.cardBg.opacity(0.9))
                        .cornerRadius(10)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 8)
            
            // 底部详情面板
            if let car = app.car {
                CarPanel(car: car)
            } else if app.nearbyLoading {
                HStack { ProgressView(); Text("加载附近车辆…") }
                    .padding()
                    .background(Theme.cardBg)
                    .cornerRadius(12)
                    .padding(.bottom, 24)
            }
        }
        .alert(isPresented: .init(get: { !app.message.isEmpty }, set: { _ in app.message = "" })) {
            Alert(title: Text(app.messageOk ? "提示" : "错误"), message: Text(app.message), dismissButton: .default(Text("好")))
        }
    }
    
    private var region: MKCoordinateRegion {
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: app.centerLat, longitude: app.centerLng),
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        )
    }
    
    private var searchBar: some View {
        HStack(spacing: 8) {
            TextField("输入 9 位车号", text: $app.carId)
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
            Button(action: { Task { await app.queryCarById(app.carId) } }) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.white)
                    .padding(8)
                    .background(Theme.accent)
                    .clipShape(Circle())
            }
            Button(action: { Task { await app.scanAroundMe() } }) {
                Image(systemName: "location")
                    .foregroundColor(.white)
                    .padding(8)
                    .background(Theme.accent)
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 16)
    }
    
    private func carMarker(_ car: NearCar) -> some View {
        VStack(spacing: 2) {
            Image(systemName: "bicycle")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 34, height: 34)
                .background(car.carId == app.ridingCarId ? Theme.accent : Theme.success)
                .clipShape(Circle())
                .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
            Text(car.carId)
                .font(.system(size: 9))
                .foregroundColor(Theme.textSecondary)
                .padding(.horizontal, 4)
                .background(Theme.cardBg.opacity(0.9))
                .cornerRadius(4)
        }
    }
}