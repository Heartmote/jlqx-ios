import Foundation
import SwiftUI

// ===== 全局状态 + 业务逻辑（与 Android MainViewModel 对齐）=====
@MainActor
final class AppState: ObservableObject {
    // 登录态
    @Published var isLoggedIn: Bool = false
    @Published var account: String = ""
    @Published var loginPhone: String = ""
    @Published var loginCode: String = ""
    @Published var codeSent: Bool = false
    @Published var codeCountdown: Int = 0
    @Published var loggingIn: Bool = false

    // 地图 / 车辆
    @Published var loading: Bool = false
    @Published var ringing: Bool = false
    @Published var carId: String = ""
    @Published var car: Car?
    @Published var orderId: String = ""
    @Published var riding: Bool = false
    @Published var tempParked: Bool = false
    @Published var ridingCarId: String = ""
    @Published var nearby: [NearCar] = []
    @Published var nearbyLoading: Bool = false
    @Published var history: [String] = []
    @Published var serviceId: String = ""

    // 定位
    @Published var myLat: Double = 0
    @Published var myLng: Double = 0
    @Published var centerLat: Double = Defaults.fallbackLat
    @Published var centerLng: Double = Defaults.fallbackLng
    @Published var focusLat: Double = 0
    @Published var focusLng: Double = 0
    @Published var focusTick: Int = 0
    @Published var locationQuality: String = ""

    // 提示
    @Published var message: String = ""
    @Published var messageOk: Bool = true

    // 钱包 / 订单
    @Published var walletLoading: Bool = false
    @Published var balance: Double = 0
    @Published var deposit: Double = 0
    @Published var orders: [OrderItem] = []
    @Published var myCards: [CardItem] = []
    @Published var shopCards: [CardItem] = []
    @Published var rechargeOptions: [Double] = []

    init() {
        JlqxApi.shared.accessToken = Prefs.shared.token
        JlqxApi.shared.pin = Prefs.shared.pin
        JlqxApi.shared.deviceId = Prefs.shared.deviceId
        serviceId = Prefs.shared.serviceId
        account = Prefs.shared.account
        history = Prefs.shared.history.split(separator: ",").map(String.init).filter { !$0.isEmpty }
        isLoggedIn = !Prefs.shared.token.isEmpty
        if Prefs.shared.lastLocFresh {
            myLat = Prefs.shared.lastLat
            myLng = Prefs.shared.lastLng
            centerLat = myLat
            centerLng = myLng
        }
        // 冷启动先用上次的附近车辆填图，避免地图空白（对齐 Android restoreNearbyCache）
        restoreNearbyCache()
        // 启动自动刷新循环（对齐 Android startAutoRefreshLoop）
        startAutoRefreshLoop()
    }

    func show(_ text: String, ok: Bool = true) {
        message = text
        messageOk = ok
    }

    // MARK: - 登录
    func sendCode() {
        let phone = loginPhone.trimmingCharacters(in: .whitespaces)
        guard !phone.isEmpty else { show("请输入手机号", ok: false); return }
        Task {
            let pre = await JlqxApi.shared.loginBeforeSendCode(phone)
            if !pre.success && pre.code == "00026" {
                show("短信发送太频繁，请稍后再试", ok: false)
                return
            }
            let r = await JlqxApi.shared.sendSmsCode(phone)
            if r.success {
                codeSent = true
                show("验证码已发送")
                startCountdown()
            } else {
                show(r.msg.isEmpty ? "发送失败（\(r.code)）" : r.msg, ok: false)
            }
        }
    }

