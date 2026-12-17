import XCTest
import ShuntCore

final class ServerAddressTests: XCTestCase {
    func testBareHostGetsHTTPAndPort() {
        XCTAssertEqual(ServerAddress.baseURL(host: "rpi5-claw", port: "3001"), "http://rpi5-claw:3001")
        XCTAssertEqual(ServerAddress.baseURL(host: "  10.0.0.5 ", port: " 80 "), "http://10.0.0.5:80")
    }

    func testSchemeIsKeptAndPortReplaced() {
        XCTAssertEqual(ServerAddress.baseURL(host: "https://shunt.example", port: "8443"), "https://shunt.example:8443")
        XCTAssertEqual(ServerAddress.baseURL(host: "HTTP://box", port: "3001"), "http://box:3001")
        XCTAssertEqual(ServerAddress.baseURL(host: "http://box:9999/", port: "3001"), "http://box:3001")
    }

    func testEmptyPortKeepsSchemeDefault() {
        XCTAssertEqual(ServerAddress.baseURL(host: "https://shunt.example", port: ""), "https://shunt.example")
    }

    func testPathIsKeptWithoutTrailingSlash() {
        XCTAssertEqual(ServerAddress.baseURL(host: "https://proxy.example/shunt/", port: ""), "https://proxy.example/shunt")
    }

    func testIPv6LiteralGetsBrackets() {
        XCTAssertEqual(ServerAddress.baseURL(host: "fd00::1", port: "3001"), "http://[fd00::1]:3001")
    }

    func testInvalidInputIsRejected() {
        XCTAssertNil(ServerAddress.baseURL(host: "", port: "3001"))
        XCTAssertNil(ServerAddress.baseURL(host: "   ", port: "3001"))
        XCTAssertNil(ServerAddress.baseURL(host: "box", port: "0"))
        XCTAssertNil(ServerAddress.baseURL(host: "box", port: "65536"))
        XCTAssertNil(ServerAddress.baseURL(host: "box", port: "abc"))
        XCTAssertNil(ServerAddress.baseURL(host: "ftp://box", port: "21"))
        XCTAssertNil(ServerAddress.baseURL(host: "http://", port: "3001"))
    }

    func testResultFeedsPoolURL() throws {
        let base = try XCTUnwrap(ServerAddress.baseURL(host: "rpi5-claw", port: "3001"))
        XCTAssertEqual(PoolClient.poolURL(host: base)?.absoluteString, "http://rpi5-claw:3001/admin/api/pool")
    }

    func testPortParsing() {
        XCTAssertEqual(ServerAddress.port("3001"), 3001)
        XCTAssertEqual(ServerAddress.port(" 1 "), 1)
        XCTAssertEqual(ServerAddress.port("65535"), 65535)
        XCTAssertNil(ServerAddress.port("-1"))
        XCTAssertNil(ServerAddress.port(""))
    }
}
