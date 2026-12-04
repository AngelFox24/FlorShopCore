import Vapor
import FlorShopDTOs

extension PlanWebClientDTO: @retroactive Content {}
extension CreateOrderResponse: @retroactive Content {}
extension CreateChargeResponse: @retroactive Content {}
extension PlanDTO: @retroactive Content {}

extension BillingInterval {
    var daysToAdd: Int {
        switch self {
        case .monthly: 30
        case .yearly: 365
        }
    }
}
