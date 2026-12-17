import AVFoundation
import Foundation
import UniformTypeIdentifiers
import anotherMusicCore

final class StreamAssetResourceLoader: NSObject, AVAssetResourceLoaderDelegate, @unchecked Sendable {
    // ponytail: YouTube caps compatible ranged requests at 1 MB; use its advertised chunk size if that changes.
    private static let maximumRangeSize = 1_048_576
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

                repeat {
                    try Task.checkCancellation()
                    let chunkEnd = min(currentOffset + Self.maximumRangeSize - 1, targetEnd)
                    let (data, response) = try await Self.fetch(
                        remoteURL: remoteRequest.url,
                        userAgent: remoteRequest.userAgent,
                        offset: currentOffset,
                        end: chunkEnd
                    )
                    guard !data.isEmpty else { throw URLError(.zeroByteResource) }

                    let totalLength = Self.totalLength(from: response)
                    if let contentRequest {
                        contentRequest.contentLength = totalLength
                        contentRequest.isByteRangeAccessSupported = true
                        contentRequest.contentType = UTType(mimeType: response.mimeType ?? "audio/mp4")?.identifier
                    }
                    if requestsAllData {
                        targetEnd = max(currentOffset, Int(totalLength) - 1)
                    }

                    if let dataRequest, !data.isEmpty {
                        dataRequest.respond(with: data)
                    }
                    currentOffset += data.count
                } while currentOffset <= targetEnd

                loadingRequest.finishLoading()
                self.queue.async { self.tasks.removeValue(forKey: requestID) }
            } catch {
                loadingRequest.finishLoading(with: error)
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

    private static func totalLength(from response: HTTPURLResponse) -> Int64 {
        if let contentRange = response.value(forHTTPHeaderField: "Content-Range"),
           let total = contentRange.split(separator: "/").last,
           let length = Int64(total) {
            return length
        }
        return response.expectedContentLength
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
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return (data, httpResponse)
    }
}
