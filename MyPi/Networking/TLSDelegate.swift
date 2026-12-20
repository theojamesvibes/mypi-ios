import Foundation
import CryptoKit
import Network

/// URLSession delegate that handles TLS certificate challenges and records
/// the negotiated TLS protocol version for display in Settings.
///
/// Behaviour depends on the site configuration:
/// - `allowSelfSigned == false` (default): defer to OS trust evaluation (full chain validation).
/// - `allowSelfSigned == true, pinnedFingerprint != nil`: accept only the pinned certificate.
/// - `allowSelfSigned == true, pinnedFingerprint == nil`: TOFU pending — accept the
///   certificate only when an `onUntrustedCertificate` handler is attached (an
///   explicit TOFU probe, which only ever issues the unauthenticated `/api/health`
///   request). With no handler attached this is a regular runtime client, so the
///   challenge is cancelled rather than silently accepting an unverified
///   certificate on a request that carries the API key.
///
/// `@unchecked Sendable`: URLSession calls the delegate on its own queue while
/// the handlers are attached from the main actor, so both are kept behind a lock.
final class TLSDelegate: NSObject, URLSessionDelegate, URLSessionTaskDelegate, @unchecked Sendable {
    private let allowSelfSigned: Bool
    private let pinnedFingerprint: String?

    private let lock = NSLock()
    private var _onUntrustedCertificate: (@Sendable (String) -> Void)?
    private var _onTLSVersionObserved: (@Sendable (String?) -> Void)?

    /// Called when a TOFU opportunity arises (first connection, no pin stored yet).
    /// Returns the fingerprint the app should ask the user to trust and pin.
    var onUntrustedCertificate: (@Sendable (String) -> Void)? {
        get { lock.withLock { _onUntrustedCertificate } }
        set { lock.withLock { _onUntrustedCertificate = newValue } }
    }

    /// Called after each task completes with the negotiated TLS protocol version
    /// (e.g. "TLS 1.3", "TLS 1.2"). `nil` if no TLS metadata was available.
    var onTLSVersionObserved: (@Sendable (String?) -> Void)? {
        get { lock.withLock { _onTLSVersionObserved } }
        set { lock.withLock { _onTLSVersionObserved = newValue } }
    }

    init(allowSelfSigned: Bool, pinnedFingerprint: String?) {
        self.allowSelfSigned = allowSelfSigned
        self.pinnedFingerprint = pinnedFingerprint
    }

    // MARK: - URLSessionDelegate (trust)

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let serverTrust = challenge.protectionSpace.serverTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        if !allowSelfSigned {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        guard let chain = SecTrustCopyCertificateChain(serverTrust) as? [SecCertificate],
              let leafCert = chain.first else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        let fingerprint = sha256Fingerprint(of: leafCert)

        if let pinned = pinnedFingerprint {
            if fingerprint.lowercased() == pinned.lowercased() {
                completionHandler(.useCredential, URLCredential(trust: serverTrust))
            } else {
                completionHandler(.cancelAuthenticationChallenge, nil)
            }
        } else if let onUntrusted = onUntrustedCertificate {
            onUntrusted(fingerprint)
            completionHandler(.useCredential, URLCredential(trust: serverTrust))
        } else {
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }

    // MARK: - URLSessionTaskDelegate (redirects)

    /// Follow a redirect only when it stays on the same origin. URLSession
    /// copies the original request's headers — `X-API-Key` included — onto
    /// the redirected request, so following a redirect to another host (or
    /// down to `http`) would hand the key to whoever the redirect names.
    /// Declining returns the 3xx response itself, which the client reports
    /// as a bad server response.
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        let allowed = Self.isSameOrigin(task.originalRequest?.url, request.url)
        completionHandler(allowed ? request : nil)
    }

    /// True when both URLs are HTTPS with the same host and port.
    static func isSameOrigin(_ a: URL?, _ b: URL?) -> Bool {
        guard let a, let b,
              a.scheme?.lowercased() == "https", b.scheme?.lowercased() == "https",
              let hostA = a.host?.lowercased(), let hostB = b.host?.lowercased(),
              hostA == hostB else { return false }
        return (a.port ?? 443) == (b.port ?? 443)
    }

    // MARK: - URLSessionTaskDelegate (metrics)

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didFinishCollecting metrics: URLSessionTaskMetrics
    ) {
        let version = metrics.transactionMetrics
            .compactMap { $0.negotiatedTLSProtocolVersion }
            .last
            .flatMap(Self.displayName(for:))
        onTLSVersionObserved?(version)
    }

    // MARK: - Helpers

    private func sha256Fingerprint(of certificate: SecCertificate) -> String {
        let data = SecCertificateCopyData(certificate) as Data
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func displayName(for version: tls_protocol_version_t) -> String? {
        switch version {
        case .TLSv13: return "TLS 1.3"
        case .TLSv12: return "TLS 1.2"
        case .TLSv11: return "TLS 1.1"
        case .TLSv10: return "TLS 1.0"
        case .DTLSv12: return "DTLS 1.2"
        case .DTLSv10: return "DTLS 1.0"
        @unknown default: return nil
        }
    }
}
