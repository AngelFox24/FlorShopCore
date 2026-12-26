import Fluent
import FlorShopDTOs
import Vapor

struct SuscriptionController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let subscriptions = routes.grouped("subscriptions")
        subscriptions.get("cic", use: getByCic)
    }

    @Sendable
    func getByCic(_ req: Request) async throws -> SuscriptionServerDTO {
        let _ = try await req.jwt.selfflorshop.verify()

        guard let subscriptionCic = try? req.query.get(String.self, at: "subscriptionCic") else {
            throw APIError.business(.invalidRequest, message: "Must specify a subscriptionCic")
        }

        guard let suscription = try await Subscription.query(on: req.db)
            .filter(Subscription.self, \.$subscriptionCic == subscriptionCic)
            .with(\.$plan)
            .first() else {
            throw APIError.business(.subscriptionNotFound, message: "subscriptionCic not found")
        }

        return suscription.toDTO()
    }
}
