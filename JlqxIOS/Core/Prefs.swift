import Foundation

// ===== 持久化存储，与 Android Prefs.kt 字段对齐 ======
final class Prefs {
    static let shared = Prefs()
    private let d = UserDefaults.standard
    private init() {}

    var token: String { get { d.string(forKey: "token") ?? "" } set { d.set(newValue, forKey: "token") } }
    var refreshToken: String { get { d.string(forKey: "refreshToken") ?? "" } set { d.set(newValue, forKey: "refreshToken") } }
    var tokenExpireAt: Int64 { get { Int64(d.double(forKey: "tokenExpireAt")) } set { d.set(Double(newValue), forKey: "tokenExpireAt") } }
    var pin: String { get { d.string(forKey: "pin") ?? "" } set { d.set(newValue, forKey: "pin") } }
    var serviceId: String { get { d.string(forKey: "serviceId") ?? "" } set { d.set(newValue, forKey: "serviceId") } }
    var account: String { get { d.string(forKey: "account") ?? "" } set { d.set(newValue, forKey: "account") } }
    var carId: String { get { d.string(forKey: "carId") ?? "" } set { d.set(newValue, forKey: "carId") } }

    var deviceId: String {
        get {
            if let old = d.string(forKey: "deviceId"), !old.isEmpty { return old }
            let v = buildDeviceId()
            d.set(v, forKey: "deviceId")
            return v
        }
        set { d.set(newValue, forKey: "deviceId") }
    }

    private func buildDeviceId() -> String {
        let ts = String(Int64(Date().timeIntervalSince1970 * 1000))
        let rnd = String(Int.random(in: 100000...999999))
        return String((ts + rnd).prefix(19))
    }

    var lastLat: Double { get { d.double(forKey: "lastLat") } set { d.set(newValue, forKey: "lastLat") } }
    var lastLng: Double { get { d.double(forKey: "lastLng") } set { d.set(newValue, forKey: "lastLng") } }
    var lastLocTime: Int64 { get { Int64(d.double(forKey: "lastLocTime")) } set { d.set(Double(newValue), forKey: "lastLocTime") } }
    var lastLocFresh: Bool { Int64(Date().timeIntervalSince1970 * 1000) - lastLocTime < 10 * 60 * 1000 }

    var history: String { get { d.string(forKey: "history") ?? "" } set { d.set(newValue, forKey: "history") } }
    var fastStartup: Bool { get { d.object(forKey: "fastStartup") as? Bool ?? true } set { d.set(newValue, forKey: "fastStartup") } }
    var cachedNearby: String { get { d.string(forKey: "cachedNearby") ?? "" } set { d.set(newValue, forKey: "cachedNearby") } }
    var cachedNearbyTime: Int64 { get { Int64(d.double(forKey: "cachedNearbyTime")) } set { d.set(Double(newValue), forKey: "cachedNearbyTime") } }

    func saveNearbySnapshot(json: String, at: Int64) {
        cachedNearby = json
        cachedNearbyTime = at
    }

    func clearNearbySnapshot() {
        d.removeObject(forKey: "cachedNearby")
        d.removeObject(forKey: "cachedNearbyTime")
    }

    func addHistory(_ carId: String) {
        let id = carId.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else { return }
        var list = history.split(separator: ",").map(String.init).filter { !$0.isEmpty }
        list.removeAll { $0 == id }
        list.insert(id, at: 0)
        history = list.prefix(5).joined(separator: ",")
    }
}