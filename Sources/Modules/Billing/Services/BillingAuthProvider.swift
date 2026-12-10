import Vapor
import FluentKit
import FlorShopDTOs

struct BillingAuthProvider {
    
    func getCompany(companyCic: String, baseToken: String, on req: Request) async throws -> CompanyResponseDTO {
        let payload = try await req.jwt.selfflorshop.verifyBaseToken(baseToken)
        guard let company = try await Company.getCompany(
            companyCic: companyCic,
            employeeCic: payload.sub.value,
            on: req.db
        ) else {
            throw Abort(.notFound, reason: "Company not found")
        }
        return try await company.toDTO(employeeCic: payload.sub.value, on: req.db)
    }
}
