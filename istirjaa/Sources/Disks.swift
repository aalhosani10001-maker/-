import Foundation

/// بطاقة ذاكرة (أو قرص خارجي) موصولة بالماك
struct CardDisk: Identifiable, Equatable {
    var id: String          // مثل disk4
    var name: String        // اسم الجهاز أو القارئ
    var volumes: [String]   // أسماء الأقسام الظاهرة
    var size: Int64
    var blockSize: Int
    var proto: String       // نوع الاتصال
    var isCardSlot: Bool

    var title: String {
        if let v = volumes.first(where: { !$0.isEmpty }) { return v }
        return name.isEmpty ? "بطاقة ذاكرة" : name
    }
}

enum Disks {
    static func plist(_ args: [String]) -> [String: Any]? {
        let r = runTool("/usr/sbin/diskutil", args)
        guard r.code == 0, let d = r.out.data(using: .utf8) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: d, format: nil)) as? [String: Any]
    }

    /// كل الأقراص الخارجية والبطاقات (يستبعد قرص النظام الداخلي وملفات الأقراص الوهمية)
    static func list() -> [CardDisk] {
        guard let all = plist(["list", "-plist", "physical"]) else { return [] }
        let entries = all["AllDisksAndPartitions"] as? [[String: Any]] ?? []
        var result: [CardDisk] = []
        for e in entries {
            guard let id = e["DeviceIdentifier"] as? String else { continue }
            guard let info = plist(["info", "-plist", id]) else { continue }
            let isInternal = info["Internal"] as? Bool ?? true
            let removable = (info["RemovableMedia"] as? Bool ?? false) || (info["Removable"] as? Bool ?? false)
            let proto = info["BusProtocol"] as? String ?? ""
            let isCard = proto.localizedCaseInsensitiveContains("secure digital") || proto == "SD"
                || (info["MediaName"] as? String ?? "").localizedCaseInsensitiveContains("sd")
            let virtual = (info["VirtualOrPhysical"] as? String ?? "") == "Virtual"
            if virtual { continue }
            if isInternal && !removable && !isCard { continue }
            let size = (info["TotalSize"] as? NSNumber ?? info["Size"] as? NSNumber)?.int64Value ?? 0
            if size <= 0 { continue }
            var vols: [String] = []
            for p in e["Partitions"] as? [[String: Any]] ?? [] {
                if let v = p["VolumeName"] as? String, !v.isEmpty { vols.append(v) }
            }
            if let v = e["VolumeName"] as? String, !v.isEmpty { vols.append(v) }
            result.append(CardDisk(id: id,
                                   name: (info["MediaName"] as? String ?? "").trimmingCharacters(in: .whitespaces),
                                   volumes: vols, size: size,
                                   blockSize: (info["DeviceBlockSize"] as? NSNumber)?.intValue ?? 512,
                                   proto: proto, isCardSlot: isCard))
        }
        return result
    }

    static func freeSpace(at url: URL) -> Int64 {
        var u = url
        while !FileManager.default.fileExists(atPath: u.path) && u.path != "/" { u.deleteLastPathComponent() }
        let v = try? u.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        if let x = v?.volumeAvailableCapacityForImportantUsage, x > 0 { return x }
        return Int64(v?.volumeAvailableCapacity ?? 0)
    }
}
