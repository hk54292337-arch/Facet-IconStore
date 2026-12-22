// SPDX-License-Identifier: GPL-3.0-only
//
//  IconStoreClient.swift
//  Cloud config, store catalog, card-key redemption, entitlement verification,
//  and in-memory ICPK1 (AES-256-GCM) decryption for IconStoreServer.
//

import CryptoKit
import Foundation
import Security
import UIKit
import ZIPFoundation

enum StoreConfig {
    /// 上线时改成你的 HTTPS 域名，例如 https://icons.yourdomain.com
    static let defaultBaseURL = "https://store.gggggka.bond"
    private static let baseURLKey = "Facet.IconStore.BaseURL"

    static var baseURL: String {
        get {
            let saved = UserDefaults.standard.string(forKey: baseURLKey)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return saved.isEmpty ? defaultBaseURL : saved.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        set {
            let clean = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            UserDefaults.standard.set(clean, forKey: baseURLKey)
        }
    }
}

// MARK: - Persistent Device ID (Keychain)

enum DeviceIdentity {
    private static let service = "com.huami.facet.iconstore"
    private static let account = "device_id"

    static var current: String {
        if let existing = readKeychain(), existing.count >= 8 {
            return existing
        }
        let fresh = "DEV-" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        saveKeychain(fresh)
        return fresh
    }

    private static func readKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let str = String(data: data, encoding: .utf8) else {
            return nil
        }
        return str
    }

    private static func saveKeychain(_ value: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        var attrs = query
        attrs[kSecValueData as String] = data
        attrs[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(attrs as CFDictionary, nil)
    }
}

// MARK: - API Models

struct RemoteConfig: Codable {
    var storeEnabled: Bool = true
    var announceTitle: String = "欢迎使用图标工坊"
    var announceText: String = "让每一次点击，都成为视觉享受！"
    var announceUrl: String = ""
    var feedbackTitle: String = "反馈与交流"
    var feedbackText: String = "QQ 群 · 问题反馈与交流"
    var feedbackUrl: String = ""
    var defaultBuyUrl: String = ""
    var minVersion: String = "1.0.0"
    var updateUrl: String = ""
    var updateText: String = ""

    enum CodingKeys: String, CodingKey {
        case storeEnabled = "store_enabled"
        case announceTitle = "announce_title"
        case announceText = "announce_text"
        case announceUrl = "announce_url"
        case feedbackTitle = "feedback_title"
        case feedbackText = "feedback_text"
        case feedbackUrl = "feedback_url"
        case defaultBuyUrl = "default_buy_url"
        case minVersion = "min_version"
        case updateUrl = "update_url"
        case updateText = "update_text"
    }
}

struct StorePack: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    let author: String
    let iconCount: Int
    let price: Double
    let hasWallpaper: Bool
    let hasInteractive: Bool
    let description: String
    let version: String
    let soldCount: Int
    let buyUrl: String
    let previews: [String]
    let size: Int

    enum CodingKeys: String, CodingKey {
        case id, name, author, price, description, version, previews, size
        case iconCount = "icon_count"
        case hasWallpaper = "has_wallpaper"
        case hasInteractive = "has_interactive"
        case soldCount = "sold_count"
        case buyUrl = "buy_url"
    }
}

struct ConfigAPIResponse: Codable {
    let ok: Bool
    let config: RemoteConfig
}

struct PacksAPIResponse: Codable {
    let ok: Bool
    let storeEnabled: Bool?
    let packs: [StorePack]

    enum CodingKeys: String, CodingKey {
        case ok, packs
        case storeEnabled = "store_enabled"
    }
}

struct RedeemAPIResponse: Codable {
    let ok: Bool
    let packId: String?
    let packName: String?
    let message: String?

    enum CodingKeys: String, CodingKey {
        case ok, message
        case packId = "pack_id"
        case packName = "pack_name"
    }
}

struct VerifyAPIResponse: Codable {
    let ok: Bool
    let packId: String
    let version: String
    let cipher: String
    let key: String
    let packUrl: String
    let packSize: Int
    let packSha256: String
    let expiresIn: Int
    let wallpaperUrl: String?
    let wallpaperSize: Int?
    let wallpaperSha256: String?

