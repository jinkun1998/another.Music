import AVFoundation
import Foundation
import UniformTypeIdentifiers
import anotherMusicCore

final class StreamAssetResourceLoader: NSObject, AVAssetResourceLoaderDelegate, @unchecked Sendable {
    // ponytail: YouTube caps compatible ranged requests at 1 MB; use its advertised chunk size if that changes.
    private static let maximumRangeSize = 1_048_576
    private static let httpSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()
    private let queue = DispatchQueue(label: "com.jinkun1998.anothermusic.stream-loader")
    private var tasks: [ObjectIdentifier: Task<Void, Never>] = [:]

    func makeAsset(remoteURL: URL, userAgent: String = playbackUserAgent) -> AVURLAsset {
        let encoded = Data(remoteURL.absoluteString.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "=", with: "")
        var components = URLComponents()
        components.scheme = "anothermusic-stream"
        components.host = "audio"
        components.path = "/\(encoded)"
        components.queryItems = [URLQueryItem(name: "userAgent", value: userAgent)]
        guard let localURL = components.url else {
            preconditionFailure("Could not create stream asset URL")
        }
        let asset = AVURLAsset(url: localURL)
        asset.resourceLoader.setDelegate(self, queue: queue)
        return asset
    }

    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader,
        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest
    ) -> Bool {
        guard let remoteRequest = remoteRequest(for: loadingRequest.request.url) else {
            loadingRequest.finishLoading(with: URLError(.badURL))
            return false
        }

        let requestID = ObjectIdentifier(loadingRequest)
        let dataRequest = loadingRequest.dataRequest
        let contentRequest = loadingRequest.contentInformationRequest
        let offset = Int(dataRequest?.requestedOffset ?? 0)
        let requestedLength = Int(dataRequest?.requestedLength ?? 0)
        let requestsAllData = dataRequest?.requestsAllDataToEndOfResource ?? false

        let task = Task { [weak self] in
            guard let self else { return }
            do {
                var currentOffset = offset
                var targetEnd = requestedLength > 0
                    ? offset + requestedLength - 1
                    : offset
                if requestsAllData {
                    targetEnd = offset + Self.maximumRangeSize - 1
                }
                var didSetContentInfo = false

                repeat {
                    try Task.checkCancellation()
                    let chunkEnd = min(currentOffset + Self.maximumRangeSize - 1, targetEnd)
                    let (data, response) = try await Self.fetchWithRetry(
                        remoteURL: remoteRequest.url,
                        userAgent: remoteRequest.userAgent,
                        offset: currentOffset,
                        end: chunkEnd
                    )
                    guard !data.isEmpty else { throw URLError(.zeroByteResource) }

                    let contentRangeTotal = Self.contentRangeTotal(from: response)
                    let totalLength = contentRangeTotal ?? response.expectedContentLength
                    if !didSetContentInfo, let contentRequest {
                        contentRequest.contentLength = totalLength
                        contentRequest.isByteRangeAccessSupported = true
                        contentRequest.contentType = UTType(mimeType: response.mimeType ?? "audio/mp4")?.identifier
                        didSetContentInfo = true
                    }
                    if requestsAllData, let contentRangeTotal, contentRangeTotal > 0 {
                        targetEnd = max(currentOffset, Int(contentRangeTotal) - 1)
                    }

                    if let dataRequest, !data.isEmpty {
                        dataRequest.respond(with: data)
                    }
                    currentOffset += data.count
                } while currentOffset <= targetEnd

                if !Task.isCancelled {
                    loadingRequest.finishLoading()
                }
                self.queue.async { self.tasks.removeValue(forKey: requestID) }
            } catch {
                if !Task.isCancelled {
                    loadingRequest.finishLoading(with: error)
                }
                self.queue.async { self.tasks.removeValue(forKey: requestID) }
            }
        }

        tasks[requestID] = task
        return true
    }

    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader,
        didCancel loadingRequest: AVAssetResourceLoadingRequest
    ) {
        let requestID = ObjectIdentifier(loadingRequest)
        tasks.removeValue(forKey: requestID)?.cancel()
    }

    private func remoteRequest(for localURL: URL?) -> (url: URL, userAgent: String)? {
        guard let localURL else { return nil }
        let encoded = localURL.lastPathComponent
        guard !encoded.isEmpty else { return nil }
        var base64 = encoded
            .replacingOccurrences(of: "_", with: "/")
            .replacingOccurrences(of: "-", with: "+")
        let padding = String(repeating: "=", count: (4 - base64.count % 4) % 4)
        base64 += padding
        guard let data = Data(base64Encoded: base64),
              let value = String(data: data, encoding: .utf8) else { return nil }
        guard let remoteURL = URL(string: value) else { return nil }
        let userAgent = URLComponents(url: localURL, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first(where: { $0.name == "userAgent" })?
            .value ?? playbackUserAgent
        return (remoteURL, userAgent)
    }

    private static func contentRangeTotal(from response: HTTPURLResponse) -> Int64? {
        guard let contentRange = response.value(forHTTPHeaderField: "Content-Range"),
              let total = contentRange.split(separator: "/").last,
              let length = Int64(total) else {
            return nil
        }
        return length
    }

    private static func fetchWithRetry(
        remoteURL: URL,
        userAgent: String,
        offset: Int,
        end: Int,
        maxAttempts: Int = 3
    ) async throws -> (Data, HTTPURLResponse) {
        var lastError: Error = URLError(.badServerResponse)
        for attempt in 1...maxAttempts {
            try Task.checkCancellation()
            do {
                return try await fetch(remoteURL: remoteURL, userAgent: userAgent, offset: offset, end: end)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
                if attempt < maxAttempts {
                    try await Task.sleep(nanoseconds: UInt64(attempt) * 200_000_000)
                }
            }
        }
        throw lastError
    }

    private static func fetch(
        remoteURL: URL,
        userAgent: String,
        offset: Int,
        end: Int
    ) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: remoteURL)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("bytes=\(offset)-\(end)", forHTTPHeaderField: "Range")
        request.httpShouldHandleCookies = false
        let (data, response) = try await httpSession.data(for: request)
        if let httpResponse = response as? HTTPURLResponse,
           (200...299).contains(httpResponse.statusCode) {
            return (data, httpResponse)
        }
        let code = (response as? HTTPURLResponse)?.statusCode ?? -1

        // Fallback: some googlevideo edges reject Range headers past 1 MB with 403 but accept ?range=X-Y.
        if code == 403, var comps = URLComponents(url: remoteURL, resolvingAgainstBaseURL: false) {
            var items = (comps.queryItems ?? []).filter { $0.name != "range" }
            items.append(URLQueryItem(name: "range", value: "\(offset)-\(end)"))
            comps.queryItems = items
            if let qURL = comps.url {
                var qReq = URLRequest(url: qURL)
                qReq.setValue(userAgent, forHTTPHeaderField: "User-Agent")
                qReq.httpShouldHandleCookies = false
                let (qd, qr) = try await httpSession.data(for: qReq)
                if let qh = qr as? HTTPURLResponse, (200...299).contains(qh.statusCode) {
                    return (qd, qh)
                }
            }
        }
        throw URLError(.badServerResponse)
    }
}
