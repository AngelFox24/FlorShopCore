import Vapor
import FlorShopDTOs

struct BillingAuthProvider {
    func getCompanies(baseToken: String, on req: Request) async throws -> [CompanyResponseDTO] {
        let payload = try await req.jwt.selfflorshop.verifyBaseToken(baseToken)
        guard let employee = try await Employee.findEmployee(employeeCic: payload.sub.value, on: req.db) else {
            throw Abort(.notFound, reason: "Employee not found")
        }
        let companies = try await EmployeeSubsidiary.findCompanies(employeeCic: employee.employeeCic, on: req.db)
        return companies.map {
            CompanyResponseDTO(
                company_cic: $0.companyCic,
                name: $0.name,
                is_company_owner: $0.owner.employeeCic == payload.sub.value,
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
