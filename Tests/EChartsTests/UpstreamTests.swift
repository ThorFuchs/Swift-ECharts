// SPDX-License-Identifier: Apache-2.0
#if os(macOS)
import CryptoKit
import Foundation
@testable import ECharts
import Testing

/// The bundle, lockfile, licences and shared host agree with the code and the contract.
@Suite struct Upstream {
    static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func sha256(_ url: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
    }

    @Test func bundledFilesMatchTheManifestAndLockfile() throws {
        let manifest = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: Self.root.appending(path: "Upstream.json"))) as? [String: Any])
        #expect(manifest["version"] as? String == EChartsRenderer.echartsVersion)
        let files = try #require(manifest["files"] as? [String: String])
        let dir = Self.root.appending(path: "Sources/ECharts/Resources/echarts")
        let onDisk = Set(try FileManager.default.contentsOfDirectory(atPath: dir.path))
        #expect(onDisk == Set(files.keys))
        for (path, sha) in files { #expect(try Self.sha256(dir.appending(path: path)) == sha, "\(path)") }
        let lock = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: Self.root.appending(path: "Scripts/upstream/package-lock.json"))) as? [String: Any])
        let packages = try #require(lock["packages"] as? [String: Any])
        let echarts = try #require(packages["node_modules/echarts"] as? [String: Any])
        #expect(echarts["version"] as? String == EChartsRenderer.echartsVersion)
        #expect(echarts["integrity"] as? String == manifest["npmIntegrity"] as? String)
    }

    @Test func everyBundledComponentIsLicensed() throws {
        let licenses = Self.root.appending(path: "Licenses")
        let notices = try String(contentsOf: licenses.appending(path: "THIRD-PARTY.md"), encoding: .utf8)
        for file in ["ECharts-LICENSE", "ECharts-NOTICE", "ECharts-d3-LICENSE", "zrender-LICENSE", "tslib-LICENSE"] {
            let text = try String(contentsOf: licenses.appending(path: file), encoding: .utf8)
            #expect(!text.isEmpty && notices.contains("### \(file)"), "\(file)")
        }
        #expect(notices.contains("| echarts | \(EChartsRenderer.echartsVersion) | Apache-2.0 |"))
        let notice = try String(contentsOf: Self.root.appending(path: "NOTICE"), encoding: .utf8)
        #expect(notice.contains("Apache ECharts") && notice.contains("The Apache Software Foundation"))
    }

    @Test func sharedHostMatchesTheContract() throws {
        let contract = try String(contentsOf: Self.root.appending(path: "Documentation/ENGINE-PACKAGE-CONTRACT.md"), encoding: .utf8)
        let pattern = try NSRegularExpression(pattern: "`WebRenderHost.swift` SHA-256: `([0-9a-f]{64})`")
        let match = try #require(pattern.firstMatch(in: contract, range: NSRange(contract.startIndex..., in: contract)))
        let recorded = String(contract[Range(match.range(at: 1), in: contract)!])
        #expect(try Self.sha256(Self.root.appending(path: "Sources/ECharts/WebRenderHost.swift")) == recorded)
    }
}
#endif
