import FlorShopNetworking
import Vapor

struct CulqiProvider {
    func createOrder(request: CCreateOrderRequest) async throws -> CCreateOrderResponse {
        guard let token = Environment.get(EnvironmentVariables.culqiPrivateKey.rawValue) else {
            throw Abort(.internalServerError, reason: "Culqi private key not set")
        }
        print("[CulqiProvider] CulquiToken: \(token)")
        let request = CulquiApiRequest.createOrder(request: request, token: token)
        let response: CCreateOrderResponse = try await NetworkManager.shared.perform(request, decodeTo: CCreateOrderResponse.self)
        return response
    }
    func getOrder(orderId: String) async throws -> CCreateOrderResponse {
        guard let token = Environment.get(EnvironmentVariables.culqiPrivateKey.rawValue) else {
            throw Abort(.internalServerError, reason: "Culqi private key not set")
        }
        print("[CulqiProvider] CulquiToken: \(token)")
        let request = CulquiApiRequest.getOrder(orderId: orderId, token: token)
        let response: CCreateOrderResponse = try await NetworkManager.shared.perform(request, decodeTo: CCreateOrderResponse.self)
        return response
    }
    func deleteOrder(orderId: String) async throws {
        guard let token = Environment.get(EnvironmentVariables.culqiPrivateKey.rawValue) else {
            throw Abort(.internalServerError, reason: "Culqi private key not set")
        }
        print("[CulqiProvider] CulquiToken: \(token)")
        let request = CulquiApiRequest.deleteOrder(orderId: orderId, token: token)
        try await NetworkManager.shared.perform(request)
    }
    func createCharge(request: CCreateChargeRequest) async throws -> CCreateChargeResponse {
        guard let token = Environment.get(EnvironmentVariables.culqiPrivateKey.rawValue) else {
            throw Abort(.internalServerError, reason: "Culqi private key not set")
        }
        print("[CulqiProvider] CulquiToken: \(token)")
        let request = CulquiApiRequest.createCharge(request: request, token: token)
        let response: CCreateChargeResponse = try await NetworkManager.shared.perform(request, decodeTo: CCreateChargeResponse.self)
        return response
    }
}
