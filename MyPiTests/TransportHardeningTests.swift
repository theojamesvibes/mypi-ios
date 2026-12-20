import Foundation
import Testing
@testable import MyPi

/// The API key travels in a request header, so the client must never hand it
/// to a cleartext connection or let a redirect carry it to another origin.
struct TransportHardeningTests {
    private func client(_ base: String) -> APIClient {
        APIClient(site: Site(name: "T", baseURL: URL(string: base)!))
    }

    @Test func httpsRequestsAreBuilt() throws {
        let request = try client("https://pi.example.com:8443").makeRequest("/api/health")
        #expect(request.url?.absoluteString == "https://pi.example.com:8443/api/health")
        #expect(request.httpMethod == "GET")
    }

    @Test func cleartextSitesAreRefusedBeforeAnyRequestIsMade() {
        #expect(throws: URLError.self) {
            _ = try client("http://pi.example.com").makeRequest("/api/health")
        }
        #expect(throws: URLError.self) {
            _ = try client("ftp://pi.example.com").makeRequest("/api/health")
        }
    }

    @Test func redirectsOnTheSameOriginAreFollowed() {
        let from = URL(string: "https://pi.example.com/api/queries")
        #expect(TLSDelegate.isSameOrigin(from, URL(string: "https://pi.example.com/api/queries/")))
        #expect(TLSDelegate.isSameOrigin(from, URL(string: "https://PI.example.com:443/login")))
        #expect(TLSDelegate.isSameOrigin(
            URL(string: "https://pi.example.com:8443/a"),
            URL(string: "https://pi.example.com:8443/b")))
    }

    @Test func redirectsToAnotherOriginAreRefused() {
        let from = URL(string: "https://pi.example.com/api/queries")
        #expect(!TLSDelegate.isSameOrigin(from, URL(string: "https://evil.example.net/api/queries")))
        #expect(!TLSDelegate.isSameOrigin(from, URL(string: "http://pi.example.com/api/queries")))
        #expect(!TLSDelegate.isSameOrigin(from, URL(string: "https://pi.example.com:8443/api/queries")))
        #expect(!TLSDelegate.isSameOrigin(from, URL(string: "https://sub.pi.example.com/")))
        #expect(!TLSDelegate.isSameOrigin(from, nil))
        #expect(!TLSDelegate.isSameOrigin(nil, from))
    }
}
