import Vapor
import FluentKit
import FlorShopDTOs

struct BillingAuthProvider {
    func getCompany2(companyCic: String, employeeCic: String, on req: Request) async throws -> CompanyResponseDTO {
        guard let company = try await Company.getCompany(
            companyCic: companyCic,
            employeeCic: employeeCic,
            on: req.db
        ) else {
            throw Abort(.notFound, reason: "Company not found")
        }
        return try await company.toDTO(employeeCic: employeeCic, on: req.db)
    }
}
