import Foundation

/// SHA-1, implemented here so the core needs no crypto library and builds the same on every
/// platform. It is only used for the YouTube Music session header.
public func sha1Hex(_ message: String) -> String {
    sha1Bytes(Array(message.utf8)).map { String(format: "%02x", $0) }.joined()
}

/// The raw SHA-1 digest of the given bytes.
public func sha1Bytes(_ input: [UInt8]) -> [UInt8] {
    var h0: UInt32 = 0x67452301
    var h1: UInt32 = 0xEFCDAB89
    var h2: UInt32 = 0x98BADCFE
    var h3: UInt32 = 0x10325476
    var h4: UInt32 = 0xC3D2E1F0

    var message = input
    let bitLength = UInt64(input.count) * 8
    message.append(0x80)
    while message.count % 64 != 56 {
        message.append(0)
    }
    for shift in stride(from: 56, through: 0, by: -8) {
        message.append(UInt8((bitLength >> UInt64(shift)) & 0xFF))
    }

    var words = [UInt32](repeating: 0, count: 80)
    for chunkStart in stride(from: 0, to: message.count, by: 64) {
        for index in 0..<16 {
            let base = chunkStart + index * 4
            words[index] = (UInt32(message[base]) << 24)
                | (UInt32(message[base + 1]) << 16)
                | (UInt32(message[base + 2]) << 8)
                | UInt32(message[base + 3])
        }
        for index in 16..<80 {
            words[index] = rotateLeft(words[index - 3] ^ words[index - 8] ^ words[index - 14] ^ words[index - 16], 1)
        }

        var a = h0, b = h1, c = h2, d = h3, e = h4
        for index in 0..<80 {
            let f: UInt32
            let k: UInt32
            switch index {
            case 0..<20:
                f = (b & c) | (~b & d)
                k = 0x5A827999
            case 20..<40:
                f = b ^ c ^ d
                k = 0x6ED9EBA1
            case 40..<60:
                f = (b & c) | (b & d) | (c & d)
                k = 0x8F1BBCDC
            default:
                f = b ^ c ^ d
                k = 0xCA62C1D6
            }
            let temp = rotateLeft(a, 5) &+ f &+ e &+ k &+ words[index]
            e = d
            d = c
            c = rotateLeft(b, 30)
            b = a
            a = temp
        }

        h0 = h0 &+ a
        h1 = h1 &+ b
        h2 = h2 &+ c
        h3 = h3 &+ d
        h4 = h4 &+ e
    }

    var digest = [UInt8]()
    digest.reserveCapacity(20)
    for value in [h0, h1, h2, h3, h4] {
        digest.append(UInt8((value >> 24) & 0xFF))
        digest.append(UInt8((value >> 16) & 0xFF))
        digest.append(UInt8((value >> 8) & 0xFF))
        digest.append(UInt8(value & 0xFF))
    }
    return digest
}

private func rotateLeft(_ value: UInt32, _ amount: UInt32) -> UInt32 {
    (value << amount) | (value >> (32 - amount))
}
