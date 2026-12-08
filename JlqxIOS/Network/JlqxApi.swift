import Foundation
import CryptoKit

// ===== 精灵骑行 API 客户端（与 Android JlqxApi.kt 逐行对齐）=====
// 签名：_s = SHA256(body + "_t=" + _t + platformSign)
final class JlqxApi {
    static let shared = JlqxApi()
    private init() {}

    private let platformSign = "baaa736828207439964309efde598b2a6ca3d9888cb6f1eaa03b2799b8c6780c"
    private let tenantId = "2395"
    private let appId = "wxb3d6ee81ebbd3fb3"
    private let version = "5.26.0"

    // ebike_account/ebike_marketing/ebike_pay/ebike_visual 前缀走 ALT_HOSTS
    private let altHosts = [
        "ebike-client-y.xiaoantech.com",
        "ebike-client.xiaoantech.com",
        "ebike-client-j.xiaoantech.com"
    ]
    private let altPrefixes = ["/ebike_account/", "/ebike_marketing/", "/ebike_pay/", "/ebike_visual/"]
    private let hosts = [
        "ebike-client.xiaoantech.com",
        "ebike-client-j.xiaoantech.com",
        "ebike-client-prod2.xiaoantech.com",
        "ebike-client-y.xiaoantech.com"
    ]

    private func hostsFor(_ path: String) -> [String] {
        altPrefixes.contains { path.hasPrefix($0) } ? altHosts : hosts
    }

    // 会话配置
    var accessToken: String = ""
    var pin: String = ""
    var deviceId: String = ""
    var lastRefreshError: String = ""

    private let refreshLock = NSLock()

    struct Result {
        let success: Bool
        let code: String
        let msg: String
        let data: [String: Any]?
        let rawData: Any?
    }

    // MARK: - 工具
    private func sha256(_ s: String) -> String {
        let d = Data(s.utf8)
        let hash = SHA256.hash(data: d)
        return hash.map { String(format: "%02x", $0) }.joined()
    }

    private func buildBody(_ payload: [String: Any?]) -> (body: String, t: Int64) {
        let t = Int64(Date().timeIntervalSince1970 * 1000)
        let traceId = "\(t)" + (0..<11).map { _ in String(Int.random(in: 0...9)) }.joined()
        var root: [String: Any] = [
            "platform": "wechat",
            "traceId": traceId,
            "deviceId": deviceId,
            "tenantId": tenantId,
            "version": version,
        ]
        for (k, v) in payload {
            switch v {
            case .none: root[k] = NSNull()
            case let x as [Any]: root[k] = x
            case let x as String: root[k] = x
            case let x as Int: root[k] = x
            case let x as Double: root[k] = x
            case let x as Bool: root[k] = x
            default: root[k] = String(describing: v)
            }
        }
        let body = String(data: (try! JSONSerialization.data(withJSONObject: root)), encoding: .utf8) ?? "{}"
        return (body, t)
    }

    // MARK: - 统一请求入口
    func call(_ path: String, payload: [String: Any?] = [:]) async -> Result {
        await rawCall(path, payload: payload, authOverride: nil, allowRefresh: true)
    }

    private func callWithBasic(_ path: String, payload: [String: Any?], auth: String) async -> Result {
        await rawCall(path, payload: payload, authOverride: auth, allowRefresh: false)
    }

