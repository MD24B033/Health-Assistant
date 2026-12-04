#if DEBUG
import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// A fictional health record for looking at the app with content in it.
///
/// **This whole file is inside `#if DEBUG`.** It is not compiled into a release
/// build, so there is no code path — not a flag, not a stale `UserDefaults`
/// key, not a mistaken call site — by which demo data can reach a shipped app.
/// The Developer Tools screen that loads it is behind the same condition.
///
/// The data is obviously invented: the person is "Sample Patient (demo data)",
/// providers are "Dr A. Example" and similar, and the clinics are named after
/// nothing real. Doses and values are plausible so the screens look right, and
/// are not medical guidance of any kind.
///
/// Dates are generated relative to today so the dashboard always has something
/// recent, something upcoming and a few years of history to scroll.
enum SampleData {
    /// Replaces everything in the store with the sample record.
    static func load(into context: ModelContext) throws {
        try PersistenceController.deleteAllData(in: context)

        let today = Date()

        // MARK: Profile

        let profile = HealthProfile(displayName: "Sample Patient (demo data)")
        profile.bloodGroup = .oPositive
        profile.dateOfBirth = today.adding(months: -12 * 38)
        profile.heightCentimetres = 172
        profile.importantInformation = """
        DEMO DATA — not a real person.

        Mild asthma, managed with an inhaler as needed. No implanted devices.
        """
        context.insert(profile)

        let penicillin = AllergyRecord(
            substance: "Penicillin",
            kind: .medication,
            reaction: "Widespread hives within an hour of the first dose",
            severity: .severe,
            notes: "Noted on file at Example Family Practice."
        )
        let peanuts = AllergyRecord(
            substance: "Peanuts",
            kind: .food,
            reaction: "Throat tightness; carries an adrenaline auto-injector",
            severity: .lifeThreatening
        )
        let pollen = AllergyRecord(
            substance: "Grass pollen",
            kind: .environmental,
            reaction: "Sneezing and itchy eyes in early summer",
            severity: .mild
        )
        for allergy in [penicillin, peanuts, pollen] {
            context.insert(allergy)
            profile.allergies.append(allergy)
        }

        let asthma = MedicalHistoryItem(
            title: "Asthma",
            kind: .condition,
            approximateDateText: "Since childhood",
            notes: "Exercise- and pollen-triggered. Rarely needs the inhaler now.",
            isOngoing: true
        )
        let appendectomy = MedicalHistoryItem(
            title: "Appendectomy",
            kind: .surgery,
            date: today.adding(months: -12 * 14),
            notes: "Laparoscopic, uncomplicated recovery."
        )
        let wisdomTeeth = MedicalHistoryItem(
            title: "Wisdom teeth removed",
            kind: .procedure,
            approximateDateText: "Around 2009"
        )
        let familyDiabetes = MedicalHistoryItem(
            title: "Type 2 diabetes",
            kind: .familyHistory,
            relation: "Father",
            notes: "Diagnosed in his fifties."
        )
        let familyHypertension = MedicalHistoryItem(
            title: "High blood pressure",
            kind: .familyHistory,
            relation: "Mother"
        )
        for item in [asthma, appendectomy, wisdomTeeth, familyDiabetes, familyHypertension] {
            context.insert(item)
            profile.historyItems.append(item)
        }

        let contact = EmergencyContact(
            name: "Sam Example",
            relationship: "Partner",
            phone: "+1 555 0100",
            email: "sam@example.invalid",
            isPrimary: true
        )
        let secondContact = EmergencyContact(
            name: "Alex Example",
            relationship: "Sibling",
            phone: "+1 555 0101"
        )
        for item in [contact, secondContact] {
            context.insert(item)
            profile.emergencyContacts.append(item)
        }

        // MARK: Providers

        let familyDoctor = Doctor(
            name: "Dr A. Example",
            specialty: "Family medicine",
            organization: "Example Family Practice",
            phone: "+1 555 0110",
            email: "reception@example.invalid",
            address: "1 Sample Street",
            notes: "Books routine appointments three weeks out.",
            isPrimary: true
        )
        let cardiologist = Doctor(
            name: "Dr B. Placeholder",
            specialty: "Cardiology",
            organization: "Fictional Heart Centre",
            phone: "+1 555 0120"
        )
        let dermatologist = Doctor(
            name: "Dr C. Specimen",
            specialty: "Dermatology",
            organization: "Invented Skin Clinic"
        )
        for doctor in [familyDoctor, cardiologist, dermatologist] {
            context.insert(doctor)
        }

        // MARK: Appointments

        let annualCheckup = Appointment(
            date: today.adding(days: -19),
            specialty: "Family medicine",
            location: "Example Family Practice",
            reason: "Annual check-up",
            symptomsDiscussed: "Occasional afternoon tiredness. Nothing else of note.",
            assessment: "Generally well. Blood pressure slightly above target, worth watching.",
            testsOrdered: "Full blood count, HbA1c, lipid panel, vitamin D",
            medicationChanges: "Started vitamin D. Continue inhaler as needed.",
            recommendations: "Recheck blood pressure at home twice a week. Review in six months.",
            notes: "Discussed family history of type 2 diabetes.",
            followUpDate: today.adding(months: 6),
            doctor: familyDoctor
        )

        let cardiologyVisit = Appointment(
            date: today.adding(days: -34),
            specialty: "Cardiology",
            location: "Fictional Heart Centre",
            reason: "Referral for palpitations",
            symptomsDiscussed: "Brief fluttering after coffee, a few times a month, no dizziness.",
            assessment: "Benign ectopic beats. No structural concern on examination.",
            testsOrdered: "ECG — normal sinus rhythm",
            recommendations: "Reduce caffeine. No treatment needed. Return only if symptoms change.",
            doctor: cardiologist
        )

        let dermatologyVisit = Appointment(
            date: today.adding(months: -9),
            specialty: "Dermatology",
            location: "Invented Skin Clinic",
            reason: "Mole check",
            assessment: "All lesions benign on examination.",
            recommendations: "Annual check. Sunscreen daily.",
            doctor: dermatologist
        )

        let upcomingVisit = Appointment(
            date: today.adding(days: 8).startOfDay.addingTimeInterval(10 * 3600),
            specialty: "Cardiology",
            location: "Fictional Heart Centre",
            reason: "Blood pressure review",
            doctor: cardiologist
        )

        for appointment in [annualCheckup, cardiologyVisit, dermatologyVisit, upcomingVisit] {
            context.insert(appointment)
        }

        // MARK: Medications and supplements

        let vitaminD = Medication(
            name: "Vitamin D3",
            kind: .supplement,
            doseAmount: 2000,
            doseUnit: "IU",
            frequency: .onceDaily,
            route: .oral,
            startDate: today.adding(days: -19),
            status: .current,
            reasonForTaking: "Low vitamin D on blood test",
            effectivenessNotes: "No obvious change yet — too early to say.",
            prescriber: familyDoctor
        )
        vitaminD.startedAtAppointment = annualCheckup

        let magnesium = Medication(
            name: "Magnesium glycinate",
            kind: .supplement,
            doseAmount: 200,
            doseUnit: "mg",
            frequency: .onceDaily,
            route: .oral,
            startDate: today.adding(months: -5),
            status: .current,
            reasonForTaking: "Trying it for sleep quality",
            effectivenessNotes: "Falling asleep seems easier. Hard to be sure."
        )

        let inhaler = Medication(
            name: "Salbutamol inhaler",
            genericName: "albuterol",
            kind: .medication,
            doseAmount: 100,
            doseUnit: "mcg",
            frequency: .asNeeded,
            frequencyDetail: "Two puffs when wheezy",
            route: .inhaled,
            startDate: today.adding(months: -12 * 6),
            status: .current,
            reasonForTaking: "Asthma, as needed",
            notes: "Used maybe four or five times a year now.",
            pharmacy: "Example Pharmacy",
            prescriber: familyDoctor
        )
        inhaler.frequency = .custom

        let antibiotic = Medication(
            name: "Doxycycline",
            kind: .medication,
            doseAmount: 100,
            doseUnit: "mg",
            frequency: .twiceDaily,
            route: .oral,
            startDate: today.adding(months: -11),
            status: .stopped,
            reasonForTaking: "Chest infection",
            reasonStopped: "Ten-day course finished",
            sideEffects: "Mild nausea if taken without food",
            effectivenessNotes: "Cough cleared within a week.",
            prescriber: familyDoctor
        )
        antibiotic.endDate = today.adding(months: -11).adding(days: 10)

        let oldSupplement = Medication(
            name: "Fish oil",
            kind: .supplement,
            doseAmount: 1000,
            doseUnit: "mg",
            frequency: .onceDaily,
            route: .oral,
            startDate: today.adding(months: -12 * 3),
            status: .discontinued,
            reasonForTaking: "General health",
            reasonStopped: "Did not notice any benefit and disliked the aftertaste"
        )
        oldSupplement.endDate = today.adding(months: -12 * 2 - 4)

        let pausedMedication = Medication(
            name: "Cetirizine",
            genericName: "cetirizine hydrochloride",
            kind: .medication,
            doseAmount: 10,
            doseUnit: "mg",
            frequency: .onceDaily,
            route: .oral,
            startDate: today.adding(months: -4),
            status: .paused,
            reasonForTaking: "Hay fever",
            reasonStopped: "Pollen season over — will restart next spring",
            prescriber: familyDoctor
        )

        for medication in [vitaminD, magnesium, inhaler, antibiotic, oldSupplement, pausedMedication] {
            context.insert(medication)
        }

        // MARK: Lab results
        //
        // Three HbA1c values across three years, so the trend chart has a real
        // series to draw.

        let labs: [(String, Double, String, Double?, Double?, Date, String)] = [
            ("HbA1c", 5.4, "%", 4.0, 5.6, today.adding(months: -12 * 2 - 1), "Example Diagnostics"),
            ("HbA1c", 5.6, "%", 4.0, 5.6, today.adding(months: -12 - 1), "Example Diagnostics"),
            ("HbA1c", 5.8, "%", 4.0, 5.6, today.adding(days: -17), "Example Diagnostics"),
            ("Vitamin D", 38, "nmol/L", 50, 125, today.adding(days: -17), "Example Diagnostics"),
            ("Total cholesterol", 4.9, "mmol/L", nil, 5.0, today.adding(days: -17), "Example Diagnostics"),
            ("HDL cholesterol", 1.4, "mmol/L", 1.0, nil, today.adding(days: -17), "Example Diagnostics"),
            ("Haemoglobin", 14.2, "g/dL", 13.0, 17.0, today.adding(days: -17), "Example Diagnostics"),
            ("Haemoglobin", 13.9, "g/dL", 13.0, 17.0, today.adding(months: -12 - 1), "Example Diagnostics"),
            ("TSH", 2.1, "mIU/L", 0.4, 4.0, today.adding(months: -12 - 1), "Example Diagnostics"),
        ]

        var vitaminDResult: LabResult?

        for (name, value, unit, low, high, date, lab) in labs {
            let result = LabResult(
                testName: name,
                value: value,
                unit: unit,
                referenceLow: low,
                referenceHigh: high,
                date: date,
                laboratory: lab
            )
            if date == today.adding(days: -17) {
                result.appointment = annualCheckup
            }
            if name == "Vitamin D" {
                result.notes = "Dr Example suggested a supplement based on this."
                vitaminDResult = result
            }
            if name == "HbA1c", date == today.adding(days: -17) {
                result.notes = "Up a little again. Worth keeping an eye on given family history."
            }
            context.insert(result)
        }

        let negativeResult = LabResult(
            testName: "Strep A swab",
            valueText: "Negative",
            date: today.adding(months: -11),
            laboratory: "Example Family Practice"
        )
        context.insert(negativeResult)

        // MARK: Measurements

        // Weight, roughly weekly for six months, with a gentle drift so the
        // chart is not a straight line.
        for week in 0..<26 {
            let entry = MetricEntry(
                kind: .weight,
                value: 74.6 - Double(week) * 0.08 + Double((week * 7) % 5) * 0.12,
                unit: "kg",
                date: today.adding(days: -week * 7).startOfDay.addingTimeInterval(7 * 3600)
            )
            context.insert(entry)
        }

        // Blood pressure, twice a week for ten weeks, as asked for at the
        // check-up.
        for index in 0..<20 {
            let entry = MetricEntry(
                kind: .bloodPressure,
                value: 128 + Double((index * 3) % 7) - 3,
                secondaryValue: 82 + Double((index * 2) % 5) - 2,
                unit: "mmHg",
                date: today.adding(days: -index * 4).startOfDay.addingTimeInterval(8 * 3600)
            )
            if index == 0 { entry.notes = "After sitting quietly for five minutes." }
            context.insert(entry)
        }

        for index in 0..<14 {
            let entry = MetricEntry(
                kind: .sleep,
                value: 6.4 + Double((index * 5) % 4) * 0.4,
                unit: "h",
                date: today.adding(days: -index).startOfDay.addingTimeInterval(7 * 3600)
            )
            context.insert(entry)
        }

        let peakFlow = MetricEntry(
            kind: .custom,
            customName: "Peak flow",
            value: 540,
            unit: "L/min",
            date: today.adding(days: -3),
            notes: "Measured at home. Normal for me."
        )
        context.insert(peakFlow)

        // MARK: Observations

        let headache = HealthObservation(
            kind: .symptom,
            title: "Headache",
            date: today.adding(days: -2).startOfDay.addingTimeInterval(15 * 3600),
            severity: .moderate,
            durationMinutes: 180,
            bodyLocation: "Behind both eyes",
            possibleTrigger: "Long screen day, not much water",
            notes: "Eased after paracetamol and a walk."
        )

        let tiredness = HealthObservation(
            kind: .observation,
            title: "Afternoon tiredness",
            date: today.adding(days: -22),
            severity: .mild,
            notes: "Happening most weekdays around three. Mentioned it at the check-up."
        )
        tiredness.discussedAt = annualCheckup

        let palpitations = HealthObservation(
            kind: .symptom,
            title: "Heart fluttering",
            date: today.adding(days: -40),
            severity: .mild,
            durationMinutes: 2,
            bodyLocation: "Chest",
            possibleTrigger: "Second coffee of the day",
            notes: "Brief, no dizziness. The reason for the cardiology referral."
        )
        palpitations.discussedAt = cardiologyVisit

        let nausea = HealthObservation(
            kind: .symptom,
            title: "Nausea after tablets",
            date: today.adding(months: -11).adding(days: 2),
            severity: .mild,
            durationMinutes: 45,
            possibleTrigger: "Taking the antibiotic on an empty stomach",
            notes: "Stopped once I took them with food."
        )
        nausea.relatedMedication = antibiotic

        let rash = HealthObservation(
            kind: .symptom,
            title: "Itchy patch on forearm",
            date: today.adding(months: -9).adding(days: -4),
            severity: .mild,
            bodyLocation: "Left forearm",
            notes: "Photographed before the dermatology appointment."
        )

        for observation in [headache, tiredness, palpitations, nausea, rash] {
            context.insert(observation)
        }

        // MARK: Vaccinations

        let fluShot = Vaccination(
            name: "Influenza",
            date: today.adding(months: -10),
            doseLabel: "Annual",
            providerName: "Example Pharmacy",
            lotNumber: "DEMO-1234",
            nextDoseDate: today.adding(months: 2),
            notes: "Sore arm for a day."
        )
        let tetanus = Vaccination(
            name: "Tetanus and diphtheria",
            date: today.adding(months: -12 * 4),
            doseLabel: "Booster",
            providerName: "Example Family Practice"
        )
        let hepB1 = Vaccination(
            name: "Hepatitis B",
            date: today.adding(months: -12 * 8),
            doseLabel: "Dose 1",
            providerName: "Example Travel Clinic"
        )
        let hepB2 = Vaccination(
            name: "Hepatitis B",
            date: today.adding(months: -12 * 8).adding(days: 30),
            doseLabel: "Dose 2",
            providerName: "Example Travel Clinic"
        )
        let hepB3 = Vaccination(
            name: "Hepatitis B",
            date: today.adding(months: -12 * 8).adding(days: 180),
            doseLabel: "Dose 3",
            providerName: "Example Travel Clinic",
            notes: "Course complete."
        )
        for vaccination in [fluShot, tetanus, hepB1, hepB2, hepB3] {
            context.insert(vaccination)
        }

        // MARK: Procedures

        let colonoscopy = MedicalProcedure(
            kind: .procedure,
            name: "Screening colonoscopy",
            date: today.adding(months: -12 * 2 - 3),
            hospital: "Fictional General Hospital",
            reason: "Family history of bowel cancer",
            findings: "Two small benign polyps removed.",
            outcome: "Uneventful. Discharged the same day.",
            followUp: "Repeat in five years.",
            followUpDate: today.adding(months: 12 * 2 + 9),
            doctor: familyDoctor
        )

        let hospitalStay = MedicalProcedure(
            kind: .hospitalization,
            name: "Appendicitis",
            date: today.adding(months: -12 * 14),
            endDate: today.adding(months: -12 * 14).adding(days: 3),
            hospital: "Fictional General Hospital",
            reason: "Acute abdominal pain",
            findings: "Acute appendicitis confirmed on imaging.",
            outcome: "Laparoscopic appendectomy. Recovered well.",
            followUp: "Wound check at two weeks — all normal.",
            notes: "Three nights in hospital."
        )

        for procedure in [colonoscopy, hospitalStay] {
            context.insert(procedure)
        }

        // MARK: Notes

        let journalNote = HealthNote(
            date: today.adding(days: -5),
            title: "Sleep is better on the weeks I walk",
            body: """
            Noticed over the last month: on weeks with four or more evening walks, I fall asleep faster and wake up less. Worth keeping up.
            """,
            tags: ["sleep", "exercise"],
            showsInTimeline: true
        )

        let doctorNote = HealthNote(
            date: today.adding(days: -16),
            title: "After the check-up",
            body: """
            Things to remember from the appointment: home blood pressure twice a week, vitamin D daily, review in six months. HbA1c has gone up three years running — not in the diabetic range but Dr Example wants it watched.
            """,
            tags: ["appointment", "bloodpressure"],
            showsInTimeline: true,
            appointment: annualCheckup
        )

        let privateNote = HealthNote(
            date: today.adding(days: -1),
            title: "Pharmacy reminder",
            body: "Inhaler expires next month — order a replacement.",
            tags: ["admin"],
            showsInTimeline: false
        )

        let medicationNote = HealthNote(
            date: today.adding(days: -10),
            title: "Vitamin D — taking it with breakfast",
            body: "Easier to remember with food, and no stomach upset this way.",
            tags: ["supplements"],
            showsInTimeline: true,
            medication: vitaminD
        )

        for note in [journalNote, doctorNote, privateNote, medicationNote] {
            context.insert(note)
        }

        // MARK: Questions

        let openQuestion1 = DoctorQuestion(
            text: "Is the HbA1c trend something to act on now, or just keep watching?",
            doctor: familyDoctor
        )
        let openQuestion2 = DoctorQuestion(
            text: "How long should I stay on vitamin D before retesting?",
            doctor: familyDoctor
        )
        let openQuestion3 = DoctorQuestion(
            text: "Should I be measuring blood pressure at a particular time of day?",
            doctor: cardiologist,
            askedAt: upcomingVisit
        )
        let answeredQuestion = DoctorQuestion(
            text: "Are the palpitations anything to worry about?",
            doctor: cardiologist,
            askedAt: cardiologyVisit
        )
        answeredQuestion.markAnswered(
            "No — benign ectopic beats. Cut back on caffeine and only come back if they change."
        )
        let archivedQuestion = DoctorQuestion(
            text: "Do I need a different inhaler?",
            doctor: familyDoctor
        )
        archivedQuestion.status = .archived

        for question in [openQuestion1, openQuestion2, openQuestion3, answeredQuestion, archivedQuestion] {
            context.insert(question)
        }

        // MARK: Documents
        //
        // Generated as small, real files so previews, thumbnails, sharing and
        // export all exercise genuine data rather than empty records.

        let labReportText = """
        EXAMPLE DIAGNOSTICS — DEMO REPORT
        This is sample data generated for development. Not a real report.

        Patient: Sample Patient (demo)
        Collected: \(Formatters.mediumDate(today.adding(days: -17)))

        HbA1c                 5.8 %      (4.0 – 5.6)
        Vitamin D            38 nmol/L   (50 – 125)
        Total cholesterol     4.9 mmol/L (< 5.0)
        HDL cholesterol       1.4 mmol/L (> 1.0)
        Haemoglobin          14.2 g/dL   (13.0 – 17.0)
        """

        let labDocument = makeTextDocument(
            title: "Blood test results",
            category: .labReport,
            date: today.adding(days: -17),
            filename: "example-blood-results.txt",
            contents: labReportText
        )
        labDocument.appointment = annualCheckup
        labDocument.notes = "Full panel from the annual check-up."
        context.insert(labDocument)

        if let vitaminDResult {
            let vitaminDReport = makeTextDocument(
                title: "Vitamin D result",
                category: .labReport,
                date: today.adding(days: -17),
                filename: "example-vitamin-d.txt",
                contents: "EXAMPLE DIAGNOSTICS — DEMO\nVitamin D: 38 nmol/L (reference 50 – 125)"
            )
            vitaminDReport.labResult = vitaminDResult
            context.insert(vitaminDReport)
        }

        let prescription = makeTextDocument(
            title: "Vitamin D recommendation",
            category: .prescription,
            date: today.adding(days: -19),
            filename: "example-prescription.txt",
            contents: "EXAMPLE FAMILY PRACTICE — DEMO\nVitamin D3 2000 IU once daily.\nDr A. Example"
        )
        prescription.medication = vitaminD
        context.insert(prescription)

        let certificate = makeTextDocument(
            title: "Influenza vaccination certificate",
            category: .vaccinationCertificate,
            date: today.adding(months: -10),
            filename: "example-flu-certificate.txt",
            contents: "EXAMPLE PHARMACY — DEMO CERTIFICATE\nInfluenza vaccine administered \(Formatters.mediumDate(today.adding(months: -10)))\nLot DEMO-1234"
        )
        certificate.vaccination = fluShot
        context.insert(certificate)

        let discharge = makeTextDocument(
            title: "Discharge summary",
            category: .dischargeSummary,
            date: today.adding(months: -12 * 14).adding(days: 3),
            filename: "example-discharge.txt",
            contents: "FICTIONAL GENERAL HOSPITAL — DEMO\nLaparoscopic appendectomy. Discharged day 3. Wound check at two weeks."
        )
        discharge.procedure = hospitalStay
        context.insert(discharge)

        let letter = makeTextDocument(
            title: "Cardiology letter",
            category: .doctorLetter,
            date: today.adding(days: -30),
            filename: "example-cardiology-letter.txt",
            contents: "FICTIONAL HEART CENTRE — DEMO\nBenign ectopic beats. No treatment indicated. Reduce caffeine."
        )
        letter.appointment = cardiologyVisit
        letter.doctor = cardiologist
        context.insert(letter)

        // One deliberately unlinked document, so the vault's "Not linked yet"
        // section and its timeline row both have something in them.
        let insurance = makeTextDocument(
            title: "Insurance card",
            category: .insurance,
            date: today.adding(months: -7),
            filename: "example-insurance.txt",
            contents: "DEMO INSURANCE — Policy SAMPLE-0000. Not a real policy."
        )
        context.insert(insurance)

        try PersistenceController.save(context)
    }

