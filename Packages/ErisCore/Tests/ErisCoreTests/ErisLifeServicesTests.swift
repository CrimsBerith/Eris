import XCTest
import CryptoKit
@testable import ErisCore

final class ErisLifeServicesTests: XCTestCase {
    
    // MARK: - 1. Home Pantry & Meal Suggestions (Pillar 4)
    func testHomePantryService() {
        let service = ErisHomePantryService.shared
        let depleted = service.getDepletedItems()
        XCTAssertFalse(depleted.isEmpty, "Default depleted pantry items should exist")
        
        let meal = service.suggestMealFromPantry()
        XCTAssertFalse(meal.isEmpty, "Pantry should suggest a meal based on available ingredients")
    }
    
    // MARK: - 2. Finance & Subscriptions (Pillar 5)
    func testFinanceSubscriptionEngine() {
        let engine = ErisFinanceSubscriptionEngine.shared
        let subscriptions = engine.getSubscriptions()
        XCTAssertFalse(subscriptions.isEmpty, "Active subscriptions should be populated")
        
        let bills = engine.getBills()
        XCTAssertFalse(bills.isEmpty, "Bills should be populated")
        
        let totalCost = engine.totalMonthlyRecurringCost()
        XCTAssertGreaterThan(totalCost, 0)
        
        let unused = engine.unusedSubscriptions()
        XCTAssertFalse(unused.isEmpty, "Unused subscriptions should be detected")
    }
    
    // MARK: - 3. Vault & Document Expirations (Pillar 8)
    private let testSealer = ErisSymmetricSealer(key: SymmetricKey(size: .bits256))

    private func tempVaultURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("eris-vault-\(UUID().uuidString)")
            .appendingPathComponent("vault.json")
    }

    func testVaultStartsEmptyAndPersistsDocuments() {
        let url = tempVaultURL()
        let service = ErisVaultDocumentService(fileURL: url, sealer: testSealer)
        XCTAssertTrue(service.getDocuments().isEmpty, "Kasa örnek belgeyle başlamamalı")

        let doc = VaultDocumentRecord(
            title: "Pasaport",
            category: .passportId,
            expirationDate: Calendar.current.date(byAdding: .month, value: 2, to: Date())
        )
        service.addDocument(doc)
        XCTAssertEqual(service.getExpiringDocuments(withinDays: 180).map(\.id), [doc.id])

        let reloaded = ErisVaultDocumentService(fileURL: url, sealer: testSealer)
        XCTAssertEqual(reloaded.getDocuments().map(\.id), [doc.id], "Belge yeniden açılışta geri gelmeli")

        reloaded.deleteDocument(id: doc.id)
        XCTAssertTrue(ErisVaultDocumentService(fileURL: url, sealer: testSealer).getDocuments().isEmpty)
    }

    func testVaultFileIsEncryptedOnDisk() throws {
        let url = tempVaultURL()
        let service = ErisVaultDocumentService(fileURL: url, sealer: testSealer)
        service.addDocument(VaultDocumentRecord(title: "Gizli Sözleşme", category: .contract, documentNumber: "AB-998877"))
        let raw = try Data(contentsOf: url)
        XCTAssertNil(raw.range(of: Data("AB-998877".utf8)), "Belge numarası diskte düz metin olarak durmamalı")
        XCTAssertNil(raw.range(of: Data("Gizli".utf8)))

        let otherKey = ErisVaultDocumentService(fileURL: url, sealer: ErisSymmetricSealer(key: SymmetricKey(size: .bits256)))
        XCTAssertTrue(otherKey.getDocuments().isEmpty, "Başka anahtarla açılamamalı")
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path), "Açılamayan dosya silinmeden kenara alınmalı")
        let siblings = try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
        XCTAssertTrue(siblings.contains(where: { $0.contains("unreadable") }))
    }

    func testVaultDocumentUpdate() {
        let url = tempVaultURL()
        let service = ErisVaultDocumentService(fileURL: url, sealer: testSealer)
        var doc = VaultDocumentRecord(title: "Kira Sözleşmesi", category: .contract)
        service.addDocument(doc)

        doc.title = "Güncellenmiş Kira Sözleşmesi"
        doc.notes = "Notlar kullanıcı tarafından güncellendi."
        service.updateDocument(doc)

        let fetched = ErisVaultDocumentService(fileURL: url, sealer: testSealer).getDocuments().first(where: { $0.id == doc.id })
        XCTAssertEqual(fetched?.title, "Güncellenmiş Kira Sözleşmesi")
        XCTAssertEqual(fetched?.notes, "Notlar kullanıcı tarafından güncellendi.")
    }

    // MARK: - 4. Relationship CRM & Birthdays (Pillar 7)
    func testRelationshipCRMService() {
        let service = ErisRelationshipCRMService.shared
        let overdue = service.getOverdueFollowUps()
        XCTAssertFalse(overdue.isEmpty, "Overdue follow-up contacts should be flagged")
        
        let upcomingBirthdays = service.getApproachingBirthdays()
        XCTAssertFalse(upcomingBirthdays.isEmpty, "Upcoming birthdays should be tracked")
    }
    
    // MARK: - 5. Mobility, Vehicle & Travel Logistics (Pillar 6)
    func testMobilityLogisticsService() {
        let service = ErisMobilityLogisticsService.shared
        let vehicleHealth = service.getVehicleStatus()
        XCTAssertFalse(vehicleHealth.modelName.isEmpty)
        XCTAssertGreaterThan(vehicleHealth.currentKilometers, 0)
        
        let trip = service.getNextUpcomingTrip()
        XCTAssertNotNil(trip, "Upcoming travel itinerary should be tracked")
    }
    
    // MARK: - 6. Health & Wellness (Pillar 6)
    func testHealthWellnessService() {
        let service = ErisHealthWellnessService.shared
        let meds = service.getMedications()
        XCTAssertFalse(meds.isEmpty, "Daily vitamin/med schedule should be configured")
        
        let waterTarget = service.waterStatus.dailyTargetMl
        XCTAssertGreaterThan(waterTarget, 0)
    }
    
    // MARK: - 7. Habits & Vision Goals (Pillar 7)
    func testHabitsGoalsService() {
        let service = ErisHabitsGoalsService.shared
        let habits = service.getHabits()
        XCTAssertFalse(habits.isEmpty, "Habits should be tracked with streaks")
        
        for habit in habits {
            XCTAssertGreaterThanOrEqual(habit.currentStreakDays, 0)
        }
        
        let goals = service.getGoals()
        XCTAssertFalse(goals.isEmpty, "Vision goals should be broken into micro-tasks")
    }
    
    // MARK: - 8. Life Automation Reports (Evening & Weekly)
    func testLifeAutomationEngineReports() {
        let automation = ErisLifeAutomationEngine.shared
        
        let eveningReport = automation.runDailyEveningAutomation()
        XCTAssertEqual(eveningReport.cadence, .dailyEvening)
        XCTAssertFalse(eveningReport.summary.isEmpty)
        
        let weeklyReport = automation.runWeeklyAutomation()
        XCTAssertEqual(weeklyReport.cadence, .weekly)
        XCTAssertFalse(weeklyReport.actionItems.isEmpty)
    }
}
