import NIOSSL
import Fluent
import FluentPostgresDriver
import Vapor

public func configure(_ app: Application) async throws {
    app.http.server.configuration.hostname = app.getHostname()
    app.http.server.configuration.port = app.getPort()
    app.configLogger()
    app.configureErrorHandling()
    try await app.setSignature()
    app.setVendorVerficationIdentifiers()
    app.setJsonDecoder()
    app.databases.use(try app.getFactory(), as: app.getDatabaseID())
    await app.configNetworkLog()
    app.configureMigrations()
    try await routes(app)
}
