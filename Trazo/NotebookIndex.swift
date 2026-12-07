import Foundation

enum NotebookIndex {
    static func write<Entry: Encodable & Identifiable>(
        _ updated: [Entry], replacing previous: [Entry], to url: URL
    ) throws where Entry.ID == UUID {
        let stored: [UUID: [String: Any]]
        do {
            stored = try recordsByID(in: Data(contentsOf: url))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile && previous.isEmpty {
            stored = [:]
        }

        let oldRecords = try recordsByID(in: JSONEncoder().encode(previous))
        let newRecords = try recordsByID(in: JSONEncoder().encode(updated))
        let merged = try updated.map { entry in
            guard let newRecord = newRecords[entry.id] else {
                throw CocoaError(.fileWriteInapplicableStringEncoding)
            }
            guard let storedRecord = stored[entry.id], let oldRecord = oldRecords[entry.id] else {
                return newRecord
            }
            return applyingChanges(from: oldRecord, to: newRecord, over: storedRecord)
        }

        try JSONSerialization.data(withJSONObject: merged, options: [.sortedKeys])
            .write(to: url, options: .atomic)
    }

    private static func recordsByID(in data: Data) throws -> [UUID: [String: Any]] {
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var records: [UUID: [String: Any]] = [:]
        for row in rows {
            guard let rawID = row["id"] as? String, let id = UUID(uuidString: rawID), records[id] == nil else {
                throw CocoaError(.fileReadCorruptFile)
            }
            records[id] = row
        }
        return records
    }

    private static func applyingChanges(
        from previous: [String: Any], to updated: [String: Any], over stored: [String: Any]
    ) -> [String: Any] {
        var result = stored
        for key in Set(previous.keys).union(updated.keys) {
            switch (previous[key], updated[key]) {
            case let (old as NSObject, new as NSObject) where old.isEqual(new):
                continue
            case let (old as [String: Any], new as [String: Any]):
                result[key] = applyingChanges(from: old, to: new, over: stored[key] as? [String: Any] ?? [:])
            case (_, let new):
                result[key] = new
            }
        }
        return result
    }
}
