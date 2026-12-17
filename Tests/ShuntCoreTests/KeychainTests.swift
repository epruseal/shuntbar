import Security
import XCTest
@testable import ShuntCore

/// Checks the queries only. The tests do not touch the real keychain, so
/// they need no access prompt and leave no item behind.
final class KeychainTests: XCTestCase {
    func testStandardItemIsTheOneTheMacAppAlwaysUsed() {
        XCTAssertEqual(Keychain.standard.service, "shuntbar")
        XCTAssertEqual(Keychain.standard.account, "admin-token")
        XCTAssertNil(Keychain.standard.accessGroup)
        XCTAssertNil(Keychain.standard.accessibility)
    }

    func testStandardQueryHasNoSharingAttributes() {
        let query = Keychain.standard.baseQuery
        XCTAssertEqual(
            Set(query.keys),
            [kSecClass as String, kSecAttrService as String, kSecAttrAccount as String]
        )
        XCTAssertEqual(query[kSecClass as String] as? String, kSecClassGenericPassword as String)
        XCTAssertEqual(query[kSecAttrService as String] as? String, "shuntbar")
        XCTAssertEqual(query[kSecAttrAccount as String] as? String, "admin-token")

        let attributes = Keychain.standard.valueAttributes(Data("t".utf8))
        XCTAssertEqual(Set(attributes.keys), [kSecValueData as String])
    }

    func testSharedItemAddsGroupAndAccessibility() {
        let shared = Keychain(
            accessGroup: "TEAMID.dev.shuntbar.shared",
            accessibility: kSecAttrAccessibleAfterFirstUnlock
        )
        let query = shared.baseQuery
        XCTAssertEqual(query[kSecAttrAccessGroup as String] as? String, "TEAMID.dev.shuntbar.shared")
        XCTAssertEqual(query[kSecAttrService as String] as? String, "shuntbar")
        XCTAssertNil(query[kSecAttrAccessible as String])

        let attributes = shared.valueAttributes(Data("t".utf8))
        XCTAssertEqual(
            attributes[kSecAttrAccessible as String] as? String,
            kSecAttrAccessibleAfterFirstUnlock as String
        )
        XCTAssertEqual(attributes[kSecValueData as String] as? Data, Data("t".utf8))
    }
}