    enum CodingKeys: String, CodingKey {
        case ok, version, cipher, key
        case packId = "pack_id"
        case packUrl = "pack_url"
        case packSize = "pack_size"
        case packSha256 = "pack_sha256"
        case expiresIn = "expires_in"
        case wallpaperUrl = "wallpaper_url"
        case wallpaperSize = "wallpaper_size"
        case wallpaperSha256 = "wallpaper_sha256"
    }
}

private struct ErrorBody: Codable {
    let detail: String?
}

enum IconStoreError: LocalizedError {
    case invalidURL
    case server(String)
    case decryptFailed

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "服务器地址无效"
        case .server(let msg): return msg
        case .decryptFailed: return "素材包解密失败或已损坏"
        }
    }
}

// MARK: - In-Memory ICPK1 Decryptor

enum ICPK1Decryptor {
    private static let magic = Data("ICPK1\0".utf8)

    static func decrypt(_ data: Data, keyBase64: String) throws -> Data {
        guard let keyData = Data(base64Encoded: keyBase64), keyData.count == 32 else {
            throw IconStoreError.decryptFailed
        }
        guard data.count > 18, data.prefix(6) == magic else {
            throw IconStoreError.decryptFailed
        }
        let prefix = data.subdata(in: 6..<14)
        let chunkSize = data.subdata(in: 14..<18).withUnsafeBytes { raw -> Int in
            Int(UInt32(bigEndian: raw.load(as: UInt32.self)))
        }
        guard chunkSize > 0 else { throw IconStoreError.decryptFailed }

        let key = SymmetricKey(data: keyData)
        let step = chunkSize + 16
        var pos = 18
        var index: UInt32 = 0
        var output = Data()

        while pos < data.count {
            let end = min(data.count, pos + step)
            let blob = data.subdata(in: pos..<end)
            pos = end
            guard blob.count >= 16 else { throw IconStoreError.decryptFailed }

            let isLast = pos >= data.count
            var nonceBytes = prefix
            var beIndex = index.bigEndian
            withUnsafeBytes(of: &beIndex) { nonceBytes.append(contentsOf: $0) }

            let nonce = try AES.GCM.Nonce(data: nonceBytes)
            let ciphertext = blob.prefix(blob.count - 16)
            let tag = blob.suffix(16)
            let sealed = try AES.GCM.SealedBox(nonce: nonce, ciphertext: ciphertext, tag: tag)
            let aad = Data([isLast ? 0x01 : 0x00])
            let plain = try AES.GCM.open(sealed, using: key, authenticating: aad)
            output.append(plain)
            index += 1
        }
        return output
    }
}

// MARK: - HTTP Client

