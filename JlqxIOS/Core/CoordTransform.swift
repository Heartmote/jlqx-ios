import Foundation

// ===== 坐标系转换：WGS-84 → GCJ-02（与 Android CoordTransform.kt 逐行对齐）=====
// Android LocationManager/GPS 原始坐标 = WGS-84；
// 腾讯地图/高德/苹果 MapKit 在中国大陆 = GCJ-02；
// 不转换会系统性偏移 300~700 米。
enum CoordTransform {
    private static let PI = Double.pi
    private static let A = 6378245.0
    private static let EE = 0.00669342162296594323

    static func outOfChina(_ lat: Double, _ lng: Double) -> Bool {
        lng < 72.004 || lng > 137.8347 || lat < 0.8293 || lat > 55.8271
    }

    private static func transformLat(_ x: Double, _ y: Double) -> Double {
        var ret = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * sqrt(abs(x))
        ret += (20.0 * sin(6.0 * x * PI) + 20.0 * sin(2.0 * x * PI)) * 2.0 / 3.0
        ret += (20.0 * sin(y * PI) + 40.0 * sin(y / 3.0 * PI)) * 2.0 / 3.0
        ret += (160.0 * sin(y / 12.0 * PI) + 320.0 * sin(y * PI / 30.0)) * 2.0 / 3.0
        return ret
    }

    private static func transformLng(_ x: Double, _ y: Double) -> Double {
        var ret = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * sqrt(abs(x))
        ret += (20.0 * sin(6.0 * x * PI) + 20.0 * sin(2.0 * x * PI)) * 2.0 / 3.0
        ret += (20.0 * sin(x * PI) + 40.0 * sin(x / 3.0 * PI)) * 2.0 / 3.0
        ret += (150.0 * sin(x / 12.0 * PI) + 300.0 * sin(x / 30.0 * PI)) * 2.0 / 3.0
        return ret
    }

    static func wgs84ToGcj02(_ lat: Double, _ lng: Double) -> (lat: Double, lng: Double) {
        if lat == 0.0 || lng == 0.0 { return (lat, lng) }
        if outOfChina(lat, lng) { return (lat, lng) }

        var dLat = transformLat(lng - 105.0, lat - 35.0)
        var dLng = transformLng(lng - 105.0, lat - 35.0)

        let radLat = lat / 180.0 * PI
        var magic = sin(radLat)
        magic = 1 - EE * magic * magic
        let sqrtMagic = sqrt(magic)

        dLat = (dLat * 180.0) / ((A * (1 - EE)) / (magic * sqrtMagic) * PI)
        dLng = (dLng * 180.0) / (A / sqrtMagic * cos(radLat) * PI)

        return (lat + dLat, lng + dLng)
    }

    static func gcj02ToWgs84(_ lat: Double, _ lng: Double) -> (lat: Double, lng: Double) {
        if lat == 0.0 || lng == 0.0 { return (lat, lng) }
        if outOfChina(lat, lng) { return (lat, lng) }

        var wgsLat = lat
        var wgsLng = lng
        for _ in 0..<3 {
            let t = wgs84ToGcj02(wgsLat, wgsLng)
            wgsLat += lat - t.lat
            wgsLng += lng - t.lng
        }
        return (wgsLat, wgsLng)
    }
}