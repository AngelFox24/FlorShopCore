import JWT

extension GoogleIdentityToken {
    func toUserIdentityDTO() -> EmployeeIdentityDTO? {
        guard let email = self.email else {
            return nil
        }
        return EmployeeIdentityDTO(
            email: email,
            providerId: self.subject.value,
            name: self.name,
            picture: self.picture
        )
    }
}
