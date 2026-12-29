//
//  MoodGardenStatsTests.swift
//  DailyMoodTrackerTests
//
//  Unit tests for Task 04: Mood Garden Personal Statistics & Streak Consistency
//

import Foundation
import SwiftUI
import XCTest
@testable import DailyMoodTracker

final class MoodGardenStatsTests: XCTestCase {
    static var passed = 0
    static var failed = 0

    static func check(_ condition: Bool, _ name: String) {
        XCTAssertTrue(condition, name)
        if condition {
            passed += 1
            print("✅ PASS: \(name)")
        } else {
            failed += 1
            print("❌ FAIL: \(name)")
        }
    }

    func testAll() {
        Self.passed = 0
        Self.failed = 0
        Self.testFirstTimeUser()
        Self.testEstablishedUser()
        Self.testInterruptedStreakUser()
        Self.testYesterdayOnlyPreservesActiveStreak()
        Self.testNoEmotionalStateBiasInMilestones()

        print("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
        print("Mood Garden Stats Summary: \(Self.passed) passed, \(Self.failed) failed")
        XCTAssertEqual(Self.failed, 0)
    }

    // 1. First-time user (0 entries)
    static func testFirstTimeUser() {
        let manager = DataManager()
        manager.entries = []
        let milestones = manager.personalMilestones()

        check(manager.totalLifetimeCheckIns == 0, "First-time user totalLifetimeCheckIns == 0")
        check(manager.currentStreak == 0, "First-time user currentStreak == 0")
        check(manager.longestStreak == 0, "First-time user longestStreak == 0")
        check(manager.totalDaysLogged == 0, "First-time user totalDaysLogged == 0")
        check(milestones.allSatisfy { !$0.unlocked }, "First-time user has all milestones locked")
    }

    // 2. Established user (active 3-day streak, 4 total check-ins across 3 days)
    static func testEstablishedUser() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let day1 = cal.date(byAdding: .day, value: -1, to: today)!
        let day2 = cal.date(byAdding: .day, value: -2, to: today)!

        let manager = DataManager()
        manager.entries = [
            MoodEntry(date: today.addingTimeInterval(3600), mood: .happy, tags: [.exercise], photoFileName: "p1.jpg"),
            MoodEntry(date: today.addingTimeInterval(7200), mood: .neutral),
            MoodEntry(date: day1.addingTimeInterval(3600), mood: .sad),
            MoodEntry(date: day2.addingTimeInterval(3600), mood: .angry)
        ]

        let milestones = manager.personalMilestones()
        let unlockedIds = Set(milestones.filter(\.unlocked).map(\.id))

        check(manager.totalLifetimeCheckIns == 4, "Established user totalLifetimeCheckIns == 4")
        check(manager.currentStreak == 3, "Established user currentStreak == 3")
        check(manager.longestStreak == 3, "Established user longestStreak == 3")
        check(manager.totalDaysLogged == 3, "Established user totalDaysLogged == 3")
        check(unlockedIds.contains("first_log"), "First Log unlocked")
        check(unlockedIds.contains("streak_3"), "3-Day Streak unlocked")
        check(unlockedIds.contains("memory_snap"), "Memory Snap unlocked")
        check(unlockedIds.contains("tag_explorer"), "Tag Explorer unlocked")
        check(!unlockedIds.contains("voice_note"), "Voice Note remains locked without audio")
    }

    // 3. User with interrupted streak (5-day streak 15 days ago, 0 entries today/yesterday)
    static func testInterruptedStreakUser() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let manager = DataManager()
        manager.entries = (15...19).map { offset in
            let d = cal.date(byAdding: .day, value: -offset, to: today)!
            return MoodEntry(date: d.addingTimeInterval(3600), mood: .neutral)
        }

        let milestones = manager.personalMilestones()
        let streak3 = milestones.first { $0.id == "streak_3" }
        let streak7 = milestones.first { $0.id == "streak_7" }

        check(manager.currentStreak == 0, "Interrupted streak currentStreak == 0")
        check(manager.longestStreak == 5, "Interrupted streak preserves longestStreak == 5")
        check(manager.totalDaysLogged == 5, "Interrupted streak totalDaysLogged == 5")
        check(streak3?.unlocked == true, "3-Day Streak remains unlocked after interruption")
        check(streak7?.unlocked == false, "7-Day Streak remains locked")
    }

    // 3b. User with active streak ending yesterday (has not checked in today yet)
    static func testYesterdayOnlyPreservesActiveStreak() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let manager = DataManager()
        manager.entries = (1...30).map { offset in
            let d = cal.date(byAdding: .day, value: -offset, to: today)!
            return MoodEntry(date: d.addingTimeInterval(3600), mood: .happy)
        }
        check(manager.currentStreak == 30, "Yesterday-ending 30-day streak is preserved before today check-in")
        check(manager.longestStreak == 30, "Longest streak is 30")
        check(manager.totalDaysLogged == 30, "Total days logged is 30")
    }

    // 4. Milestones reward consistency, never specific emotional states
    static func testNoEmotionalStateBiasInMilestones() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let manager = DataManager()
        manager.entries = (0..<3).map { offset in
            let d = cal.date(byAdding: .day, value: -offset, to: today)!
            return MoodEntry(date: d.addingTimeInterval(3600), mood: .sad)
        }
        let milestones = manager.personalMilestones()
        check(milestones.first { $0.id == "first_log" }?.unlocked == true, "Sad entries unlock First Log")
        check(milestones.first { $0.id == "streak_3" }?.unlocked == true, "Sad entries unlock 3-Day Streak")
    }
}
