import Valkey
import Vapor
import VaporValkey

extension Application {
    func addValkey() {
        var configuration = ValkeyClientConfiguration()
        configuration.commandTimeout = .seconds(5)
        configuration.blockingCommandTimeout = .seconds(5)
        configuration.retryParameters = ValkeyClientConfiguration.RetryParameters(maxAttempts: 3)
        configuration.connectionPool.circuitBreakerTripAfter = .seconds(5)

        guard let valkeyHost = Environment.get("VALKEY_HOST") else {
            fatalError("Missing VALKEY_HOST in configuration")
        }
        guard let valkeyPort = Environment.get("VALKEY_PORT"), let port = Int(valkeyPort) else {
            fatalError("Missing VALKEY_PORT in configuration")
        }

        self.valkey = ValkeyClient(
            .hostname(valkeyHost, port: port),
            configuration: configuration,
            eventLoopGroup: self.eventLoopGroup,
            logger: self.logger
        )
    }
}