    private func startCountdown() {
        codeCountdown = 60
        Task {
            while codeCountdown > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if codeCountdown > 0 { codeCountdown -= 1 }
            }
        }
    }

    func login() {
        let phone = loginPhone.trimmingCharacters(in: .whitespaces)
        let code = loginCode.trimmingCharacters(in: .whitespaces)
        guard !code.isEmpty else { show("请输入验证码", ok: false); return }
        loggingIn = true
        Task {
            let r = await JlqxApi.shared.loginBySms(phone, code: code)
            loggingIn = false
            if r.success, let data = r.data {
                applyLogin(data)
                isLoggedIn = true
                show("登录成功")
            } else {
                show(r.msg.isEmpty ? "登录失败（\(r.code)）" : r.msg, ok: false)
            }
        }
    }

    private func applyLogin(_ data: [String: Any]) {
        let token = JlqxApi.shared.str(data, "accessToken") ?? ""
        let refresh = JlqxApi.shared.str(data, "refreshToken") ?? ""
        let pin = JlqxApi.shared.str(data, "pin") ?? JlqxApi.shared.str(data, "userPin") ?? ""
        let sid = JlqxApi.shared.str(data, "serviceId") ?? ""
        let expiresIn = JlqxApi.shared.num(data, "expiresIn")
        JlqxApi.shared.accessToken = token
        JlqxApi.shared.pin = pin
        Prefs.shared.token = token
        if !refresh.isEmpty { Prefs.shared.refreshToken = refresh }
        if !pin.isEmpty { Prefs.shared.pin = pin }
        if !sid.isEmpty { Prefs.shared.serviceId = sid; serviceId = sid }
        if expiresIn > 0 { Prefs.shared.tokenExpireAt = Int64(Date().timeIntervalSince1970 * 1000) + Int64(expiresIn * 1000) }
        Prefs.shared.account = loginPhone.trimmingCharacters(in: .whitespaces)
        account = loginPhone.trimmingCharacters(in: .whitespaces)
    }

    func logout() {
        JlqxApi.shared.accessToken = ""
        JlqxApi.shared.pin = ""
        Prefs.shared.token = ""
        Prefs.shared.refreshToken = ""
        Prefs.shared.pin = ""
        isLoggedIn = false
        car = nil
        riding = false
        tempParked = false
        ridingCarId = ""
        orderId = ""
    }

    // MARK: - 令牌登录（对齐 Android saveToken）
    /// 支持两种粘贴：纯 accessToken，或整段 JSON（含 accessToken/refreshToken/pin）
    func applyToken(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            show("请先填入你自己的登录令牌", ok: false)
            return
        }

        var token = text
        var refresh = ""
        var pin = ""

        // 尝试按 JSON 解析（整段粘贴场景）
        if let data = text.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            token = (obj["accessToken"] as? String) ?? (obj["token"] as? String) ?? ""
            refresh = (obj["refreshToken"] as? String) ?? ""
            pin = (obj["pin"] as? String) ?? (obj["userPin"] as? String) ?? ""
        }

        guard !token.isEmpty else {
            show("令牌为空或格式不对", ok: false)
            return
        }

        JlqxApi.shared.accessToken = token
        Prefs.shared.token = token
        if !refresh.isEmpty {
            Prefs.shared.refreshToken = refresh
        }
        if !pin.isEmpty {
            JlqxApi.shared.pin = pin
            Prefs.shared.pin = pin
        }
        Prefs.shared.account = "令牌登录"
        account = "令牌登录"
        isLoggedIn = true
        show("令牌已保存")

        Task { await scanAroundMe() }
    }

    // MARK: - 恢复登录（对齐 Android restoreLogin）
    func restoreLogin() async {
        guard !Prefs.shared.refreshToken.isEmpty else {
            show("没有可用的续期凭证，请重新登录", ok: false)
            return
        }
        loading = true
        show("正在恢复登录…")
        let ok = await JlqxApi.shared.tryRefreshToken()
        loading = false
        if ok {
            isLoggedIn = true
            show("登录已恢复，可以正常用车")
        } else {
            let why = JlqxApi.shared.lastRefreshError.isEmpty ? "续期凭证已失效" : JlqxApi.shared.lastRefreshError
            show("恢复失败：\(why)。请在微信里登录一次小程序后重新粘贴令牌", ok: false)
        }
    }

    // MARK: - 刷新账号信息
    func refreshAccount() async {
        let r = await JlqxApi.shared.personInfo()
        guard r.success, let data = r.data else {
            show(r.msg.isEmpty ? "刷新失败（\(r.code)）" : r.msg, ok: false)
            return
        }
        if let nick = JlqxApi.shared.str(data, "nickname"), !nick.isEmpty {
            account = nick
            Prefs.shared.account = nick
        }
        if let sid = JlqxApi.shared.str(data, "serviceId"), !sid.isEmpty {
            serviceId = sid
            Prefs.shared.serviceId = sid
        }
        show("账号已刷新")
    }

    // MARK: - 定位
    func scanAroundMe() async {
        Locator.shared.requestPermission()
        guard let fix = await Locator.shared.getCurrent() else {
            show("定位失败，请到空旷处或检查定位权限", ok: false)
            return
        }
        myLat = fix.lat
        myLng = fix.lng
        locationQuality = fix.quality
        centerLat = fix.lat
        centerLng = fix.lng
        Prefs.shared.lastLat = fix.lat
        Prefs.shared.lastLng = fix.lng
        Prefs.shared.lastLocTime = Int64(Date().timeIntervalSince1970 * 1000)
        await loadNearby(centerLat, centerLng)
        // 定位到手后自动恢复骑行状态（控件状态跟随服务端）
        await syncMyRidingState(lat: fix.lat, lng: fix.lng)
    }

    func loadNearby(_ lat: Double, _ lng: Double, fast: Bool = false) async {
        let sid = serviceId.isEmpty ? Prefs.shared.serviceId : serviceId
        nearbyLoading = true
        let list = await JlqxApi.shared.getCarsInGrid(serviceId: sid, centerLat: lat, centerLng: lng, fastMode: fast)
        nearbyLoading = false
        nearby = list
        if !list.isEmpty { saveNearbyCache(list) }
        if list.isEmpty { show("附近暂无车辆") }
    }

    // MARK: - 查车
    func queryCarById(_ id: String) async {
        let cid = id.trimmingCharacters(in: .whitespaces)
        guard cid.count >= 8 else { show("车号格式不对（应为 9 位）", ok: false); return }
        loading = true
        let r = await JlqxApi.shared.getCar(cid)
        let car = JlqxApi.shared.parseCar(r.data)
        loading = false
        if r.success, let car = car {
            Prefs.shared.addHistory(cid)
            history = Prefs.shared.history.split(separator: ",").map(String.init).filter { !$0.isEmpty }
            var mine = false
            var myOrderId = ""
            var parked = false
            let ri = await JlqxApi.shared.getRideInfo(lat: car.lat, lng: car.lng)
            if ri.success {
                let orderCarId = JlqxApi.shared.str(ri.data, "carId") ?? ""
                let oid = JlqxApi.shared.str(ri.data, "orderId") ?? ""
                parked = JlqxApi.shared.parseTempParked(ri.data)
                if orderCarId == car.carId && !oid.isEmpty { mine = true; myOrderId = oid }
            }
            self.car = car
            riding = mine
            orderId = mine ? myOrderId : ""
            tempParked = parked
            centerLat = car.lat
            centerLng = car.lng
            focusLat = car.lat
            focusLng = car.lng
            focusTick += 1
            show(mine ? "这是你正在骑的车" : "车辆信息已更新")
        } else {
            if r.code == "11027" {
                self.car = nil
                show("该车已不可用（可能已被骑走或下线）", ok: false)
            } else {
                show(r.msg.isEmpty ? "查车失败" : r.msg, ok: false)
            }
        }
    }

    // MARK: - 开锁
    func openLock() {
        guard let car = car else { show("请先查询车辆", ok: false); return }
        loading = true
        Task {
            let perm = await JlqxApi.shared.ridePermission(car)
            let parsed = JlqxApi.shared.parseRidePermission(perm)
            if !parsed.allowed {
                loading = false
                show(parsed.reason, ok: false)
                return
            }
            let r = await JlqxApi.shared.openBike(car)
            loading = false
            if r.success {
                riding = true
                ridingCarId = car.carId
                let ri = await JlqxApi.shared.getRideInfo(lat: car.lat, lng: car.lng)
                if ri.success { orderId = JlqxApi.shared.str(ri.data, "orderId") ?? "" }
                show("开锁成功")
            } else {
                show(r.msg.isEmpty ? "开锁失败（\(r.code)）" : r.msg, ok: false)
            }
        }
    }

    // MARK: - 骑行状态同步（重启恢复真实状态）
    func syncMyRidingState(lat: Double = 0, lng: Double = 0) async {
        let la = lat != 0 ? lat : (myLat != 0 ? myLat : centerLat)
        let ln = lng != 0 ? lng : (myLng != 0 ? myLng : centerLng)
        let ri = await JlqxApi.shared.getRideInfo(lat: la, lng: ln)
        guard ri.success, let data = ri.data else {
            riding = false; ridingCarId = ""; orderId = ""; tempParked = false
            return
        }
        let carId = JlqxApi.shared.str(data, "carId") ?? ""
        let oid = JlqxApi.shared.str(data, "orderId") ?? ""
        if carId.isEmpty || oid.isEmpty {
            riding = false; ridingCarId = ""; orderId = ""; tempParked = false
            return
        }
        ridingCarId = carId
        // 走既有的 queryCarById，让控件状态从服务端来
        await queryCarById(carId)
    }

    // MARK: - 还车
    func returnBike() {
        guard let car = car else { return }
        guard riding else { show("这不是你租的车，无法还车", ok: false); return }
        loading = true
        Task {
            var oid = orderId
            if oid.isEmpty {
                let ri = await JlqxApi.shared.getRideInfo(lat: car.lat, lng: car.lng)
                let orderCarId = JlqxApi.shared.str(ri.data, "carId") ?? ""
                if orderCarId != car.carId {
                    loading = false
                    riding = false
                    show("这不是你租的车，无法还车", ok: false)
                    return
                }
                oid = JlqxApi.shared.str(ri.data, "orderId") ?? ""
            }
            if oid.isEmpty {
                loading = false
                show("找不到该车的订单，无法还车", ok: false)
                return
            }
            let r = await JlqxApi.shared.returnBike(car, orderId: oid)
            loading = false
            riding = !r.success
            orderId = r.success ? "" : oid
            if r.success {
                ridingCarId = ""
                tempParked = false
            }
            show(r.success ? "还车成功" : (r.msg.isEmpty ? "还车失败" : r.msg), ok: r.success)
        }
    }

    // MARK: - 临时锁车 / 恢复骑行
    func tempPark() {
        guard let car = car else { show("请先查询车辆", ok: false); return }
        let lat = myLat != 0 ? myLat : car.lat
        let lng = myLng != 0 ? myLng : car.lng
        loading = true
        Task {
            var oid = orderId
            var cid = car.carId
            let ri = await JlqxApi.shared.getRideInfo(lat: lat, lng: lng)
            if ri.success, let data = ri.data {
                let rc = JlqxApi.shared.str(data, "carId") ?? ""
                let o = JlqxApi.shared.str(data, "orderId") ?? ""
                if !rc.isEmpty { cid = rc }
                if !o.isEmpty { oid = o }
                riding = true
                orderId = oid
                tempParked = JlqxApi.shared.parseTempParked(data)
            } else if ri.code == "15007" || ri.code == "00004" {
                loading = false
                riding = false
                show("你当前没有进行中的骑行订单，无法临时锁车", ok: false)
                return
            }
            guard !oid.isEmpty else {
                loading = false
                show("没查到订单号，无法临时锁车（请先确认已开锁）", ok: false)
                return
            }
            let r = await JlqxApi.shared.tempPark(carId: cid, orderId: oid, lat: lat, lng: lng)
            var parked = r.success
            for attempt in 0..<3 {
                try? await Task.sleep(nanoseconds: UInt64((attempt == 0 ? 500 : 900)) * 1_000_000)
                let check = await JlqxApi.shared.getRideInfo(lat: lat, lng: lng)
                if check.success, check.data != nil {
                    parked = JlqxApi.shared.parseTempParked(check.data)
                    if parked { break }
                } else { break }
            }
            loading = false
            tempParked = parked
            orderId = oid
            let refreshed = await JlqxApi.shared.getCar(cid)
            if let rc = JlqxApi.shared.parseCar(refreshed.data) { self.car = rc }
            if parked { show("已临时锁车，订单继续计时") }
            else if r.code == "15007" { show("车辆不在骑行中，请先开锁", ok: false) }
            else if r.success { show("服务端未确认临停状态，请稍后查看车况") }
            else { show(r.msg.isEmpty ? "临时锁车失败" : r.msg, ok: false) }
        }
    }

    func tempUnlock() {
        guard let car = car else { show("请先查询车辆", ok: false); return }
        let lat = myLat != 0 ? myLat : car.lat
        let lng = myLng != 0 ? myLng : car.lng
        loading = true
        Task {
            var oid = orderId
            var cid = car.carId
            let ri = await JlqxApi.shared.getRideInfo(lat: lat, lng: lng)
            if ri.success, let data = ri.data {
                let rc = JlqxApi.shared.str(data, "carId") ?? ""
                let o = JlqxApi.shared.str(data, "orderId") ?? ""
                if !rc.isEmpty { cid = rc }
                if !o.isEmpty { oid = o }
            }
            var r = await JlqxApi.shared.endParking(carId: cid, orderId: oid, lat: lat, lng: lng)
            if !r.success {
                let fb = await JlqxApi.shared.tempUnlock(carId: cid, orderId: oid, lat: lat, lng: lng)
                if fb.success { r = fb }
            }
            var stillParked = tempParked
            var confirmed = false
            for attempt in 0..<3 {
                try? await Task.sleep(nanoseconds: UInt64((attempt == 0 ? 500 : 900)) * 1_000_000)
                let check = await JlqxApi.shared.getRideInfo(lat: lat, lng: lng)
                if check.success, check.data != nil {
                    stillParked = JlqxApi.shared.parseTempParked(check.data)
                    confirmed = true
                    if !stillParked { break }
                } else { break }
            }
            if r.success && !confirmed { stillParked = false }
            loading = false
            tempParked = stillParked
            orderId = oid
            let refreshed = await JlqxApi.shared.getCar(cid)
            if let rc = JlqxApi.shared.parseCar(refreshed.data) { self.car = rc }
            if !stillParked { show("已恢复骑行") }
            else if r.success { show("恢复请求已提交，但服务端仍显示临停。请再点一次") }
            else { show(r.msg.isEmpty ? "恢复骑行失败" : r.msg, ok: false) }
        }
    }

    // MARK: - 唤铃
    func ringBike() {
        guard let car = car else { show("请先查询车辆", ok: false); return }
        ringing = true
        Task {
            let r = await JlqxApi.shared.ringBike(carId: car.carId, imei: car.imei)
            ringing = false
            show(r.success ? "已唤铃" : (r.msg.isEmpty ? "唤铃失败" : r.msg), ok: r.success)
        }
    }

    // MARK: - 钱包 / 订单
    func loadWallet() async {
        walletLoading = true
        let acc = await JlqxApi.shared.userAccount(serviceId: serviceId)
        if acc.success, let data = acc.data {
            let wallet = data["user_wallet"] as? [String: Any]
            balance = JlqxApi.shared.num(wallet, "balance") / 100.0
            deposit = JlqxApi.shared.num(wallet, "deposit") / 100.0
        }
        let cards = await JlqxApi.shared.myRidingCards(serviceId: serviceId)
        if cards.success {
            myCards = parseCards(cards.rawData)
        }
        let shop = await JlqxApi.shared.ridingCardShop(serviceId: serviceId)
        if shop.success {
            shopCards = parseCards(shop.rawData)
        }
        walletLoading = false
    }

    func loadOrders() async {
        let r = await JlqxApi.shared.orderList()
        if r.success, let list = JlqxApi.shared.pickList(r.rawData) {
            orders = list.compactMap { o in
                guard let id = JlqxApi.shared.str(o, "orderId") else { return nil }
                return OrderItem(
                    orderId: id,
                    carId: JlqxApi.shared.str(o, "carId") ?? "",
                    startTime: JlqxApi.shared.str(o, "startTime") ?? "",
                    endTime: JlqxApi.shared.str(o, "endTime") ?? "",
                    amount: JlqxApi.shared.num(o, "amount") / 100.0,
                    statusText: JlqxApi.shared.str(o, "statusText") ?? "",
                    raw: ""
                )
            }
        }
    }

    private func parseCards(_ raw: Any?) -> [CardItem] {
        guard let list = JlqxApi.shared.pickList(raw) else { return [] }
        return list.compactMap { o in
            guard let id = JlqxApi.shared.str(o, "cardId") ?? JlqxApi.shared.str(o, "id") else { return nil }
            return CardItem(
                cardId: id,
                name: JlqxApi.shared.str(o, "name") ?? JlqxApi.shared.str(o, "cardName") ?? "",
                price: JlqxApi.shared.num(o, "price") / 100.0,
                days: JlqxApi.shared.int(o, "days"),
                desc: JlqxApi.shared.str(o, "desc") ?? "",
                expireText: JlqxApi.shared.str(o, "expireText") ?? "",
                remainTimes: JlqxApi.shared.int(o, "remain_times")
            )
        }
    }

    // MARK: - 骑行卡（对齐 Android loadCards）
    func loadCards() async {
        walletLoading = true
        let cards = await JlqxApi.shared.myRidingCards(serviceId: serviceId)
        if cards.success { myCards = parseCards(cards.rawData) }
        let shop = await JlqxApi.shared.ridingCardShop(serviceId: serviceId)
        if shop.success { shopCards = parseCards(shop.rawData) }
        walletLoading = false
    }

    // MARK: - 清除提示（对齐 Android clearMessage）
    func clearMessage() {
        message = ""
        messageOk = true
    }

    // MARK: - 令牌导出（对齐 Android exportToken）
    /// 导出成 JSON，方便复制到另一台设备或备份
    func exportToken() -> String {
        var obj: [String: Any] = [:]
        obj["accessToken"] = Prefs.shared.token
        if !Prefs.shared.refreshToken.isEmpty { obj["refreshToken"] = Prefs.shared.refreshToken }
        if !Prefs.shared.pin.isEmpty { obj["pin"] = Prefs.shared.pin }
        if !Prefs.shared.serviceId.isEmpty { obj["serviceId"] = Prefs.shared.serviceId }
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: data, encoding: .utf8) else {
            return Prefs.shared.token
        }
        return text
    }

    // MARK: - 会话自愈（对齐 Android selfHealSession / ensureSession）
    /// 打 personInfoV2 探活：令牌被顶掉会返回 00015，此时自动尝试续期
    @discardableResult
    func ensureSession() async -> Bool {
        guard isLoggedIn else { return false }
        let r = await JlqxApi.shared.personInfo()
        if r.success { return true }
        // 00015 = 其他设备登录，令牌已被顶掉
        if r.code == "00015" || r.code == "401" {
            return await selfHealSession()
        }
        return true
    }

    /// 令牌失效时尝试用 refreshToken 续期；失败则提示重新登录
    @discardableResult
    func selfHealSession() async -> Bool {
        guard !Prefs.shared.refreshToken.isEmpty else {
            show("登录已失效，请重新登录或粘贴令牌", ok: false)
            return false
        }
        let ok = await JlqxApi.shared.tryRefreshToken()
        if ok {
            isLoggedIn = true
            return true
        }
        show("登录已失效（\(JlqxApi.shared.lastRefreshError)），请重新登录", ok: false)
        return false
    }

    // MARK: - 自动刷新循环（对齐 Android startAutoRefreshLoop）
    /// 骑行中每 20 秒刷新一次附近车辆与骑行状态；未骑行时每 60 秒
    private var autoRefreshTask: Task<Void, Never>?

    func startAutoRefreshLoop() {
        autoRefreshTask?.cancel()
        autoRefreshTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let interval: UInt64 = self.riding ? 20 : 60
                try? await Task.sleep(nanoseconds: interval * 1_000_000_000)
                if Task.isCancelled { return }
                guard self.isLoggedIn else { continue }
                let lat = self.myLat != 0 ? self.myLat : self.centerLat
                let lng = self.myLng != 0 ? self.myLng : self.centerLng
                if lat != 0 && lng != 0 {
                    await self.loadNearby(lat, lng, fast: true)
                }
                if self.riding {
                    await self.syncMyRidingState(lat: lat, lng: lng)
                }
            }
        }
    }

    func stopAutoRefreshLoop() {
        autoRefreshTask?.cancel()
        autoRefreshTask = nil
    }

    // MARK: - 附近车辆离线缓存（对齐 Android saveNearbyCache / restoreNearbyCache）
    /// 冷启动时先用缓存填图，避免地图空白
    func restoreNearbyCache() {
        let raw = Prefs.shared.cachedNearby
        guard !raw.isEmpty, let data = raw.data(using: .utf8) else { return }
        guard let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
        let list = arr.compactMap { o -> NearCar? in
            guard let cid = o["carId"] as? String else { return nil }
            return NearCar(
                carId: cid,
                lat: (o["lat"] as? Double) ?? 0,
                lng: (o["lng"] as? Double) ?? 0,
                battery: (o["battery"] as? Int) ?? 0,
                mileage: (o["mileage"] as? Int) ?? 0,
                distance: (o["distance"] as? Double) ?? 0
            )
        }
        if !list.isEmpty { nearby = list }
    }

    func saveNearbyCache(_ list: [NearCar]) {
        guard !list.isEmpty else { return }
        let arr: [[String: Any]] = list.map {
            ["carId": $0.carId, "lat": $0.lat, "lng": $0.lng,
             "battery": $0.battery, "mileage": $0.mileage, "distance": $0.distance]
        }
        if let data = try? JSONSerialization.data(withJSONObject: arr),
           let text = String(data: data, encoding: .utf8) {
            Prefs.shared.saveNearbySnapshot(
                json: text,
                at: Int64(Date().timeIntervalSince1970 * 1000)
            )
        }
    }
}