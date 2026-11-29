import Foundation

/// Whether this run of 逐日 may touch Calendar and Reminders. They are one store per Mac user, shared by every copy of
/// the app: a Debug run on a test or demo store, a screenshot run or a UI test would otherwise read and write the
/// person's real calendars and lists (its items mirrored to their phone). So on the Mac, a test run touches neither.
/// In the iOS Simulator the store is the simulator's own, so tests there may use it.
enum EventKitGate {
    static func allowed(environment: [String: String], simulator: Bool) -> Bool {
        if simulator { return true }
        return environment["ASMO_TEST_STORE"] == nil && environment["ASMO_UI_TEST"] == nil
    }

    static var current: Bool {
        #if targetEnvironment(simulator)
        let simulator = true
        #else
        let simulator = false
        #endif
        return allowed(environment: ProcessInfo.processInfo.environment, simulator: simulator)
    }
}
