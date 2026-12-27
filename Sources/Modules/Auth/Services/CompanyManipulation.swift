import Vapor
import Fluent
import FlorShopDTOs

struct CompanyManipulation {
    func getWorkedCompanies(employeeCic: String, db: any Database) async throws -> [CompanyResponseDTO] {
        guard let employee = try await Employee.findEmployee(employeeCic: employeeCic, on: db) else {
            throw APIError.business(.employeeNotFound, message: "Employee not found")
        }
        let companies = try await EmployeeSubsidiary.findWorkedCompanies(employeeCic: employee.employeeCic, on: db)
        return companies.map {
            return CompanyResponseDTO(
                company_cic: $0.companyCic,
                name: $0.name,
                imageUrl: $0.imageUrl,
                is_company_owner: $0.owner.employeeCic == employeeCic,
                suscription: nil
            )
        }
    }
    func saveCompany(companyName: String, ownerId: UUID, ruc: String, imageUrl: String?, on db: any Database) async throws -> Company {
        try await Company.validateCompanyNotExist(name: companyName, on: db)

        let newCompany = Company(
            ownerEmployeeId: ownerId,
            companyCic: UUID().uuidString,
            name: companyName,
            ruc: ruc,
            imageUrl: imageUrl
        )
        try await newCompany.save(on: db)
        return newCompany
    }

    func saveSubsidiary(name: String, companyId: UUID, isActive: Bool, imageUrl: String?, on db: any Database) async throws -> Subsidiary {
        guard try await !Subsidiary.subsidiaryExist(name: name, companyId: companyId, on: db) else {
            throw APIError.business(.subsidiaryNameAlreadyExists, message: "This name is already in use")
        }
        let newSubsidiary = Subsidiary(
            companyId: companyId,
            subsidiaryCic: UUID().uuidString,
            name: name,
            isActive: isActive,
            imageUrl: imageUrl
        )
        try await newSubsidiary.save(on: db)
        return newSubsidiary
    }

    func assignEmployeeToSubsidiary(
        employeeId: UUID,
        subsidiaryId: UUID,
        roleCic: String?,
        on db: any Database
    ) async throws -> EmployeeSubsidiary {
        let role: Role

        if let roleCic {
            guard let existingRole = try await Role.query(on: db)
                .filter(\.$roleCic == roleCic)
                .filter(\.$subsidiary.$id == subsidiaryId)
                .first() else {
                throw APIError.business(.roleNotFound, message: "Role does not exist in this subsidiary")
            }
            role = existingRole
        } else {
            let ownerRole = Role(
                subsidiaryId: subsidiaryId,
                roleCic: UUID().uuidString,
                roleName: "owner",
                isSystemRole: true
            )
            try await ownerRole.save(on: db)
            role = ownerRole

            guard let roleId = ownerRole.id else {
                throw InternalServerError("Owner role id not found")
            }

            let permissions = try await Permission.query(on: db).all()
            for permission in permissions {
                guard let permissionId = permission.id else {
                    throw InternalServerError("Permission id not found")
                }
                try await RolePermission(roleId: roleId, permissionId: permissionId).save(on: db)
            }
        }

        let newUserSubsidiary = EmployeeSubsidiary(
            employeeId: employeeId,
            subsidiaryId: subsidiaryId,
            roleId: try role.requireID(),
            isActive: true
        )
        try await newUserSubsidiary.save(on: db)
        return newUserSubsidiary
    }

    func getEmployeeCompanies(employeeCic: String, on db: any Database) async throws -> [CompanyResponseDTO] {
        let companies = try await Company.listEmployeeWorkCompanies(employeeCic: employeeCic, on: db)
        return companies.map {
            CompanyResponseDTO(
                company_cic: $0.companyCic,
                name: $0.name,
                imageUrl: $0.imageUrl,
                is_company_owner: $0.owner.employeeCic == employeeCic,
                suscription: nil
            )
        }
    }

