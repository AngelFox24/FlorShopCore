import Vapor
import Fluent
import FlorShopDTOs
import FlorShopAuthClient
import FlorShopNetworking

struct EmployeeController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let employees = routes.grouped("employees")
        employees.post(use: self.save)
        let isComplete = employees.grouped("isComplete")
        isComplete.get(use: self.isProfileComplete)
    }
    //MARK: GET: /employees/isComplete
    @Sendable
    func isProfileComplete(req: Request) async throws -> CompleteRegistrationResponse {
        guard let payload = req.scopedTokenPayload else {
            throw Abort(.unauthorized, reason: "No se encontró el scoped token validado")
        }
        print("[isProfileComplete] payload: \(payload)")
        let isRegistered: Bool
        let message: String
        if let _ = try await EmployeeSubsidiary.findEmployeeSubsidiary(employeeCic: payload.sub.value, subsidiaryCic: payload.subsidiaryCic, on: req.db) {
            isRegistered = true
            message = "Employee is already registered"
        } else {
            isRegistered = false
            message = "Employee is not registered"
        }
        return CompleteRegistrationResponse(
            isRegistered: isRegistered,
            message: message
        )
    }
    //MARK: POST /employee
    @Sendable
    func save(req: Request) async throws -> DefaultResponse {
        guard let payload = req.scopedTokenPayload else {
            throw Abort(.unauthorized, reason: "No se encontró el scoped token validado")
        }
        print("[EmployeeController] autorization success")
        let employeeDTO = try req.content.decode(EmployeeServerDTO.self)
        print("[EmployeeController] decode success")
        if employeeDTO.employeeCic != nil {
            guard req.authorizationContext?.has(.editEmployees) == true else {
                throw Abort(.forbidden, reason: "El usuario no tiene permiso para editar empleados")
            }
        }
        let responseString: String = try await req.db.transaction { transaction -> String in
            guard let subsidiaryEntity = try await Subsidiary.findSubsidiary(subsidiaryCic: payload.subsidiaryCic, on: transaction) else {
                throw Abort(.badRequest, reason: "La subsidiaria no existe")
            }
            guard let rolEntity = try await Role.find(roleCic: employeeDTO.roleCic, on: transaction) else {
                throw Abort(.badRequest, reason: "El rol no existe")
            }
            if let employeeCic = employeeDTO.employeeCic {//Tiene la intension de actualizar empleado
                //Update
                var result = "Don't updated"
                guard let employee = try await Employee.findEmployee(employeeCic: employeeCic, subsidiaryCic: payload.subsidiaryCic, on: transaction) else {
                    throw Abort(.badRequest, reason: "El producto no existe para ser actualizado")
                }
                if !employeeDTO.isMainEqual(to: employee) {
                    if employee.name != employeeDTO.name || employee.lastName != employeeDTO.lastName {
                        guard try await !employeeFullNameExist(employeeDTO: employeeDTO, db: transaction) else {
                            throw Abort(.badRequest, reason: "El nombre y apellido del empleado ya existe")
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
                    throw Abort(.badRequest, reason: "EmployeeSubsidiary no existe")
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
                    throw Abort(.badRequest, reason: "El nombre y apellido del empleado ya existe")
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
                    throw Abort(.internalServerError, reason: "Employee id no encontrado")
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
