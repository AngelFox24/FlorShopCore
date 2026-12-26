import Foundation

/// Error técnico para condiciones de configuración o inconsistencias internas.
/// El middleware lo traduce a un 500 genérico sin exponer el detalle al cliente.
struct InternalServerError: Error, Sendable {
    let message: String

    init(_ message: String) {
        self.message = message
    }
}