    /// Builds a document with real bytes, so previews and export are exercised.
    private static func makeTextDocument(
        title: String,
        category: DocumentCategory,
        date: Date,
        filename: String,
        contents: String
    ) -> HealthDocument {
        let data = Data(contents.utf8)
        return HealthDocument(
            title: title,
            category: category,
            documentDate: date,
            filename: filename,
            typeIdentifier: UTType.plainText.identifier,
            byteCount: data.count,
            fileData: data
        )
    }
}

// MARK: - Developer tools

/// Debug-only tools, including loading the sample record.
///
/// Compiled out of release builds along with `SampleData`.
struct DeveloperToolsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors
    @Environment(AppLockService.self) private var appLock

    @State private var isWorking = false
    @State private var message: String?
    @State private var isConfirmingLoad = false

    var body: some View {
        List {
            Section {
                if let message {
                    Label(message, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.subheadline)
                }

                Button {
                    isConfirmingLoad = true
                } label: {
                    HStack {
                        if isWorking {
                            ProgressView().controlSize(.small)
                        }
                        Text("Load Sample Health Record")
                    }
                }
                .disabled(isWorking)

                Button("Delete All Data", role: .destructive) {
                    let succeeded = errors.perform {
                        try PersistenceController.deleteAllData(in: modelContext)
                    }
                    if succeeded {
                        PersistenceController.profile(in: modelContext)
                        message = "Store emptied."
                    }
                }
                .disabled(isWorking)
            } header: {
                Text("Sample data")
            } footer: {
                Text("Loading the sample record replaces everything currently in the store. The data is obviously fictional: the patient is \"Sample Patient (demo data)\" and every provider and clinic is invented. This screen and the sample data are both inside #if DEBUG and are not present in a release build.")
            }

            Section {
                LabeledContent("Records") {
                    Text("\(PersistenceController.recordCount(in: modelContext))")
                }
                LabeledContent("Store") {
                    Text(PersistenceController.storeURL.lastPathComponent)
                        .font(.caption)
                }
                LabeledContent("App Lock available") {
                    Text(appLock.isAvailable ? appLock.availableAuthentication.displayName : "No")
                }
            } header: {
                Text("State")
            }
        }
        .navigationTitle("Developer Tools")
        .confirmationDialog(
            "Replace everything with the sample record?",
            isPresented: $isConfirmingLoad,
            titleVisibility: .visible
        ) {
            Button("Load Sample Record", role: .destructive) { load() }
        } message: {
            Text("Everything currently stored will be deleted first.")
        }
    }

    private func load() {
        isWorking = true
        message = nil

        let succeeded = errors.perform {
            try SampleData.load(into: modelContext)
        }

        isWorking = false
        if succeeded {
            message = "Sample record loaded."
        }
    }
}
#endif