final class IconStoreClient {
    static let shared = IconStoreClient()
    private let session: URLSession

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 120
        session = URLSession(configuration: cfg)
    }

    private func makeURL(_ path: String, query: [URLQueryItem] = []) throws -> URL {
        guard var comp = URLComponents(string: StoreConfig.baseURL + path) else {
            throw IconStoreError.invalidURL
        }
        if !query.isEmpty { comp.queryItems = query }
        guard let url = comp.url else { throw IconStoreError.invalidURL }
        return url
    }

    private func decodeError(_ data: Data, status: Int) -> IconStoreError {
        if let err = try? JSONDecoder().decode(ErrorBody.self, from: data),
           let detail = err.detail, !detail.isEmpty {
            return .server(detail)
        }
        return .server("请求失败 (HTTP \(status))")
    }

    func fetchConfig() async throws -> RemoteConfig {
        let url = try makeURL("/api/config")
        let (data, resp) = try await session.data(from: url)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            throw decodeError(data, status: code)
        }
        return try JSONDecoder().decode(ConfigAPIResponse.self, from: data).config
    }

    func fetchPacks() async throws -> (enabled: Bool, packs: [StorePack]) {
        let url = try makeURL("/api/packs")
        let (data, resp) = try await session.data(from: url)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            throw decodeError(data, status: code)
        }
        let decoded = try JSONDecoder().decode(PacksAPIResponse.self, from: data)
        return (decoded.storeEnabled ?? true, decoded.packs)
    }

    func fetchMyPacks() async throws -> [StorePack] {
        let url = try makeURL("/api/my/packs", query: [
            URLQueryItem(name: "device_id", value: DeviceIdentity.current),
        ])
        let (data, resp) = try await session.data(from: url)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            throw decodeError(data, status: code)
        }
        return try JSONDecoder().decode(PacksAPIResponse.self, from: data).packs
    }

    func redeem(code: String) async throws -> RedeemAPIResponse {
        let url = try makeURL("/api/redeem")
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = ["code": code, "device_id": DeviceIdentity.current]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            throw decodeError(data, status: status)
        }
        return try JSONDecoder().decode(RedeemAPIResponse.self, from: data)
    }

    func verifyAndDownload(packID: String) async throws -> (zipData: Data, wallpaperData: Data?) {
        let url = try makeURL("/api/verify")
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = ["device_id": DeviceIdentity.current, "pack_id": packID]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            throw decodeError(data, status: status)
        }
        let verify = try JSONDecoder().decode(VerifyAPIResponse.self, from: data)
        guard let packURL = URL(string: verify.packUrl) else { throw IconStoreError.invalidURL }
        let (encPack, pResp) = try await session.data(from: packURL)
        guard let pHttp = pResp as? HTTPURLResponse, (200..<300).contains(pHttp.statusCode) else {
            throw IconStoreError.server("素材包下载失败")
        }
        let zipData = try ICPK1Decryptor.decrypt(encPack, keyBase64: verify.key)

        var wpData: Data?
        if let wpUrlStr = verify.wallpaperUrl, let wpURL = URL(string: wpUrlStr) {
            let (encWp, wResp) = try await session.data(from: wpURL)
            if let wHttp = wResp as? HTTPURLResponse, (200..<300).contains(wHttp.statusCode) {
                wpData = try? ICPK1Decryptor.decrypt(encWp, keyBase64: verify.key)
            }
        }
        return (zipData, wpData)
    }
}

// MARK: - Local & Store Pack Library

struct LocalIconPack: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var author: String
    var version: String
    var iconCount: Int
    var isStorePack: Bool
    var hasWallpaper: Bool
    var previewPNGs: [Data]
    var createdAt: Date
}

enum IconPackArchiveParser {
    /// 从 ZIP 二进制内存解析出 [IconImport]（支持 <bundleID>.png 以及 pack.json / AppNameMap.json）。
    static func parseIcons(from zipData: Data) throws -> [IconImport] {
        guard let archive = try? Archive(data: zipData, accessMode: .read, pathEncoding: nil) else {
            throw IconThemeError.invalidInput("无法读取图标包 ZIP 文件")
        }
        var nameMap: [String: String] = [:]
        for entry in archive where entry.type == .file {
            let last = (entry.path as NSString).lastPathComponent.lowercased()
            if last == "appnamemap.json" || last == "pack.json" {
                var jsonBytes = Data()
                _ = try? archive.extract(entry) { jsonBytes.append($0) }
                if let obj = try? JSONSerialization.jsonObject(with: jsonBytes) as? [String: String] {
                    nameMap.merge(obj) { _, new in new }
                }
            }
        }

        var seen = Set<String>()
        var icons: [IconImport] = []
        for entry in archive where entry.type == .file {
            let path = entry.path
            if path.contains("__MACOSX/") { continue }
            let fileName = (path as NSString).lastPathComponent
            let ext = (fileName as NSString).pathExtension.lowercased()
            guard ext == "png" || ext == "jpg" || ext == "jpeg" || ext == "webp" else { continue }
            let bundleID = (fileName as NSString).deletingPathExtension
            guard IconLayout.validBundleID(bundleID),
                  seen.insert(bundleID.lowercased()).inserted else { continue }

            var raw = Data()
            _ = try archive.extract(entry) { raw.append($0) }
            guard let img = UIImage(data: raw),
                  let png = Skins.png(from: img, size: CGSize(width: 256, height: 256)) else {
                continue
            }
            let title = nameMap[bundleID] ?? IconThemeStore.friendlyName(for: bundleID)
            icons.append(IconImport(id: bundleID, title: title, png: png))
        }
        return icons
    }
}

