import Foundation
import SwiftData
import UniformTypeIdentifiers

/// Builds a portable export of the entire health record.
///
/// **Relationships survive the round trip.** Every record is exported with its
/// `id`, and links are exported as those ids rather than as nested copies — so
/// a medication's `prescriberID` points at a provider in the same file, and
/// nothing is duplicated. That is also what makes a future importer possible:
/// insert every record, then resolve the ids in a second pass. Section 23 of
/// the brief asks for import to remain possible later, and this file is where
/// that promise is kept.
///
/// The export is assembled as a directory and then zipped with
/// `NSFileCoordinator`'s `.forUploading` option, which is the documented way to
/// produce a single shareable archive on iOS without a third-party library.
enum ExportService {
    struct Options: Sendable {
        var includeDocuments = true
        var includeCSVs = true
    }

    struct Result: Sendable {
        let url: URL
        let byteCount: Int
        let recordCount: Int
        let documentCount: Int
        /// Documents whose bytes were missing. Reported rather than hidden.
        let skippedDocuments: [String]
    }

    // MARK: - Entry point

    /// Writes the export and returns the archive's URL.
    ///
    /// Runs on the calling actor and is synchronous: it is driven from a
    /// `Task` in the export screen, which shows progress and handles the error.
    static func export(from context: ModelContext, options: Options = Options()) throws -> Result {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "HealthTimelineExport-\(Int(Date().timeIntervalSince1970))", directoryHint: .isDirectory)

        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        } catch {
            throw AppError.exportFailed(reason: "A temporary folder could not be created: \(error.localizedDescription)")
        }

        let archive = try buildArchive(from: context, options: options, in: root)

        // Write the JSON.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        do {
            let data = try encoder.encode(archive.payload)
            try data.write(to: root.appending(path: "health-record.json"))
        } catch {
            throw AppError.exportFailed(reason: "The health record could not be written as JSON: \(error.localizedDescription)")
        }

        // Write the CSVs.
        if options.includeCSVs {
            do {
                for (filename, contents) in CSVBuilder.files(for: archive.payload) {
                    try contents.write(
                        to: root.appending(path: filename),
                        atomically: true,
                        encoding: .utf8
                    )
                }
            } catch {
                throw AppError.exportFailed(reason: "The CSV files could not be written: \(error.localizedDescription)")
            }
        }

        try writeReadme(to: root, archive: archive, options: options)

        let zipURL = try zip(directory: root)
        let attributes = try? FileManager.default.attributesOfItem(atPath: zipURL.path)
        let size = (attributes?[.size] as? Int) ?? 0

        return Result(
            url: zipURL,
            byteCount: size,
            recordCount: archive.payload.recordCount,
            documentCount: archive.exportedDocumentCount,
            skippedDocuments: archive.skippedDocuments
        )
    }

    // MARK: - Assembly

    private struct Archive {
        let payload: ExportPayload
        let exportedDocumentCount: Int
        let skippedDocuments: [String]
    }

    private static func buildArchive(
        from context: ModelContext,
        options: Options,
        in root: URL
    ) throws -> Archive {
        func fetch<T: PersistentModel>(_ type: T.Type) -> [T] {
            (try? context.fetch(FetchDescriptor<T>())) ?? []
        }

        let documents = fetch(HealthDocument.self)
        var exportedCount = 0
        var skipped: [String] = []

        if options.includeDocuments, !documents.isEmpty {
            let folder = root.appending(path: "documents", directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

            for document in documents {
                guard let data = document.fileData else {
                    // A document record with no bytes is named in the README
                    // rather than passed over in silence.
                    skipped.append(document.displayTitle)
                    continue
                }
                do {
                    try data.write(to: folder.appending(path: document.exportFilename))
                    exportedCount += 1
                } catch {
                    skipped.append("\(document.displayTitle) (\(error.localizedDescription))")
                }
            }
        }

        let payload = ExportPayload(
            exportedAt: Date(),
            schemaVersion: "1.0.0",
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
            includesDocumentFiles: options.includeDocuments,
            profile: fetch(HealthProfile.self).first.map(ProfileDTO.init),
            doctors: fetch(Doctor.self).map(DoctorDTO.init),
            medications: fetch(Medication.self).map(MedicationDTO.init),
            appointments: fetch(Appointment.self).map(AppointmentDTO.init),
            questions: fetch(DoctorQuestion.self).map(QuestionDTO.init),
            observations: fetch(HealthObservation.self).map(ObservationDTO.init),
            labResults: fetch(LabResult.self).map(LabResultDTO.init),
            metrics: fetch(MetricEntry.self).map(MetricDTO.init),
            vaccinations: fetch(Vaccination.self).map(VaccinationDTO.init),
            procedures: fetch(MedicalProcedure.self).map(ProcedureDTO.init),
            notes: fetch(HealthNote.self).map(NoteDTO.init),
            documents: documents.map(DocumentDTO.init)
        )

        return Archive(
            payload: payload,
            exportedDocumentCount: exportedCount,
            skippedDocuments: skipped
        )
    }

    private static func writeReadme(to root: URL, archive: Archive, options: Options) throws {
        var text = """
        # Your health record

        Exported \(Formatters.dateAndTime(archive.payload.exportedAt))
        Schema version \(archive.payload.schemaVersion)

        ## What is in here

        - `health-record.json` — every record, complete, with relationships
          preserved as IDs.
        """

        if options.includeCSVs {
            text += """

        - `medications.csv`, `lab-results.csv`, `measurements.csv`,
          `appointments.csv`, `observations.csv`, `vaccinations.csv` — flat
          tables for spreadsheets. These are a convenience; the JSON is the
          complete record.
        """
        }

        if options.includeDocuments {
            text += """

        - `documents/` — your original files, named
          `<id>-<original filename>`. The `id` matches the `id` of the matching
          entry in `documents` in the JSON.
        """
        }

        text += """


        ## How relationships are stored

        Records are not nested inside one another. Each one has an `id`, and
        links are stored as the other record's id — for example a medication's
        `prescriberID` names an entry in `doctors`, and a document's
        `appointmentID` names an entry in `appointments`. Nothing is duplicated,
        and the structure can be read back in without guesswork.

        ## Totals

        - \(archive.payload.recordCount) records
        - \(archive.exportedDocumentCount) document files
        """

        if !archive.skippedDocuments.isEmpty {
            text += """


        ## Documents that could not be included

        These records exist but had no stored file, so no file was written for
        them. Their details are still in the JSON.

        """
            for name in archive.skippedDocuments {
                text += "- \(name)\n"
            }
        }

        text += """


        ## Privacy

        This export contains your complete health information in readable form.
        Nothing in it is encrypted. Store it somewhere you trust.
        """

        do {
            try text.write(to: root.appending(path: "README.md"), atomically: true, encoding: .utf8)
        } catch {
            throw AppError.exportFailed(reason: "The README could not be written: \(error.localizedDescription)")
        }
    }

    // MARK: - Zipping

    /// Zips a directory using the system's own coordinated-read behaviour.
    ///
    /// `NSFileCoordinator` with `.forUploading` hands back a zip of the
    /// directory, which is how this is done on iOS without pulling in an
    /// archive library. The copy has to happen inside the accessor block —
    /// the temporary file the system provides is removed when it returns.
    private static func zip(directory: URL) throws -> URL {
        let destination = FileManager.default.temporaryDirectory
            .appending(path: "\(directory.lastPathComponent).zip")

        try? FileManager.default.removeItem(at: destination)

        var coordinatorError: NSError?
        var copyError: Error?

        NSFileCoordinator().coordinate(
            readingItemAt: directory,
            options: [.forUploading],
            error: &coordinatorError
        ) { temporaryURL in
            do {
                try FileManager.default.copyItem(at: temporaryURL, to: destination)
            } catch {
                copyError = error
            }
        }

        if let coordinatorError {
            throw AppError.exportFailed(
                reason: "The archive could not be created: \(coordinatorError.localizedDescription)"
            )
        }
        if let copyError {
            throw AppError.exportFailed(
                reason: "The archive could not be saved: \(copyError.localizedDescription)"
            )
        }
        guard FileManager.default.fileExists(atPath: destination.path) else {
            throw AppError.exportFailed(reason: "The archive was not created.")
        }

        return destination
    }
}

