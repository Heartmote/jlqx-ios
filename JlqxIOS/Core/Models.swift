import Foundation

// ===== 与 Android 侧 UiState/OrderItem/CardItem 对齐的模型 ======
struct Car: Equatable {
    let carId: String
    let imei: String
    let lat: Double
    let lng: Double
    let battery: Int
    let mileage: Int
    let ridingState: Int
    let online: Bool
    let serviceId: String
    
    var stateText: String {
        switch ridingState {
        case 1: return "空闲"
        case 2: return "骑行中"
        case 3: return "故障"
        case 4: return "预约中"
        default: return "状态\(ridingState)"
        }
    }
}

struct NearCar: Equatable, Identifiable {
    var id: String { carId }
    let carId: String
    let lat: Double
    let lng: Double
    let battery: Int
    let mileage: Int
    let distance: Double
}

struct OrderItem: Identifiable {
    var id: String { orderId }
    let orderId: String
    let carId: String
    let startTime: String
    let endTime: String
    let amount: Double
    let statusText: String
    let raw: String
}

struct CardItem: Identifiable {
    var id: String { cardId }
    let cardId: String
    let name: String
    let price: Double
    let days: Int
    let desc: String
    let expireText: String
    let remainTimes: Int
}

struct RidePermission {
    let allowed: Bool
    let blockedBy: Int
    let reason: String
}