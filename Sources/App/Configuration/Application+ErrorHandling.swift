import Vapor

extension Application {
    func configureErrorHandling() {
        self.middleware = .init() // quita RouteLoggingMiddleware + ErrorMiddleware.default por defecto
        self.middleware.use(RequestIDResponseMiddleware())          // outermost: agrega X-Request-Id a toda respuesta
        self.middleware.use(RouteLoggingMiddleware(logLevel: .info)) // opcional, equivalente al default
        self.middleware.use(ErrorMiddleware { req, error in
            APIErrorHandler.makeResponse(error, on: req)
        })
    }
}
