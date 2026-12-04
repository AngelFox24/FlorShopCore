import Vapor
import FluentKit
import FlorShopDTOs

struct BillingAuthProvider {
    func getCompanies(employeeCic: String, db: any Database) async throws -> [CompanyResponseDTO] {
        guard let employee = try await Employee.findEmployee(employeeCic: employeeCic, on: db) else {
            throw Abort(.notFound, reason: "Employee not found")
        }
        let companies = try await EmployeeSubsidiary.findCompanies(employeeCic: employee.employeeCic, on: db)
        return companies.map {
            return CompanyResponseDTO(
                company_cic: $0.companyCic,
                name: $0.name,
                is_company_owner: $0.owner.employeeCic == employeeCic,
                suscription: nil
            )
        }
    }

    func getCompany(companyCic: String, baseToken: String, on req: Request) async throws -> CompanyResponseDTO {
        let payload = try await req.jwt.selfflorshop.verifyBaseToken(baseToken)
        guard let company = try await Company.getEmployeeCompany(
            companyCic: companyCic,
            employeeCic: payload.sub.value,
            on: req.db
        ) else {
            throw Abort(.notFound, reason: "Company not found")
        }
        return try await company.toDTO(employeeCic: payload.sub.value, on: req.db)
    }
}
