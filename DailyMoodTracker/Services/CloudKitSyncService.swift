//
//  CloudKitSyncService.swift
//  DailyMoodTracker
//
//  Private iCloud (CloudKit) sync so 100% of user mood entries, media,
//  profile preferences, and Future Letters stay in the user's personal
//  iCloud Private Database with zero data sent to developer servers.
//

import CloudKit
import Foundation

final class CloudKitSyncService: CloudSyncClient {
    static let shared = CloudKitSyncService()

    static let containerIdentifier = "iCloud.com.aibymm.moodflex"
    static let zoneID = CKRecordZone.ID(zoneName: "MoodFlexPrivateZone", ownerName: CKCurrentUserDefaultName)

    private enum RecordType {
        static let moodEntry = "MoodEntry"
        static let profile = "MoodProfile"
        static let futureLetters = "MoodFutureLetters"
    }

    private enum FixedRecordName {
        static let profile = "user_profile"
        static let futureLetters = "future_letters"
    }

    private let container: CKContainer
    private let database: CKDatabase
    private let stateLock = NSLock()
    private var _statusMessageOverride: String?
    private var zoneCreated = false

    var statusMessageOverride: String? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return _statusMessageOverride
    }

    private func setStatusMessageOverride(_ value: String?) {
        stateLock.lock()
        _statusMessageOverride = value
        stateLock.unlock()
    }

    private init() {
        let container = CKContainer(identifier: Self.containerIdentifier)
        self.container = container
        self.database = container.privateCloudDatabase
    }

    // MARK: - Account & Zone Helpers

    private func ensureAccountAndZoneAvailable() async -> Bool {
        do {
            let status = try await container.accountStatus()
            guard status == .available else {
                setStatusMessageOverride(L10n.string("Sign in to iCloud to back up"))
                return false
            }
            setStatusMessageOverride(nil)
            return try await ensureZoneExists()
        } catch {
            setStatusMessageOverride(nil)
            return false
        }
    }

    private func ensureZoneExists() async throws -> Bool {
        stateLock.lock()
        let alreadyCreated = zoneCreated
        stateLock.unlock()
        if alreadyCreated { return true }

        let zone = CKRecordZone(zoneID: Self.zoneID)
        _ = try await saveZone(zone)

        stateLock.lock()
        zoneCreated = true
        stateLock.unlock()
        return true
    }

    // MARK: - Record Mapping (Testable & Deterministic)

    static func makeRecord(from entry: MoodEntry, zoneID: CKRecordZone.ID = CloudKitSyncService.zoneID) -> CKRecord {
        let recordID = CKRecord.ID(recordName: entry.id.uuidString, zoneID: zoneID)
        let record = CKRecord(recordType: RecordType.moodEntry, recordID: recordID)

        record["date"] = entry.date as CKRecordValue
        record["mood"] = entry.mood.rawValue as CKRecordValue
        record["customEmoji"] = entry.customEmoji as CKRecordValue?
        record["spectrumMood"] = entry.spectrumMood as CKRecordValue?
        record["customMoodName"] = entry.customMoodName as CKRecordValue?
        record["customColorHex"] = entry.customColorHex as CKRecordValue?
        record["customShape"] = entry.customShape as CKRecordValue?
        record["note"] = entry.note as CKRecordValue
        // CloudKit rejects empty arrays when inferring/updating list field types; store nil when empty.
        record["tags"] = entry.tags.isEmpty ? nil : (entry.tags.map(\.rawValue) as CKRecordValue)
        record["photoFileName"] = entry.photoFileName as CKRecordValue?
        record["audioFileName"] = entry.audioFileName as CKRecordValue?
        record["audioDuration"] = entry.audioDuration as CKRecordValue?
        record["updatedAt"] = Date() as CKRecordValue

        if let photoFile = entry.photoFileName {
            if !MediaStorage.exists(fileName: photoFile), let data = entry.photoData {
                MediaStorage.save(data: data, fileName: photoFile)
            }
            if MediaStorage.exists(fileName: photoFile) {
                record["photoAsset"] = CKAsset(fileURL: MediaStorage.fileURL(for: photoFile))
            } else {
                record["photoAsset"] = nil
            }
        } else {
            record["photoAsset"] = nil
        }

        if let audioFile = entry.audioFileName {
            if !MediaStorage.exists(fileName: audioFile), let data = entry.audioData {
                MediaStorage.save(data: data, fileName: audioFile)
            }
            if MediaStorage.exists(fileName: audioFile) {
                record["audioAsset"] = CKAsset(fileURL: MediaStorage.fileURL(for: audioFile))
            } else {
                record["audioAsset"] = nil
            }
        } else {
            record["audioAsset"] = nil
        }

        return record
    }

    static func makeEntry(from record: CKRecord, persistAssets: Bool = true) -> MoodEntry? {
        guard let id = UUID(uuidString: record.recordID.recordName),
              let date = record["date"] as? Date,
              let moodRaw = record["mood"] as? String,
              let mood = MoodType(rawValue: moodRaw) else {
            return nil
        }

        let customEmoji = record["customEmoji"] as? String
        let spectrumMood = record["spectrumMood"] as? String
        let customMoodName = record["customMoodName"] as? String
        let customColorHex = record["customColorHex"] as? String
        let customShape = record["customShape"] as? String
        let note = record["note"] as? String ?? ""
        let tagRawValues = record["tags"] as? [String] ?? []
        let tags = tagRawValues.compactMap { MoodTag(rawValue: $0) }
        let photoFileName = record["photoFileName"] as? String
        let audioFileName = record["audioFileName"] as? String
        let audioDuration = record["audioDuration"] as? Double

        var loadedPhotoData: Data? = nil
        if let photoFile = photoFileName,
           let asset = record["photoAsset"] as? CKAsset,
           let fileURL = asset.fileURL,
           let data = try? Data(contentsOf: fileURL) {
            if persistAssets && !MediaStorage.exists(fileName: photoFile) {
                MediaStorage.save(data: data, fileName: photoFile)
            } else if !persistAssets {
                loadedPhotoData = data
            }
        }

        var loadedAudioData: Data? = nil
        if let audioFile = audioFileName,
           let asset = record["audioAsset"] as? CKAsset,
           let fileURL = asset.fileURL,
           let data = try? Data(contentsOf: fileURL) {
            if persistAssets && !MediaStorage.exists(fileName: audioFile) {
                MediaStorage.save(data: data, fileName: audioFile)
            } else if !persistAssets {
                loadedAudioData = data
            }
        }

        return MoodEntry(
            id: id,
            date: date,
            mood: mood,
            customEmoji: customEmoji,
            spectrumMood: spectrumMood,
            customMoodName: customMoodName,
            customColorHex: customColorHex,
            customShape: customShape,
            note: note,
            tags: tags,
            photoFileName: photoFileName,
            audioFileName: audioFileName,
            photoData: loadedPhotoData,
            audioData: loadedAudioData,
            audioDuration: audioDuration
        )
    }

    // MARK: - CloudSyncClient

    @discardableResult
    func pushEntries(_ entries: [MoodEntry]) async -> Bool {
        guard !entries.isEmpty else { return true }
        guard await ensureAccountAndZoneAvailable() else { return false }

        let records = entries.map { Self.makeRecord(from: $0, zoneID: Self.zoneID) }
        let batchSize = 100
        for start in stride(from: 0, to: records.count, by: batchSize) {
            let end = min(start + batchSize, records.count)
            let chunk = Array(records[start..<end])
            do {
                try await modifyRecords(recordsToSave: chunk, recordIDsToDelete: [])
            } catch {
                print("⚠️ CloudKit push failed: \(error.localizedDescription)")
                return false
            }
        }
        return true
    }

    func pullEntries() async -> [MoodEntry]? {
        guard await ensureAccountAndZoneAvailable() else { return nil }

        do {
            let records = try await fetchAllRecordsInZone()
            return records
                .filter { $0.recordType == RecordType.moodEntry }
                .compactMap { Self.makeEntry(from: $0, persistAssets: true) }
        } catch let ckError as CKError where ckError.code == .zoneNotFound || ckError.code == .unknownItem {
            return []
        } catch {
            print("⚠️ CloudKit pull failed: \(error.localizedDescription)")
            return nil
        }
    }

    @discardableResult
    func deleteRemoteEntry(id: UUID) async -> Bool {
        guard await ensureAccountAndZoneAvailable() else { return false }

        let recordID = CKRecord.ID(recordName: id.uuidString, zoneID: Self.zoneID)
        do {
            try await modifyRecords(recordsToSave: [], recordIDsToDelete: [recordID])
            return true
        } catch let ckError as CKError where ckError.code == .unknownItem || ckError.code == .zoneNotFound {
            return true
        } catch {
            print("⚠️ CloudKit delete failed: \(error.localizedDescription)")
            return false
        }
    }

    func syncProfile() async {
        guard await ensureAccountAndZoneAvailable() else { return }

        // 1. Sync user profile (name + saved custom emojis)
        let profileID = CKRecord.ID(recordName: FixedRecordName.profile, zoneID: Self.zoneID)
        let existingProfile = await fetchRecordIfExists(recordID: profileID)

        let localName = UserDefaults.standard.string(forKey: "userName") ?? "User"
        let localEmojis = UserDefaults.standard.stringArray(forKey: "savedCustomEmojis") ?? []

        let remoteName = existingProfile?["name"] as? String
        let remoteEmojis = existingProfile?["savedCustomEmojis"] as? [String] ?? []

        let mergedName: String
        if localName == "User", let remoteName, !remoteName.isEmpty, remoteName != "User" {
            mergedName = remoteName
            UserDefaults.standard.set(remoteName, forKey: "userName")
        } else {
            mergedName = localName
        }

        var mergedEmojis = localEmojis
        for emoji in remoteEmojis where !mergedEmojis.contains(emoji) {
            mergedEmojis.append(emoji)
        }
        if mergedEmojis != localEmojis {
            UserDefaults.standard.set(mergedEmojis, forKey: "savedCustomEmojis")
        }

        let profileRecord = existingProfile ?? CKRecord(recordType: RecordType.profile, recordID: profileID)
        profileRecord["name"] = mergedName as CKRecordValue
        profileRecord["savedCustomEmojis"] = mergedEmojis.isEmpty ? nil : (mergedEmojis as CKRecordValue)
        profileRecord["updatedAt"] = Date() as CKRecordValue
        try? await modifyRecords(recordsToSave: [profileRecord], recordIDsToDelete: [])

        // 2. Sync Future Letters
        let lettersID = CKRecord.ID(recordName: FixedRecordName.futureLetters, zoneID: Self.zoneID)
        let existingLetters = await fetchRecordIfExists(recordID: lettersID)
        if let remotePayload = existingLetters?["payloadData"] as? Data {
            await FutureLetterStore.shared.mergeFromCloud(payloadData: remotePayload)
        }
        if let mergedPayload = FutureLetterStore.shared.exportPayloadData() {
            let lettersRecord = existingLetters ?? CKRecord(recordType: RecordType.futureLetters, recordID: lettersID)
            lettersRecord["payloadData"] = mergedPayload as CKRecordValue
            lettersRecord["updatedAt"] = Date() as CKRecordValue
            try? await modifyRecords(recordsToSave: [lettersRecord], recordIDsToDelete: [])
        }
    }

    func deleteRemoteFutureLetters() async {
        guard await ensureAccountAndZoneAvailable() else { return }
        let lettersID = CKRecord.ID(recordName: FixedRecordName.futureLetters, zoneID: Self.zoneID)
        do {
            try await modifyRecords(recordsToSave: [], recordIDsToDelete: [lettersID])
        } catch let ckError as CKError where ckError.code == .unknownItem || ckError.code == .zoneNotFound {
            // Already absent
        } catch {
            print("⚠️ CloudKit delete future letters failed: \(error.localizedDescription)")
        }
    }

    // MARK: - CloudKit Async Operation Wrappers (iOS 16+)

    private func saveZone(_ zone: CKRecordZone) async throws -> CKRecordZone {
        try await withCheckedThrowingContinuation { continuation in
            let op = CKModifyRecordZonesOperation(recordZonesToSave: [zone], recordZoneIDsToDelete: nil)
            op.modifyRecordZonesResultBlock = { result in
                switch result {
                case .success:
                    continuation.resume(returning: zone)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
            database.add(op)
        }
    }

    private func fetchRecordIfExists(recordID: CKRecord.ID) async -> CKRecord? {
        do {
            return try await database.record(for: recordID)
        } catch {
            return nil
        }
    }

    private func modifyRecords(recordsToSave: [CKRecord], recordIDsToDelete: [CKRecord.ID]) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let op = CKModifyRecordsOperation(recordsToSave: recordsToSave, recordIDsToDelete: recordIDsToDelete)
            op.savePolicy = .allKeys
            op.isAtomic = false
            op.modifyRecordsResultBlock = { result in
                switch result {
                case .success:
                    continuation.resume(returning: ())
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
            database.add(op)
        }
    }

    private func fetchAllRecordsInZone() async throws -> [CKRecord] {
        try await withCheckedThrowingContinuation { continuation in
            var fetched: [CKRecord] = []
            let config = CKFetchRecordZoneChangesOperation.ZoneConfiguration()
            config.previousServerChangeToken = nil

            let op = CKFetchRecordZoneChangesOperation(
                recordZoneIDs: [Self.zoneID],
                configurationsByRecordZoneID: [Self.zoneID: config]
            )
            op.recordWasChangedBlock = { _, result in
                if case .success(let record) = result {
                    fetched.append(record)
                }
            }
            op.fetchRecordZoneChangesResultBlock = { result in
                switch result {
                case .success:
                    continuation.resume(returning: fetched)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
            database.add(op)
        }
    }
}