    func getEmployeeSubsidiaries(employeeCic: String, companyCic: String, on db: any Database) async throws -> [SubsidiaryResponseDTO] {
        let subsidiaries = try await Subsidiary.listEmployeeWorkSubsidiaries(
            employeeCic: employeeCic,
            companyCic: companyCic,
            on: db
        )
        var response: [SubsidiaryResponseDTO] = []
        for subsidiary in subsidiaries {
            guard let employeeSubsidiary = subsidiary.employees.first else {
                throw InternalServerError("User subsidiary relation not found")
            }
            let role = try await employeeSubsidiary.$role.get(on: db)
            response.append(SubsidiaryResponseDTO(
                subsidiary_cic: subsidiary.subsidiaryCic,
                name: subsidiary.name,
                role_cic: role.roleCic
            ))
        }
        return response
    }

    func getEmployeeCompaniesInvitations(employeeCic: String, on db: any Database) async throws -> [CompanyResponseDTO] {
        let companies = try await Company.listEmployeeInvitedCompanies(employeeCic: employeeCic, on: db)
        return companies.map {
            CompanyResponseDTO(
                company_cic: $0.companyCic,
                name: $0.name,
                imageUrl: $0.imageUrl,
                is_company_owner: $0.owner.employeeCic == employeeCic,
                suscription: nil
            )
        }
    }

    func getEmployeeSubsidiariesInvitations(employeeCic: String, companyCic: String, on db: any Database) async throws -> [SubsidiaryResponseDTO] {
        let subsidiaries = try await Subsidiary.listEmployeeInvitedSubsidiaries(
            employeeCic: employeeCic,
            companyCic: companyCic,
            on: db
        )
        var response: [SubsidiaryResponseDTO] = []
        for subsidiary in subsidiaries {
            guard let invitation = subsidiary.invitations.first else {
                throw APIError.business(.invitationNotFound, message: "Invitation not found")
            }
            let role = try await invitation.$role.get(on: db)
            response.append(SubsidiaryResponseDTO(
                subsidiary_cic: subsidiary.subsidiaryCic,
                name: subsidiary.name,
                role_cic: role.roleCic
            ))
        }
        return response
    }

    func getEmployeeCompaniesWithInvitations(employeeCic: String, on db: any Database) async throws -> [CompanyResponseDTO] {
        let workCompanies = try await getEmployeeCompanies(employeeCic: employeeCic, on: db)
        let invitedCompanies = try await getEmployeeCompaniesInvitations(employeeCic: employeeCic, on: db)
        var mergedCompanies: [String: CompanyResponseDTO] = [:]

        for company in workCompanies {
            mergedCompanies[company.company_cic] = company
        }
        for invited in invitedCompanies where mergedCompanies[invited.company_cic] == nil {
            mergedCompanies[invited.company_cic] = invited
        }
        return Array(mergedCompanies.values)
    }

    func getEmployeeSubsidiariesWithInvitations(employeeCic: String, companyCic: String, on db: any Database) async throws -> [SubsidiaryResponseDTO] {
        let workSubsidiaries = try await getEmployeeSubsidiaries(
            employeeCic: employeeCic,
            companyCic: companyCic,
            on: db
        )
        let invitedSubsidiaries = try await getEmployeeSubsidiariesInvitations(
            employeeCic: employeeCic,
            companyCic: companyCic,
            on: db
        )
        var mergedSubsidiaries: [String: SubsidiaryResponseDTO] = [:]

        for subsidiary in workSubsidiaries {
            mergedSubsidiaries[subsidiary.subsidiary_cic] = subsidiary
        }
        for invited in invitedSubsidiaries where mergedSubsidiaries[invited.subsidiary_cic] == nil {
            mergedSubsidiaries[invited.subsidiary_cic] = invited
        }
        return Array(mergedSubsidiaries.values)
    }
}
