import Foundation
import SwiftData

/// Version 1 of the stored schema.
///
/// The model list lives in a `VersionedSchema` rather than being passed inline
/// to `ModelContainer` so that adding V2 later is a matter of writing a second
/// enum and a `MigrationStage`, with the V1 shape still on record. Without
/// this, the first schema change that is not automatically lightweight has
/// nothing to migrate *from*.
enum HealthSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            HealthProfile.self,
            AllergyRecord.self,
            MedicalHistoryItem.self,
            EmergencyContact.self,
            Medication.self,
            Doctor.self,
            Appointment.self,
            DoctorQuestion.self,
            HealthObservation.self,
            LabResult.self,
            MetricEntry.self,
            Vaccination.self,
            MedicalProcedure.self,
            HealthNote.self,
            HealthDocument.self,
            RoutineDayLog.self,
        ]
    }
}

/// Migration plan. Empty stages today; the point is that the structure exists,
/// so a future version is added here instead of hoping for a lightweight
/// migration.
enum HealthMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [HealthSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}

/// Owns the `ModelContainer` and the few operations that need to reason about
/// the store as a whole.
///
/// The app talks to SwiftData through `@Query` and `modelContext` everywhere
/// else — this type deliberately does not wrap those in a repository layer,
/// which would cost the automatic view updates that make the timeline live.
/// What it does centralize is container creation (including the failure path),
/// the singleton profile, saving with a typed error, and bulk delete.
enum PersistenceController {
    /// Where the store lives, kept explicit so Export and Delete All can reason
    /// about it and so a future import can place a file here.
    static var storeURL: URL {
        URL.applicationSupportDirectory.appending(path: "HealthTimeline.store")
    }

    /// Builds the live, on-disk container.
    ///
    /// Local-first and local-only: no CloudKit configuration, so nothing is
    /// synced off the device by the framework.
    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: HealthSchemaV1.self)
        let configuration = ModelConfiguration(
            schema: schema,
            url: storeURL,
            allowsSave: true,
            cloudKitDatabase: .none
        )
        let memoryConfiguration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: true,
            allowsSave: true,
            cloudKitDatabase: .none
        )

        return try ModelContainer(
            for: schema,
            migrationPlan: HealthMigrationPlan.self,
            configurations: [inMemory ? memoryConfiguration : configuration]
        )
    }

    /// An in-memory container for previews and for the fallback path when the
    /// on-disk store cannot be opened. Force-unwrapped deliberately: an
    /// in-memory store that cannot be created means the schema itself is
    /// invalid, which is a programmer error that should fail loudly in
    /// development rather than be papered over.
    static func makePreviewContainer() -> ModelContainer {
        do {
            return try makeContainer(inMemory: true)
        } catch {
            fatalError("The schema is invalid, so no store can be created: \(error)")
        }
    }

    // MARK: - Profile

    /// Returns the one `HealthProfile`, creating it on first launch.
    ///
    /// Written as find-or-create rather than relying on a unique constraint so
    /// that a store which somehow ends up with two profiles resolves to the
    /// oldest one instead of failing.
    @discardableResult
    static func profile(in context: ModelContext) -> HealthProfile {
        let descriptor = FetchDescriptor<HealthProfile>(
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        if let existing = try? context.fetch(descriptor), let first = existing.first {
            return first
        }

        let profile = HealthProfile()
        context.insert(profile)
        try? context.save()
        return profile
    }

    // MARK: - Saving

    /// Saves, turning a store failure into a typed error the UI can show.
    ///
    /// Nothing in the app calls `try? context.save()` on a user edit: a save
    /// that fails silently is how health information gets lost.
    static func save(_ context: ModelContext) throws {
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            throw AppError.saveFailed(underlying: error.localizedDescription)
        }
    }

    // MARK: - Bulk delete

    /// Deletes every record in the store.
    ///
    /// Used by Settings ▸ Delete All Health Data, behind a typed confirmation,
    /// and by the sample-data reset in debug builds. Each model type is deleted
    /// separately rather than by destroying the store file so that the
    /// container stays valid and open views do not need to be torn down.
    static func deleteAllData(in context: ModelContext) throws {
        // Documents first: their external files are released as the records go.
        try context.delete(model: HealthDocument.self)
        try context.delete(model: HealthNote.self)
        try context.delete(model: DoctorQuestion.self)
        try context.delete(model: HealthObservation.self)
        try context.delete(model: LabResult.self)
        try context.delete(model: MetricEntry.self)
        try context.delete(model: Vaccination.self)
        try context.delete(model: MedicalProcedure.self)
        try context.delete(model: Appointment.self)
        try context.delete(model: Medication.self)
        try context.delete(model: Doctor.self)
        try context.delete(model: AllergyRecord.self)
        try context.delete(model: MedicalHistoryItem.self)
        try context.delete(model: EmergencyContact.self)
        try context.delete(model: HealthProfile.self)
        try context.delete(model: RoutineDayLog.self)

        do {
            try context.save()
        } catch {
            throw AppError.saveFailed(underlying: error.localizedDescription)
        }
    }

    /// Rough record count, for the Settings summary and the export screen.
    static func recordCount(in context: ModelContext) -> Int {
        func count<T: PersistentModel>(_ type: T.Type) -> Int {
            (try? context.fetchCount(FetchDescriptor<T>())) ?? 0
        }

        return count(Medication.self) + count(Appointment.self) + count(LabResult.self)
            + count(HealthObservation.self) + count(MetricEntry.self) + count(Vaccination.self)
            + count(MedicalProcedure.self) + count(HealthNote.self)
            + count(HealthDocument.self) + count(Doctor.self) + count(DoctorQuestion.self)
            + count(AllergyRecord.self) + count(MedicalHistoryItem.self)
    }
}
