import Foundation

struct MonitorState: Decodable, Equatable {
    var version: String
    var running: Bool
    var intervalSeconds: Int
    var nextCheckAt: Double?
    var paced: Bool
    var healthy: Bool?
    var notice: String?
    var catalogRefreshing: Bool
    var targets: [WatchRow]
    var notifications: [NotificationRecord]
    var settings: NotificationSettings
    var progress: RoundProgress?
    var nextAllowedStartAt: Double?
    var notificationLanguage: String? = nil
    var refreshingStock: Bool? = nil
    var nextManualCheckAt: Double? = nil

    static let empty = MonitorState(version: "", running: false, intervalSeconds: 30,
        nextCheckAt: nil, paced: false, healthy: nil, notice: nil, catalogRefreshing: false,
        targets: [], notifications: [], settings: .empty, progress: nil, nextAllowedStartAt: nil)
}

struct WatchRow: Decodable, Identifiable, Equatable {
    var id: String { key }
    let key: String
    let target: WatchTarget
    let availability: Availability
    let lastCheckedMs: Double?
    let availabilityDetail: String
    let checkPhase: String?
    let consecutiveFailures: Int
}

struct WatchTarget: Decodable, Equatable {
    let locale: String
    let storeNumber: String
    let storeTitle: String
    let partNumber: String
    let productName: String
}

struct Availability: Decodable, Equatable {
    let kind: String
    let reason: String?
    var isAvailable: Bool { kind == "in_stock" }
    var isUnknown: Bool { kind == "unknown" }
    var label: String {
        switch kind {
        case "in_stock": return L10n.text("Available")
        case "out_of_stock": return L10n.text("Unavailable")
        default:
            switch reason {
            case "not_yet_checked": return L10n.text("Waiting")
            case "pickup_not_open": return L10n.text("Pickup not open")
            default: return L10n.text("Unknown")
            }
        }
    }
}

struct RoundProgress: Decodable, Equatable {
    let completedStores: Int
    let totalStores: Int
    let activeLocation: String?
    let startedAt: Double
    let phase: String
    let waitUntil: Double?
}

struct NotificationSettings: Decodable, Equatable {
    var pushoverEnabled: Bool
    var barkEnabled: Bool
    var pushoverConfigured: Bool
    var barkConfigured: Bool
    var credentialsUnread: Bool? = nil
    static let empty = NotificationSettings(pushoverEnabled: false, barkEnabled: false,
        pushoverConfigured: false, barkConfigured: false)
}

struct NotificationRecord: Decodable, Identifiable, Equatable {
    let id: Int
    let createdAt: Double
    let title: String
    let message: String
    let channel: String
    let status: String
    let error: String?
}

struct CatalogPayload: Decodable, Equatable {
    var locale: String? = nil
    var stores: [StoreItem]
    var products: [ProductItem]
    init(locale: String? = nil, stores: [StoreItem], products: [ProductItem]) {
        self.locale = locale; self.stores = stores; self.products = products
    }
    static let empty = CatalogPayload(stores: [], products: [])
}

struct RegionItem: Decodable, Identifiable, Equatable {
    var id: String { locale }
    let locale: String
    let title: String
    let baseUrl: String
    var displayName: String { L10n.regionName(locale) }
}

struct RegionsPayload: Decodable, Equatable { let regions: [RegionItem] }

struct StoreItem: Decodable, Identifiable, Hashable {
    var id: String { number }
    let number: String
    let name: String
    let title: String
}

struct ProductItem: Decodable, Identifiable, Hashable {
    var id: String { partNumber }
    let partNumber: String
    let category: String
    let family: String
    let capacity: String
    let color: String
    let title: String
    let companionPart: String?

    var familyLabel: String {
        guard !capacity.isEmpty, let range = title.range(of: capacity) else { return title }
        return String(title[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct APIAcknowledgement: Decodable, Equatable { let ok: Bool }

struct ProductGroup: Identifiable {
    struct ID: Hashable {
        let locale: String
        let partNumber: String
    }
    let id: ID
    let name: String
    let rows: [WatchRow]
    var availableCount: Int { rows.filter { $0.availability.isAvailable }.count }
}

extension Array where Element == WatchRow {
    // Partition without changing the insertion order inside either tier.
    var availableFirst: [WatchRow] {
        filter { $0.availability.isAvailable } + filter { !$0.availability.isAvailable }
    }

    var productGroups: [ProductGroup] {
        var order: [ProductGroup.ID] = []
        var buckets: [ProductGroup.ID: [WatchRow]] = [:]
        for row in self {
            let id = ProductGroup.ID(locale: row.target.locale, partNumber: row.target.partNumber)
            if buckets[id] == nil { order.append(id) }
            buckets[id, default: []].append(row)
        }
        let groups = order.compactMap { id -> ProductGroup? in
            guard let rows = buckets[id], let first = rows.first else { return nil }
            return ProductGroup(id: id, name: first.target.productName, rows: rows.availableFirst)
        }
        return groups.filter { $0.availableCount > 0 } + groups.filter { $0.availableCount == 0 }
    }
}

extension MonitorState {
    // The engine publishes response times, not the exact cycle-end timestamp.
    var completedRoundTime: Date? {
        guard healthy != nil, progress == nil, refreshingStock != true,
              !running || nextCheckAt != nil,
              let latest = targets.compactMap(\.lastCheckedMs).max() else { return nil }
        return Date(timeIntervalSince1970: latest / 1000)
    }
}