// MARK: - CSV

/// Flat tables for the records that are naturally tabular.
///
/// CSV cannot express relationships, so these are explicitly a convenience for
/// spreadsheets and the JSON remains the complete record. Linked records are
/// included as readable names rather than ids, since a spreadsheet user cannot
/// resolve a UUID.
enum CSVBuilder {
    static func files(for payload: ExportPayload) -> [(String, String)] {
        let doctorNames = Dictionary(
            uniqueKeysWithValues: payload.doctors.map { ($0.id, $0.name) }
        )

        var output: [(String, String)] = []

        output.append(("medications.csv", table(
            header: ["Name", "Generic name", "Type", "Dose", "Unit", "Frequency", "Route",
                     "Start date", "End date", "Status", "Reason for taking", "Reason stopped",
                     "Side effects", "Prescriber", "Notes"],
            rows: payload.medications.map { medication in
                [
                    medication.name,
                    medication.genericName,
                    medication.kind,
                    medication.doseAmount.map { Formatters.decimal($0, fractionDigits: 3) } ?? "",
                    medication.doseUnit,
                    medication.frequencyDetail.isEmpty ? medication.frequency : medication.frequencyDetail,
                    medication.route,
                    isoDay(medication.startDate),
                    medication.endDate.map(isoDay) ?? "",
                    medication.status,
                    medication.reasonForTaking,
                    medication.reasonStopped,
                    medication.sideEffects,
                    medication.prescriberID.flatMap { doctorNames[$0] } ?? "",
                    medication.notes,
                ]
            }
        )))

        output.append(("lab-results.csv", table(
            header: ["Test", "Value", "Text value", "Unit", "Reference low", "Reference high",
                     "Reference text", "Date", "Laboratory", "Notes"],
            rows: payload.labResults.map { result in
                [
                    result.testName,
                    result.value.map { Formatters.decimal($0, fractionDigits: 4) } ?? "",
                    result.valueText,
                    result.unit,
                    result.referenceLow.map { Formatters.decimal($0, fractionDigits: 4) } ?? "",
                    result.referenceHigh.map { Formatters.decimal($0, fractionDigits: 4) } ?? "",
                    result.referenceText,
                    isoDay(result.date),
                    result.laboratory,
                    result.notes,
                ]
            }
        )))

        output.append(("measurements.csv", table(
            header: ["Metric", "Value", "Second value", "Unit", "Date and time", "Notes"],
            rows: payload.metrics.map { metric in
                [
                    metric.kind == "custom" ? metric.customName : metric.kind,
                    Formatters.decimal(metric.value, fractionDigits: 4),
                    metric.secondaryValue.map { Formatters.decimal($0, fractionDigits: 4) } ?? "",
                    metric.unit,
                    isoDateTime(metric.date),
                    metric.notes,
                ]
            }
        )))

        output.append(("appointments.csv", table(
            header: ["Date and time", "Provider", "Specialty", "Location", "Reason",
                     "Symptoms discussed", "Assessment", "Tests ordered", "Medication changes",
                     "Recommendations", "Follow-up", "Notes"],
            rows: payload.appointments.map { appointment in
                [
                    isoDateTime(appointment.date),
                    appointment.doctorID.flatMap { doctorNames[$0] } ?? "",
                    appointment.specialty,
                    appointment.location,
                    appointment.reason,
                    appointment.symptomsDiscussed,
                    appointment.assessment,
                    appointment.testsOrdered,
                    appointment.medicationChanges,
                    appointment.recommendations,
                    appointment.followUpDate.map(isoDay) ?? "",
                    appointment.notes,
                ]
            }
        )))

        output.append(("observations.csv", table(
            header: ["Type", "Description", "Date and time", "Severity", "Duration (minutes)",
                     "Location", "Possible trigger", "Notes"],
            rows: payload.observations.map { observation in
                [
                    observation.kind,
                    observation.title,
                    isoDateTime(observation.date),
                    observation.severity ?? "",
                    observation.durationMinutes.map(String.init) ?? "",
                    observation.bodyLocation,
                    observation.possibleTrigger,
                    observation.notes,
                ]
            }
        )))

        output.append(("vaccinations.csv", table(
            header: ["Vaccine", "Date", "Dose", "Provider", "Batch", "Next dose", "Notes"],
            rows: payload.vaccinations.map { vaccination in
                [
                    vaccination.name,
                    isoDay(vaccination.date),
                    vaccination.doseLabel,
                    vaccination.providerName,
                    vaccination.lotNumber,
                    vaccination.nextDoseDate.map(isoDay) ?? "",
                    vaccination.notes,
                ]
            }
        )))

        return output
    }

    private static func table(header: [String], rows: [[String]]) -> String {
        var lines = [header.map(escape).joined(separator: ",")]
        for row in rows {
            lines.append(row.map(escape).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// RFC 4180 escaping: quote any field containing a comma, quote or newline,
    /// and double the quotes inside it. Health notes contain all three.
    private static func escape(_ field: String) -> String {
        let needsQuoting = field.contains(",")
            || field.contains("\"")
            || field.contains("\n")
            || field.contains("\r")
        guard needsQuoting else { return field }
        return "\"\(field.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    private static func isoDay(_ date: Date) -> String {
        date.formatted(.iso8601.year().month().day().dateSeparator(.dash))
    }

    private static func isoDateTime(_ date: Date) -> String {
        date.formatted(.iso8601)
    }
}
