import Vapor
import Fluent
import FlorShopDTOs

struct EmployeeManipulation {
    func asociateEmployee(provider: AuthProvider, employeeIdentityDTO: EmployeeIdentityDTO, on db: any Database) async throws -> Employee? {
        guard let employeeIdentity = try await EmployeeIdentity.findEmployeeIdentityForAddOtherProvider(email: employeeIdentityDTO.email, provider: provider, on: db) else {
            return nil
        }
        //Asociate new user identity
        let newUserIdentity = EmployeeIdentity(
            employeeId: try employeeIdentity.employee.requireID(),
            provider: provider,
            providerId: employeeIdentityDTO.providerId,
            email: employeeIdentityDTO.email
        )
        try await newUserIdentity.save(on: db)
        return employeeIdentity.employee
    }
//    func saveEmployee(provider: AuthProvider, employeeIdentityDTO: EmployeeIdentityDTO, on db: any Database) async throws -> Employee {
//        let employeeToSave: Employee
//        if let userFound = try await Employee.findEmployee(email: employeeIdentityDTO.email, provider: provider, on: db) {
//            return userFound
//        } else if let user = try await asociateEmployee(
//            provider: provider,
//            employeeIdentityDTO: employeeIdentityDTO,
//            on: db
//        ) {//existe usuario
//            employeeToSave = user
//        } else {//nuevo usuario
//            let newEmployee = Employee(
//                employeeCic: UUID().uuidString,
//                name: <#T##String#>,
//                lastName: <#T##String#>,
//                phoneNumber: <#T##String?#>,
//                imageUrl: <#T##String?#>
//            )
//            try await newEmployee.save(on: db)
//            let newUserIdentity = EmployeeIdentity(
//                employeeId: try newEmployee.requireID(),
//                provider: provider,
//                providerId: employeeIdentityDTO.providerId,
//                email: employeeIdentityDTO.email
//            )
//            try await newUserIdentity.save(on: db)
//            employeeToSave = newEmployee
//        }
//        return employeeToSave
//    }
    func asociateInvitationIfExist(provider: AuthProvider, employeeIdentityDTO: EmployeeIdentityDTO, on db: any Database) async throws {
//        let invitations = try await Invitation.findUnclaimedPendingInvitations(email: employeeIdentityDTO.email, on: db)
//        guard !invitations.isEmpty else {//Hay invitaciones pendientes sin asignar
//            return
//        }
        //Creamos el usuario porque ya ha sido invitado
//        let user = try await saveEmployee(provider: provider, employeeIdentityDTO: employeeIdentityDTO, on: db)
//        guard let userId = user.id else {
//            throw Abort(.internalServerError, reason: "No se pudo obtener el ID del usuario recién creado")
//        }
//        for invitation in invitations {
//            invitation.$invitedUser.id = userId
//            try await invitation.save(on: db)
//        }
    }
}
