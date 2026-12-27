import XCTest
@testable import PasscodeCore

final class StandaloneKeychainTests: XCTestCase {
    private let appGroup = "group.org.example.client"
    private let privateGroup = "TEAM.org.example.client"

    func testStandaloneResolvesPrivateGroupOnce() throws {
        let environment = PasscodeEnvironment()
        var calls = 0
        try environment.configure(PasscodeConfiguration(appGroupIdentifier: self.appGroup, processRole: .mainApp, usePrivateKeychain: true), privateAccessGroup: {
            calls += 1
            return self.privateGroup
        })
        XCTAssertEqual(try environment.sharedAccessGroup(), self.privateGroup)
        XCTAssertEqual(try environment.privateAccessGroup(), self.privateGroup)
        XCTAssertEqual(calls, 1)
    }

    func testNoFallbackToSharedGroupOnKeychainFailure() throws {
        let environment = PasscodeEnvironment()
        try environment.configure(PasscodeConfiguration(appGroupIdentifier: self.appGroup, processRole: .mainApp, usePrivateKeychain: true), privateAccessGroup: { nil })
        XCTAssertThrowsError(try environment.sharedAccessGroup())
    }

    func testNormalBuildAndExtensionRetainTheirGroups() throws {
        let environment = PasscodeEnvironment()
        try environment.configure(PasscodeConfiguration(appGroupIdentifier: self.appGroup, processRole: .mainApp), privateAccessGroup: { self.privateGroup })
        XCTAssertEqual(try environment.sharedAccessGroup(), self.appGroup)
        XCTAssertEqual(try environment.privateAccessGroup(), self.privateGroup)

        let other = PasscodeEnvironment()
        XCTAssertThrowsError(try other.configure(PasscodeConfiguration(appGroupIdentifier: self.appGroup, processRole: .appExtension, usePrivateKeychain: true)))
        try other.configure(PasscodeConfiguration(appGroupIdentifier: self.appGroup, processRole: .appExtension))
        XCTAssertEqual(try other.sharedAccessGroup(), self.appGroup)
        XCTAssertThrowsError(try other.privateAccessGroup())
    }
}