    private func rawCall(
        _ path: String,
        payload: [String: Any?],
        authOverride: String?,
        allowRefresh: Bool
    ) async -> Result {
        // 请求前主动续期：剩余有效期不足 10 分钟先续期
        if allowRefresh && authOverride == nil && !accessToken.isEmpty {
            let expireAt = Prefs.shared.tokenExpireAt
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            if expireAt > 0 && now > expireAt - 10 * 60_000 {
                _ = await tryRefreshToken()
            }
        }

        let (body, t) = buildBody(payload)
        let sig = sha256(body + "_t=" + String(t) + platformSign)
        var lastError = ""

        for host in hostsFor(path) {
            guard let url = URL(string: "https://\(host)\(path)") else { continue }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.httpBody = Data(body.utf8)
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.setValue(String(t), forHTTPHeaderField: "_t")
            req.setValue(sig, forHTTPHeaderField: "_s")
            req.setValue("2.0", forHTTPHeaderField: "_ssv")
            req.setValue("zh-CN", forHTTPHeaderField: "accept-language")
            req.setValue(appId, forHTTPHeaderField: "X-App-Id")
            let auth = authOverride ?? (!accessToken.isEmpty ? "Bearer \(accessToken)" : "")
            if !auth.isEmpty { req.setValue(auth, forHTTPHeaderField: "Authorization") }

            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                if let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    let raw = obj["data"]
                    let code = (obj["code"] as? String) ?? ""
                    if allowRefresh && (code == "00005" || code == "00013" || code == "00015") {
                        if await tryRefreshToken() {
                            return await rawCall(path, payload: payload, authOverride: authOverride, allowRefresh: false)
                        }
                    }
                    return Result(
                        success: (obj["success"] as? Bool) ?? false,
                        code: code,
                        msg: (obj["msg"] as? String) ?? "",
                        data: raw as? [String: Any],
                        rawData: raw
                    )
                }
                lastError = "HTTP \((resp as? HTTPURLResponse)?.statusCode ?? 0)"
            } catch {
                lastError = error.localizedDescription
            }
        }
        return Result(success: false, code: "NET", msg: lastError, data: nil, rawData: nil)
    }

    // MARK: - 续期
    func tryRefreshToken() async -> Bool {
        refreshLock.lock()
        defer { refreshLock.unlock() }

        let rt = Prefs.shared.refreshToken
        guard !rt.isEmpty else {
            lastRefreshError = "没有续期凭证（refreshToken），无法自动续登"
            return false
        }
        let basic = "Basic " + Data("\(tenantId):xiaoantech".utf8).base64EncodedString()
        let r = await rawCall(
            "/oauth/token",
            payload: ["grant_type": "refresh_token", "refresh_token": rt],
            authOverride: basic,
            allowRefresh: false
        )
        guard r.success, let data = r.data else {
            lastRefreshError = {
                switch r.code {
                case "00015": return "登录会话已被小程序顶掉，续期凭证同时失效，需要重新获取令牌"
                case "00005", "00013": return "续期凭证已过期，需要重新登录"
                case "00006": return "续期请求未授权"
                default: return r.msg.isEmpty ? "续期失败（\(r.code)）" : r.msg
                }
            }()
            return false
        }
        guard let newToken = str(data, "accessToken"), !newToken.isEmpty else {
            lastRefreshError = "续期响应里没有 accessToken"
            return false
        }
        let newRefresh = str(data, "refreshToken")
        let expiresIn = num(data, "expiresIn")
        accessToken = newToken
        Prefs.shared.token = newToken
        if let nr = newRefresh, !nr.isEmpty { Prefs.shared.refreshToken = nr }
        if expiresIn > 0 {
            Prefs.shared.tokenExpireAt = Int64(Date().timeIntervalSince1970 * 1000) + Int64(expiresIn * 1000)
        }
        lastRefreshError = ""
        return true
    }

    // MARK: - JSON 取值辅助
    func str(_ o: [String: Any]?, _ key: String) -> String? {
        guard let v = o?[key] else { return nil }
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return nil
    }
    func num(_ o: [String: Any]?, _ key: String) -> Double {
        guard let v = o?[key] else { return 0 }
        return (v as? NSNumber)?.doubleValue ?? 0
    }
    func int(_ o: [String: Any]?, _ key: String) -> Int {
        guard let v = o?[key] else { return 0 }
        return (v as? NSNumber)?.intValue ?? 0
    }

    // MARK: - 车辆
    func getCar(_ carId: String) async -> Result {
        await call("/client/rent/getCarInfoData", payload: ["carId": carId])
    }
    func parseCar(_ obj: [String: Any]?) -> Car? {
        guard let obj = obj else { return nil }
        guard let carId = str(obj, "carId"), !carId.isEmpty else { return nil }
        return Car(
            carId: carId,
            imei: str(obj, "imei") ?? "",
            lat: num(obj, "lat"),
            lng: num(obj, "lng"),
            battery: int(obj, "restBattery"),
            mileage: int(obj, "restMileage"),
            ridingState: int(obj, "ridingState"),
            online: int(obj, "isOnline") == 1,
            serviceId: str(obj, "serviceId") ?? ""
        )
    }

    // MARK: - 开锁前置校验 + 开锁
    func ridePermission(_ car: Car) async -> Result {
        var payload: [String: Any?] = [
            "carId": car.carId,
            "userPin": pin,
            "userLat": car.lat,
            "userLng": car.lng,
            "agreeCancelBook": false,
            "protocolTypes": [1, 2],
        ]
        if !car.serviceId.isEmpty { payload["carServiceId"] = car.serviceId }
        return await call("/client/rent/ridePermission", payload: payload)
    }

    func parseRidePermission(_ r: Result) -> RidePermission {
        if !r.success {
            let hint: String = {
                switch r.code {
                case "00015": return "登录已被小程序顶掉（其他设备登录），请重新粘贴令牌"
                case "00005", "00013": return "令牌已过期，续期也失败，请重新粘贴令牌"
                case "00006": return "未授权，请先粘贴令牌"
                default: return r.msg.isEmpty ? "开锁前置校验失败（\(r.code)）" : r.msg
                }
            }()
            return RidePermission(allowed: false, blockedBy: 0, reason: hint)
        }
        guard let data = r.data else { return RidePermission(allowed: true, blockedBy: 0, reason: "") }
        let checkState = data["checkState"]
        let actions = data["action"] as? [[String: Any]]
        let tips = data["tips"] as? [[String: Any]]
        let checkStateEmpty: Bool = {
            if checkState == nil || checkState is NSNull { return true }
            if let s = checkState as? String { return s.isEmpty }
            return false
        }()
        let has506 = actions?.contains { int($0, "type") == 506 } ?? false
        if checkStateEmpty || has506 {
            let first = actions?.first
            let type = int(first, "type")
            let txt = str(first, "msg") ?? str(first, "content") ?? str(first, "title") ?? ""
            let reason: String = {
                if !txt.isEmpty { return txt }
                switch type {
                case 506: return "余额不足，无法开锁"
                case 101, 103: return "需要先完成实名认证"
                case 102: return "需要先完成人脸识别"
                case 200: return "当前有未结束的行程"
                case 1000, 1001: return "存在未支付订单"
                default: return "开锁条件不满足（code=\(type)）"
                }
            }()
            return RidePermission(allowed: false, blockedBy: type, reason: reason)
        }
        let hasTips = (tips?.count ?? 0) > 0
        return RidePermission(allowed: true, blockedBy: 0, reason: hasTips ? "有提示项，但可继续开锁" : "")
    }

    func openBike(_ car: Car) async -> Result {
        await call("/client/rent/network/ride", payload: [
            "userLat": car.lat, "userLng": car.lng, "carId": car.carId,
            "userPin": pin, "bookId": "",
        ])
    }

    // MARK: - 骑行信息 / 还车
    func getRideInfo(lat: Double, lng: Double) async -> Result {
        await call("/client/rent/getRideInfo", payload: ["userPin": pin, "userLat": lat, "userLng": lng])
    }
    func returnBike(_ car: Car, orderId: String) async -> Result {
        _ = await call("/client/rent/returnPermission", payload: [
            "carId": car.carId, "orderId": orderId, "userLat": car.lat, "userLng": car.lng, "userPin": pin,
        ])
        return await call("/client/rent/network/return", payload: [
            "carId": car.carId, "orderId": orderId, "userLat": car.lat, "userLng": car.lng, "userPin": pin,
        ])
    }
    func personInfo() async -> Result {
        await call("/client/user/user/personInfoV2")
    }

    // MARK: - 短信登录
    func normalizePhone(_ raw: String) -> String {
        let digits = raw.filter { $0.isNumber }
        if digits.count == 11 && digits.hasPrefix("1") { return "+86-\(digits)" }
        if digits.count == 13 && digits.hasPrefix("86") { return "+86-" + String(digits.dropFirst(2)) }
        if raw.hasPrefix("+86-") { return raw }
        return raw
    }
    func sendSmsCode(_ phone: String) async -> Result {
        await call("/client/code/send", payload: ["phone": normalizePhone(phone), "scene": 1])
    }
    func loginBeforeSendCode(_ phone: String) async -> Result {
        await call("/client/user/loginBeforeSendCode", payload: ["phone": normalizePhone(phone)])
    }
    func loginBySms(_ phone: String, code: String) async -> Result {
        let basic = "Basic " + Data("\(tenantId):xiaoantech".utf8).base64EncodedString()
        return await callWithBasic("/oauth/token", payload: [
            "grant_type": "phone_code", "phone": normalizePhone(phone), "messageCode": code,
        ], auth: basic)
    }

    // MARK: - 附近车辆（网格并发）
    func getNearCars(serviceId: String, lat: Double, lng: Double, radius: Int = 1000, showBookCar: Bool = false) async -> Result {
        await call("/client/paas/device/eBikeLocationV2", payload: [
            "lat": lat, "lng": lng, "serviceId": serviceId, "userPin": pin,
            "showBookCar": showBookCar, "radius": radius,
        ])
    }

    func getCarsInGrid(serviceId: String, centerLat: Double, centerLng: Double, radiusMeters: Int = 800, gridSize: Int = 3, fastMode: Bool = false) async -> [NearCar] {
        var merged: [String: NearCar] = [:]
        func merge(_ list: [NearCar]) {
            for car in list {
                if let old = merged[car.carId] {
                    if car.distance < old.distance { merged[car.carId] = car }
                } else { merged[car.carId] = car }
            }
        }
        if fastMode {
            let r = await getNearCars(serviceId: serviceId, lat: centerLat, lng: centerLng, radius: radiusMeters)
            merge(parseNearCars(r.rawData, userLat: centerLat, userLng: centerLng))
            return merged.values.sorted { $0.distance < $1.distance }
        }
        let half = (gridSize - 1) / 2
        let step = Double(radiusMeters) / 111_000.0
        var points: [(Double, Double)] = []
        for dy in -half...half {
            for dx in -half...half { points.append((centerLat + Double(dy) * step, centerLng + Double(dx) * step)) }
        }
        await withTaskGroup(of: [NearCar].self) { group in
            for (la, ln) in points {
                group.addTask {
                    let r = await self.getNearCars(serviceId: serviceId, lat: la, lng: ln, radius: radiusMeters)
                    return self.parseNearCars(r.rawData, userLat: centerLat, userLng: centerLng)
                }
            }
            for await list in group { merge(list) }
        }
        return merged.values.sorted { $0.distance < $1.distance }
    }

    func parseNearCars(_ obj: Any?, userLat: Double, userLng: Double) -> [NearCar] {
        var arr: [[String: Any]] = []
        if let a = obj as? [[String: Any]] { arr = a }
        else if let o = obj as? [String: Any] { arr = (o["list"] ?? o["cars"]) as? [[String: Any]] ?? [] }
        var out: [NearCar] = []
        for o in arr {
            guard let id = str(o, "carId") ?? str(o, "carNo") else { continue }
            let la = num(o, "lat")
            let ln = num(o, "lng")
            let serverDist = num(o, "distance")
            out.append(NearCar(
                carId: id, lat: la, lng: ln,
                battery: int(o, "restBattery"),
                mileage: int(o, "restMileage"),
                distance: serverDist > 0 ? serverDist : (la != 0 && ln != 0 ? Self.haversine(userLat, userLng, la, ln) : 0)
            ))
        }
        return out.sorted { $0.distance < $1.distance }
    }

    // MARK: - 唤铃 / 临停
    func ringBike(carId: String, imei: String) async -> Result {
        let clean = imei.trimmingCharacters(in: .whitespaces)
        if clean.isEmpty { return Result(success: false, code: "NO_IMEI", msg: "车辆信息里没有 imei，请先刷新车辆再唤铃", data: nil, rawData: nil) }
        let first = await call("/client/paas/device/carSearchVoice", payload: ["imei": clean])
        if first.success { return first }
        var full: [String: Any?] = ["imei": clean]
        if !carId.isEmpty { full["carId"] = carId }
        if !Prefs.shared.serviceId.isEmpty { full["serviceId"] = Prefs.shared.serviceId }
        if !pin.isEmpty { full["userPin"] = pin }
        let second = await call("/client/paas/device/carSearchVoice", payload: full)
        return second.success ? second : first
    }

    func tempPark(carId: String, orderId: String, lat: Double, lng: Double) async -> Result {
        var body: [String: Any?] = ["carId": carId, "userPin": pin, "userLat": lat, "userLng": lng]
        if !orderId.isEmpty { body["orderId"] = orderId }
        return await call("/client/rent/tempParking", payload: body)
    }
    func endParking(carId: String, orderId: String, lat: Double, lng: Double) async -> Result {
        var body: [String: Any?] = ["carId": carId, "userPin": pin, "userLat": lat, "userLng": lng]
        if !orderId.isEmpty { body["orderId"] = orderId }
        return await call("/client/rent/endParking", payload: body)
    }
    func tempUnlock(carId: String, orderId: String, lat: Double, lng: Double) async -> Result {
        var body: [String: Any?] = ["carId": carId, "userPin": pin, "userLat": lat, "userLng": lng]
        if !orderId.isEmpty { body["orderId"] = orderId }
        return await call("/client/rent/tempUnlock", payload: body)
    }

    func parseTempParked(_ data: [String: Any]?) -> Bool {
        guard let data = data else { return false }
        let start = data["currentTempParkingStartTime"]
        if start == nil || start is NSNull { return false }
        let text = (start as? String) ?? ""
        return !text.isEmpty && text != "null" && text != "0"
    }

    // MARK: - 订单 / 钱包 / 骑行卡
    func orderList(pageNum: Int = 1, pageSize: Int = 20, orderStatus: Int? = nil) async -> Result {
        var p: [String: Any?] = ["userPin": pin, "pageNum": pageNum, "pageSize": pageSize]
        if let os = orderStatus { p["orderStatus"] = os }
        return await call("/client/order/list", payload: p)
    }
    func orderDetail(_ orderId: String) async -> Result {
        await call("/client/order/detail", payload: ["userPin": pin, "orderId": orderId])
    }
    // /ebike_account/* 和 /ebike_marketing/* 用 pin 不是 userPin
    func walletInfo(serviceId: String = "") async -> Result {
        var p: [String: Any?] = ["pin": pin]
        if !serviceId.isEmpty { p["serviceId"] = serviceId }
        return await call("/ebike_account/wallet/client/get_wallet_info", payload: p)
    }
    func userAccount(serviceId: String = "") async -> Result {
        var p: [String: Any?] = ["pin": pin]
        if !serviceId.isEmpty { p["serviceId"] = serviceId }
        return await call("/ebike_account/user_account/client/user_account", payload: p)
    }
    func myRidingCards(serviceId: String = "") async -> Result {
        var p: [String: Any?] = ["pin": pin]
        if !serviceId.isEmpty { p["serviceId"] = serviceId }
        return await call("/ebike_account/riding_card/client/get_riding_card", payload: p)
    }
    func rechargeList(serviceId: String = "") async -> Result {
        var p: [String: Any?] = ["pin": pin]
        if !serviceId.isEmpty { p["serviceId"] = serviceId }
        return await call("/ebike_marketing/activity/client/app/get_recharge_config", payload: p)
    }
    func ridingCardShop(serviceId: String) async -> Result {
        await call("/ebike_marketing/riding_config/client/riding_cards_config_details_v2", payload: ["pin": pin, "serviceId": serviceId])
    }
    func buyRidingCard(cardId: String, serviceId: String, payType: Int = 1) async -> Result {
        await call("/client/rent/buyingOrder", payload: ["userPin": pin, "cardId": cardId, "serviceId": serviceId, "payType": payType])
    }

    func pickList(_ el: Any?) -> [[String: Any]]? {
        if let a = el as? [[String: Any]] { return a }
        if let o = el as? [String: Any] { return (o["list"] ?? o["records"] ?? o["data"] ?? o["rows"]) as? [[String: Any]] }
        return nil
    }

    static func haversine(_ lat1: Double, _ lng1: Double, _ lat2: Double, _ lng2: Double) -> Double {
        let r = 6371000.0
        let dLat = (lat2 - lat1) * .pi / 180
        let dLng = (lng2 - lng1) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * .pi / 180) * cos(lat2 * .pi / 180) * sin(dLng / 2) * sin(dLng / 2)
        return 2 * r * asin(sqrt(a))
    }
}