@MainActor
final class IconStoreViewModel: ObservableObject {
    @Published var config = RemoteConfig()
    @Published var storeEnabled = true
    @Published var storePacks: [StorePack] = []
    @Published var localPacks: [LocalIconPack] = []
    @Published var activePackID: String?
    @Published var redeemedPackIDs: Set<String> = []
    @Published var excludedBundleIDs: Set<String> = []
    @Published var loadingStore = false
    @Published var busyMessage: String?
    @Published var toastMessage: String?

    private let fm = FileManager.default
    private let activePackKey = "Facet.IconStore.ActivePackID"
    private let excludedKey = "Facet.IconStore.ExcludedBundles"

    private var libraryDir: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Facet/IconPacks", isDirectory: true)
    }

    private var indexURL: URL { libraryDir.appendingPathComponent("index.json") }

    init() {
        activePackID = UserDefaults.standard.string(forKey: activePackKey)
        if let arr = UserDefaults.standard.stringArray(forKey: excludedKey) {
            excludedBundleIDs = Set(arr)
        }
        loadLocalLibrary()
    }

    var activePack: LocalIconPack? {
        localPacks.first { $0.id == activePackID } ?? localPacks.first
    }

    func selectPack(_ id: String) {
        activePackID = id
        UserDefaults.standard.set(id, forKey: activePackKey)
    }

    func toggleExcluded(_ bundleID: String) {
        if excludedBundleIDs.contains(bundleID) {
            excludedBundleIDs.remove(bundleID)
        } else {
            excludedBundleIDs.insert(bundleID)
        }
        UserDefaults.standard.set(Array(excludedBundleIDs), forKey: excludedKey)
    }

    func refreshAll() async {
        loadingStore = true
        defer { loadingStore = false }
        async let cfgTask: RemoteConfig? = try? IconStoreClient.shared.fetchConfig()
        async let packsTask: (enabled: Bool, packs: [StorePack])? = try? IconStoreClient.shared.fetchPacks()
        async let myTask: [StorePack]? = try? IconStoreClient.shared.fetchMyPacks()

        if let cfg = await cfgTask { config = cfg }
        if let res = await packsTask {
            storeEnabled = res.enabled
            storePacks = res.packs
        }
        if let my = await myTask {
            redeemedPackIDs = Set(my.map(\.id))
            syncRedeemedMetadata(my)
        }
    }

    func redeem(code: String) async -> Bool {
        busyMessage = "正在核销卡密…"
        defer { busyMessage = nil }
        do {
            let res = try await IconStoreClient.shared.redeem(code: code)
            await refreshAll()
            if let pid = res.packId {
                selectPack(pid)
            }
            toastMessage = res.message ?? "兑换成功"
            return true
        } catch {
            toastMessage = error.localizedDescription
            return false
        }
    }

    func importLocalZip(from url: URL, name: String? = nil) async {
        busyMessage = "正在导入图标包…"
        defer { busyMessage = nil }
        do {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let zipData = try Data(contentsOf: url)
            let icons = try await Task.detached(priority: .userInitiated) {
                try IconPackArchiveParser.parseIcons(from: zipData)
            }.value
            guard !icons.isEmpty else {
                toastMessage = "压缩包里没有识别到以 Bundle ID 命名的图标（如 com.tencent.xin.png）"
                return
            }
            let id = "local_" + UUID().uuidString.prefix(8)
            let packDir = libraryDir.appendingPathComponent(id, isDirectory: true)
            try fm.createDirectory(at: packDir, withIntermediateDirectories: true)
            try zipData.write(to: packDir.appendingPathComponent("pack.zip"))

            let packName = name ?? (url.deletingPathExtension().lastPathComponent)
            let item = LocalIconPack(
                id: id,
                name: packName,
                author: "本地导入",
                version: "1.0.0",
                iconCount: icons.count,
                isStorePack: false,
                hasWallpaper: false,
                previewPNGs: Array(icons.prefix(4).map(\.png)),
                createdAt: Date()
            )
            localPacks.insert(item, at: 0)
            saveLocalLibrary()
            selectPack(id)
            toastMessage = "已导入「\(packName)」，共 \(icons.count) 枚图标"
        } catch {
            toastMessage = error.localizedDescription
        }
    }

    func importLocalImages(from urls: [URL], name: String) async {
        busyMessage = "正在整理散图…"
        defer { busyMessage = nil }
        do {
            let icons = try await Task.detached(priority: .userInitiated) {
                try IconImport.read(urls, titles: [:])
            }.value
            guard !icons.isEmpty else {
                toastMessage = "未识别到有效的 Bundle ID PNG 图标"
                return
            }
            let id = "local_" + UUID().uuidString.prefix(8)
            let packDir = libraryDir.appendingPathComponent(id, isDirectory: true)
            try fm.createDirectory(at: packDir, withIntermediateDirectories: true)
            let zipURL = packDir.appendingPathComponent("pack.zip")
            let archive = try Archive(url: zipURL, accessMode: .create)
            for icon in icons {
                try archive.addEntry(with: "\(icon.id).png", type: .file, uncompressedSize: Int64(icon.png.count)) { pos, size in
                    let start = Int(pos)
                    let end = min(icon.png.count, start + size)
                    return icon.png.subdata(in: start..<end)
                }
            }
            let item = LocalIconPack(
                id: id,
                name: name,
                author: "本地整理",
                version: "1.0.0",
                iconCount: icons.count,
                isStorePack: false,
                hasWallpaper: false,
                previewPNGs: Array(icons.prefix(4).map(\.png)),
                createdAt: Date()
            )
            localPacks.insert(item, at: 0)
            saveLocalLibrary()
            selectPack(id)
            toastMessage = "已整理「\(name)」，共 \(icons.count) 枚图标"
        } catch {
            toastMessage = error.localizedDescription
        }
    }

    func deleteLocalPack(_ pack: LocalIconPack) {
        localPacks.removeAll { $0.id == pack.id }
        try? fm.removeItem(at: libraryDir.appendingPathComponent(pack.id))
        saveLocalLibrary()
        if activePackID == pack.id {
            activePackID = localPacks.first?.id
        }
    }

    /// 获取图标包内的全部图标（商店包会先联网核对权益并在内存中解密，不落地明文 zip）。
    func loadIconsForApply(pack: LocalIconPack) async throws -> (icons: [IconImport], wallpaper: UIImage?) {
        if pack.isStorePack {
            busyMessage = "正在联网核对权益并解密素材…"
            defer { busyMessage = nil }
            let (zipData, wpData) = try await IconStoreClient.shared.verifyAndDownload(packID: pack.id)
            let icons = try await Task.detached(priority: .userInitiated) {
                try IconPackArchiveParser.parseIcons(from: zipData)
            }.value
            let wp = wpData.flatMap { UIImage(data: $0) }
            return (icons, wp)
        } else {
            let zipURL = libraryDir.appendingPathComponent(pack.id).appendingPathComponent("pack.zip")
            let zipData = try Data(contentsOf: zipURL)
            let icons = try await Task.detached(priority: .userInitiated) {
                try IconPackArchiveParser.parseIcons(from: zipData)
            }.value
            return (icons, nil)
        }
    }

    private func syncRedeemedMetadata(_ packs: [StorePack]) {
        for p in packs where !localPacks.contains(where: { $0.id == p.id }) {
            localPacks.insert(LocalIconPack(
                id: p.id,
                name: p.name,
                author: p.author,
                version: p.version,
                iconCount: p.iconCount,
                isStorePack: true,
                hasWallpaper: p.hasWallpaper,
                previewPNGs: [],
                createdAt: Date()
            ), at: 0)
        }
        saveLocalLibrary()
    }

    private func loadLocalLibrary() {
        guard let data = try? Data(contentsOf: indexURL),
              let list = try? JSONDecoder().decode([LocalIconPack].self, from: data) else {
            return
        }
        localPacks = list
    }

    private func saveLocalLibrary() {
        try? fm.createDirectory(at: libraryDir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(localPacks) {
            try? data.write(to: indexURL)
        }
    }
}
