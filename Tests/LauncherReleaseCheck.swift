import Foundation
import os

// Each check owns one ephemeral session. No request reaches the network.
private final class GitHubStub: URLProtocol {
    struct Reply {
        let status: Int
        var location: String? = nil
        var body = ""
    }
    static let replies = OSAllocatedUnfairLock(initialState: [Reply]())

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let reply = Self.replies.withLock { $0.removeFirst() }
        let url = request.url!
        if request.httpMethod == "HEAD" {
            precondition(url.absoluteString == "https://github.com/RaUtsumi/utilitumus/releases/latest")
        } else {
            precondition(request.httpMethod == "GET")
            precondition(url.absoluteString == "https://api.github.com/repos/RaUtsumi/utilitumus/releases/latest")
        }
        let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil,
                                       headerFields: reply.location.map { ["Location": $0] })!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@main private struct LauncherReleaseCheck {
    static func fetch(_ replies: [GitHubStub.Reply]) async throws -> Updater.Release? {
        GitHubStub.replies.withLock { $0 = replies }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GitHubStub.self]
        let session = URLSession(configuration: config)
        defer {
            session.invalidateAndCancel()
            precondition(GitHubStub.replies.withLock { $0.isEmpty })
        }
        return try await Updater.latestRelease(session: session)
    }

    static func main() async throws {
        let root = "https://github.com/RaUtsumi/utilitumus/releases"
        let json = #"{"tag_name":"v0.10.1","body":"Notes","assets":[{"name":"Utilitumus.zip","browser_download_url":"https://example.org/test.zip"}]}"#
        let api = try await fetch([.init(status: 200, body: json)])
        precondition(api?.body == "Notes" && api?.assets.first?.browserDownloadURL.host == "example.org")
        let absent = try await fetch([.init(status: 404)])
        precondition(absent == nil)
        for status in [403, 429] {
            let release = try await fetch([.init(status: status), .init(status: 302, location: root + "/tag/v0.10.1")])
            precondition(release?.tagName == "v0.10.1" && release?.assets.count == 1)
            precondition(release?.assets.first?.name == "Utilitumus.zip")
            precondition(release?.assets.first?.browserDownloadURL.absoluteString == root + "/download/v0.10.1/Utilitumus.zip")
        }
        let invalid = ["https://example.org/tag/v1.2.3", "https://github.com/other/utilitumus/releases/tag/v1.2.3",
                       root + "/tag/windows-v1.2.3", root + "/tag/v1.2.3?asset=x", root + "/tag/v1.2.3/extra",
                       root + "/tag/v1.2", root + "/tag/v1.2.3-beta", root + "/tag/v1.2.3\n"]
        var errors = invalid.map { GitHubStub.Reply(status: 302, location: $0) }
        errors += [.init(status: 403), .init(status: 200), .init(status: 302)]
        for reply in errors {
            do {
                _ = try await fetch([.init(status: 403), reply])
                fatalError("Invalid release accepted")
            } catch let error as Updater.UpdateError {
                precondition(error.localizedDescription.contains("403"))
            }
        }
        print("ok   Center release API, 403/429 fallback, invalid redirects and double failures")
    }
}
