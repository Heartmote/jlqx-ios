import Foundation
import CoreLocation

// ===== 定位（与 Android Locator.kt 对齐的精度分级策略）=====
// iOS CoreLocation 返回的是 WGS-84，喂给 MapKit 前需转 GCJ-02。
final class Locator: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = Locator()

    @Published var authorizationDenied = false
    @Published var lastFix: Fix?

    struct Fix {
        let lat: Double
        let lng: Double
        let accuracy: Double
        let rawLat: Double
        let rawLng: Double
        var quality: String {
            if accuracy <= 10 { return "GPS 高精度" }
            if accuracy <= 50 { return "GPS 精确" }
            if accuracy <= 100 { return "较精确" }
            return "粗略"
        }
        var coarse: Bool { accuracy > 100 }
    }

    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<Fix?, Never>?

    override private init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func requestPermission() {
        manager.requestWhenInUseAuthorization()
    }

    // 取一次定位：拿到点就返回，绝不无限等
    func getCurrent(timeoutMs: Int64 = 14_000) async -> Fix? {
        let auth = manager.authorizationStatus
        if auth == .denied || auth == .restricted {
            authorizationDenied = true
            return nil
        }
        if auth == .notDetermined { requestPermission() }

        return await withTaskGroup(of: Fix?.self) { group in
            group.addTask { await self.oneShot() }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(timeoutMs) * 1_000_000)
                return nil
            }
            var result: Fix? = nil
            for await fix in group {
                if fix != nil { result = fix; break }
            }
            group.cancelAll()
            return result
        }
    }

    private func oneShot() async -> Fix? {
        await withCheckedContinuation { cont in
            continuation = cont
            manager.startUpdatingLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        let rawLat = loc.coordinate.latitude
        let rawLng = loc.coordinate.longitude
        let gcj = CoordTransform.wgs84ToGcj02(rawLat, rawLng)
        let fix = Fix(lat: gcj.lat, lng: gcj.lng, accuracy: loc.horizontalAccuracy, rawLat: rawLat, rawLng: rawLng)
        lastFix = fix
        manager.stopUpdatingLocation()
        continuation?.resume(returning: fix)
        continuation = nil
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let auth = manager.authorizationStatus
        if auth == .denied || auth == .restricted { authorizationDenied = true }
    }
}