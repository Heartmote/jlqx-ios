import Foundation

// 与 Android Defaults.kt 对齐。不内置任何账号令牌，每台设备登录自己的账号。
enum Defaults {
    static let token = ""
    static let pin = ""
    static let serviceId = ""
    static let carId = ""
    // 首次打开无定位记录时的地图兜底坐标（成都市中心，GCJ-02）
    static let fallbackLat = 30.5706
    static let fallbackLng = 104.0685
}