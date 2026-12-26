import Vapor
import Foundation
import Fluent
import FlorShopDTOs
import FlorShopAuthClient
import FlorShopNetworking

struct EmployeeController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let scopedEmployeeRoutes = routes
            .grouped(ScopedTokenMiddleware())
            .grouped(AuthorizationContextMiddleware { request, payload in
                try await AuthorizationController.authorizationContext(
                    employeeCic: payload.sub.value,
                    subsidiaryCic: payload.subsidiaryCic,
                    on: request.db
                )
            })

        scopedEmployeeRoutes.grouped("employees").post(use: self.save)
        routes.grouped("employees").grouped("complete").post(use: self.completeProfile)
    }

    //MARK: POST: /employees/complete
    @Sendable
    func completeProfile(req: Request) async throws -> BaseTokenResponse {
        let form = try req.content.decode(CompleteProfileRequest.self)
        let firstName = form.firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let lastName = form.lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        //TODO: agregar validacion para aceptar invitacion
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
    //MARK: POST /employee
    @Sendable
    func save(req: Request) async throws -> DefaultResponse {
        guard let payload = req.scopedTokenPayload else {
            throw ServerAuthErrorCode.scopedTokenMissing
        }
        print("[EmployeeController] autorization success")
        let employeeDTO = try req.content.decode(EmployeeServerDTO.self)
        print("[EmployeeController] decode success")
        if employeeDTO.employeeCic != nil {
            guard req.authorizationContext?.has(.editEmployees) == true else {
                throw APIError.auth(.permissionDenied, message: "El usuario no tiene permiso para editar empleados")
            }
        }
        let responseString: String = try await req.db.transaction { transaction -> String in
            guard let subsidiaryEntity = try await Subsidiary.findSubsidiary(subsidiaryCic: payload.subsidiaryCic, on: transaction) else {
                throw APIError.business(.subsidiaryNotFound, message: "La subsidiaria no existe")
            }
            guard let rolEntity = try await Role.find(roleCic: employeeDTO.roleCic, on: transaction) else {
                throw APIError.business(.roleNotFound, message: "El rol no existe")
            }
            if let employeeCic = employeeDTO.employeeCic {//Tiene la intension de actualizar empleado
                //Update
                var result = "Don't updated"
                guard let employee = try await Employee.findEmployee(employeeCic: employeeCic, subsidiaryCic: payload.subsidiaryCic, on: transaction) else {
                    throw APIError.business(.employeeNotFound, message: "El producto no existe para ser actualizado")
                }
                if !employeeDTO.isMainEqual(to: employee) {
                    if employee.name != employeeDTO.name || employee.lastName != employeeDTO.lastName {
                        guard try await !employeeFullNameExist(employeeDTO: employeeDTO, db: transaction) else {
                            throw APIError.business(.employeeNameAlreadyExists, message: "El nombre y apellido del empleado ya existe")
                        }
                        employee.name = employeeDTO.name
                        employee.lastName = employeeDTO.lastName
                    }
                    employee.phoneNumber = employeeDTO.phoneNumber
                    employee.imageUrl = employeeDTO.imageUrl
                    try await employee.update(on: transaction)
                    result = "Updated"
                }
                guard let employeeSubsidiary = try await EmployeeSubsidiary.findEmployeeSubsidiary(
                    employeeCic: employee.employeeCic,
                    subsidiaryCic: payload.subsidiaryCic,
                    on: transaction
                ) else {
                    throw APIError.business(.employeeSubsidiaryNotFound, message: "EmployeeSubsidiary no existe")
                }
                if !employeeDTO.isChildEqual(to: employeeSubsidiary) {
                    //TODO: Segregate this in a function
                    employeeSubsidiary.isActive = employeeDTO.isActive
                    try await employeeSubsidiary.update(on: transaction)
                    result = "Updated"
                }
                return result
            } else {///Las creacion de empleado no son creadas por terceros, es mas completar registro, solo un empleados que en su token tienen el cic con ese se crea
                //Create
                //TODO: Validar que el email debe ser solo del employee segun FlorShopAuth
                //TODO: Si manda nulo el employeeCic y ya existe ese employeeCic entonces hay que permitir que lo actualize
                guard try await !employeeFullNameExist(employeeDTO: employeeDTO, db: transaction) else {
                    throw APIError.business(.employeeNameAlreadyExists, message: "El nombre y apellido del empleado ya existe")
                }
                let employeeNew = Employee(
                    employeeCic: payload.sub.value,
                    name: employeeDTO.name,
                    lastName: employeeDTO.lastName,
                    phoneNumber: employeeDTO.phoneNumber,
                    imageUrl: employeeDTO.imageUrl
                )
                try await employeeNew.save(on: transaction)
                guard let employeeId = employeeNew.id else {
                    throw InternalServerError("Employee id no encontrado")
                }
                let newEmployeeSubsidiary = EmployeeSubsidiary(
                    employeeId: employeeId,
                    subsidiaryId: try subsidiaryEntity.requireID(),
                    roleId: try rolEntity.requireID(),
                    isActive: employeeDTO.isActive
                )
                try await newEmployeeSubsidiary.save(on: transaction)
                return ("Created")
            }
        }
        return DefaultResponse(message: responseString)
    }
    private func employeeFullNameExist(employeeDTO: EmployeeServerDTO, db: any Database) async throws -> Bool {
        let name = employeeDTO.name
        let lastName = employeeDTO.lastName
        let query = try await Employee.query(on: db)
            .filter(\.$name == name)
            .filter(\.$lastName == lastName)
            .first()
        if query != nil {
            return true
        } else {
            return false
        }
    }
}
private struct CompleteProfileRequest: Content {
    let exchangeCode: String
    let firstName: String
    let lastName: String
    let phoneNumber: String?
}

