import Foundation
import FlorShopDTOs
import FlorShopNetworking

enum CulquiApiRequest {
    case createOrder(request: CCreateOrderRequest, token: String)
    case getOrder(orderId: String, token: String)
    case deleteOrder(orderId: String, token: String)
    case createCharge(request: CCreateChargeRequest, token: String)
}

extension CulquiApiRequest: NetworkRequest {
    var url: URL? {
        let baseUrl = AppConfig.culquiBaseUrl
        let apiVersion = "/v2"
        let path: String
        switch self {
        case .createOrder:
            path = "/orders"
        case .getOrder(let orderId, _):
            path = "/orders/\(orderId)"
        case .deleteOrder(let orderId, _):
            path = "/orders/\(orderId)"
        case .createCharge:
            path = "/charges"
        }
        return URL(string: baseUrl + apiVersion + path)
    }
    
    var method: HTTPMethod {
        switch self {
        case .createOrder, .createCharge:
                .post
        case .getOrder:
                .get
        case .deleteOrder:
                .delete
        }
    }
    
    var headers: [HTTPHeader : String]? {
        var headers: [HTTPHeader: String] = [:]
        switch self {
        case .createOrder(_, let token):
            headers[.contentType] = ContentType.json.rawValue
            headers[.authorization] = "Bearer \(token)"
        case .getOrder(_, let token):
            headers[.contentType] = ContentType.json.rawValue
            headers[.authorization] = "Bearer \(token)"
        case .deleteOrder(_, let token):
            headers[.contentType] = ContentType.json.rawValue
            headers[.authorization] = "Bearer \(token)"
        case .createCharge(_, let token):
            headers[.contentType] = ContentType.json.rawValue
            headers[.authorization] = "Bearer \(token)"
        }
        return headers
    }
    
    var parameters: (any Encodable)? {
        switch self {
        case .createOrder(let request, _):
            return request
        case .getOrder, .deleteOrder:
            return nil
        case .createCharge(let request, _):
            return request
        }
    }
}
