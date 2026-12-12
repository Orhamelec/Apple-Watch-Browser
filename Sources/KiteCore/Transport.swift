import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum Resource: Sendable {
    case document, results, image

    var limit: Int {
        switch self {
        case .document: 768 * 1024
        case .results: 128 * 1024
        case .image: 512 * 1024
        }
    }

    var types: [String] {
        switch self {
        case .document: ["text/html", "application/xhtml+xml", "text/plain"]
        case .results: ["application/json"]
        case .image: ["image/jpeg", "image/png", "image/webp", "image/gif"]
        }
    }

    func allows(_ url: URL) -> Bool {
        Address.isAllowed(url) && Address.externalSite(url) == nil
    }
}

struct Payload: Sendable {
    let url: URL
    let data: Data
    let mime: String
    let encoding: String?
    let truncated: Bool
}

struct Transport: Sendable {
    static let shared = Transport()
    private let session: URLSession
    private let delegate = TransportDelegate()

    init(protocolClasses: [AnyClass]? = nil) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 14
        configuration.timeoutIntervalForResource = 26
        configuration.httpMaximumConnectionsPerHost = 2
        if let protocolClasses { configuration.protocolClasses = protocolClasses }
        session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
    }

    func fetch(_ url: URL, as resource: Resource) async throws -> Payload {
        try Task.checkCancellation()
        guard resource.allows(url) else { throw BrowserError.address }
        var request = URLRequest(url: url)
        request.setValue(resource.types.joined(separator: ", "), forHTTPHeaderField: "Accept")
        request.setValue("KiteWatch/1.0 (https://github.com/Orhamelec/Apple-Watch-Browser)",
                         forHTTPHeaderField: "User-Agent")

        let (stream, result) = AsyncThrowingStream<Payload, Error>.makeStream()
        let task = session.dataTask(with: request)
        session.delegateQueue.addOperation { [delegate] in
            delegate.receivers[task.taskIdentifier] = Receiver(resource: resource, origin: url, result: result)
            task.resume()
        }
        defer { if Task.isCancelled { task.cancel() } }
        // Cancellation unblocks iteration even if the remote peer never responds.
        for try await payload in stream {
            try Task.checkCancellation()
            return payload
        }
        throw CancellationError()
    }
}

struct RedirectPolicy {
    let resource: Resource
    let origin: URL
    private(set) var count = 0

    mutating func allow(_ url: URL) -> Bool {
        guard count < 5, resource.allows(url),
              resource != .results || url.host == origin.host else { return false }
        count += 1
        return true
    }
}

// URLSession supplies a serial delegate queue. Registration, callbacks and
// removal all run there so simultaneous image and page requests stay isolated.
private final class TransportDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    var receivers = [Int: Receiver]()

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        let receiver = receivers[task.taskIdentifier]
        guard let url = request.url, receiver?.policy.allow(url) == true else {
            receiver?.fail(.redirects)
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
        guard let receiver = receivers[dataTask.taskIdentifier] else { return completionHandler(.cancel) }
        completionHandler(receiver.receive(response))
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard let receiver = receivers[dataTask.taskIdentifier] else { return }
        receiver.append(data)
        if receiver.finished { dataTask.cancel() }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let receiver = receivers.removeValue(forKey: task.taskIdentifier) else { return }
        if let error {
            receiver.fail(BrowserError.from(error))
        } else {
            receiver.succeed(truncated: false)
        }
    }
}

private final class Receiver {
    var policy: RedirectPolicy
    private let result: AsyncThrowingStream<Payload, Error>.Continuation
    private var response: HTTPURLResponse?
    private var buffer = Data()
    private(set) var finished = false

    init(resource: Resource, origin: URL, result: AsyncThrowingStream<Payload, Error>.Continuation) {
        policy = RedirectPolicy(resource: resource, origin: origin)
        self.result = result
    }

    func receive(_ response: URLResponse) -> URLSession.ResponseDisposition {
        do {
            guard let http = response as? HTTPURLResponse, let url = http.url,
                  policy.resource.allows(url),
                  policy.resource != .results || url.host == policy.origin.host else {
                throw BrowserError.redirects
            }
            guard (200..<300).contains(http.statusCode) else { throw BrowserError.status(http.statusCode) }
            #if canImport(FoundationNetworking)
            // Linux Foundation can deliver a proxy's CONNECT response first.
            // Keep the body gate closed until a typed origin response arrives.
            if http.statusCode == 200, http.mimeType == nil, http.expectedContentLength == -1 {
                self.response = nil
                return .allow
            }
            #endif
            guard policy.resource.types.contains(http.mimeType?.lowercased() ?? "") else {
                throw BrowserError.unsupported
            }
            if policy.resource != .document, http.expectedContentLength > Int64(policy.resource.limit) {
                throw BrowserError.tooLarge
            }
            self.response = http
            return .allow
        } catch {
            fail(BrowserError.from(error))
            return .cancel
        }
    }

    func append(_ data: Data) {
        guard !finished else { return }
        guard response != nil else {
            fail(.unsupported)
            return
        }
        let remaining = policy.resource.limit - buffer.count
        if data.count <= remaining {
            buffer.append(data)
            return
        }
        if policy.resource == .document {
            buffer.append(data.prefix(remaining))
            succeed(truncated: true)
        } else {
            fail(.tooLarge)
        }
    }

    func succeed(truncated: Bool) {
        guard !finished else { return }
        guard let url = response?.url, let mime = response?.mimeType else {
            fail(.connection)
            return
        }
        finished = true
        result.yield(Payload(url: url, data: buffer, mime: mime.lowercased(),
                             encoding: response?.textEncodingName, truncated: truncated))
        result.finish()
    }

    func fail(_ error: BrowserError) {
        guard !finished else { return }
        finished = true
        result.finish(throwing: error)
    }
}
