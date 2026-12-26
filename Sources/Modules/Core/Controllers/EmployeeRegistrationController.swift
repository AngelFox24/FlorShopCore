import Vapor
import Foundation
import Fluent
import FlorShopDTOs
import FlorShopAuthClient
import FlorShopNetworking

struct EmployeeRegistrationController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        routes.grouped("employees").grouped("complete").post(use: completeProfile)
    }

    // POST /employees/complete
    @Sendable
    func completeProfile(req: Request) async throws -> BaseTokenResponse {
        let form = try req.content.decode(CompleteProfileRequest.self)
        let firstName = form.firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let lastName = form.lastName.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !firstName.isEmpty, !lastName.isEmpty else {
            throw APIError.business(.employeeNameRequired, message: "El nombre y apellido son obligatorios")
        }

        let baseToken = try await req.db.transaction { transaction async throws -> String in
            let authorizationCode = try await AuthorizationCode.useForRegistration(
                exchangeCode: form.exchangeCode,
                on: transaction
            )

            let existingIdentity = try await EmployeeIdentity.query(on: transaction)
                .filter(\.$provider == authorizationCode.provider)
                .filter(\.$providerId == authorizationCode.providerId)
                .first()
            guard existingIdentity == nil else {
                throw APIError.business(.employeeIdentityAlreadyLinked, message: "Esta identidad ya está asociada a un empleado")
            }

            let employee = Employee(
                employeeCic: UUID().uuidString,
                name: firstName,
                lastName: lastName,
                phoneNumber: form.phoneNumber,
                imageUrl: authorizationCode.picture
            )
            try await employee.save(on: transaction)

            let identity = EmployeeIdentity(
                employeeId: try employee.requireID(),
                provider: authorizationCode.provider,
                providerId: authorizationCode.providerId,
                email: authorizationCode.email
            )
            try await identity.save(on: transaction)
            try await authorizationCode.delete(on: transaction)

            return try await TokenService.generateBaseToken(for: employee, req: req)
        }

        return BaseTokenResponse(baseToken: baseToken)
    }
}

private struct CompleteProfileRequest: Content {
    let exchangeCode: String
    let firstName: String
    let lastName: String
    let phoneNumber: String?
}
