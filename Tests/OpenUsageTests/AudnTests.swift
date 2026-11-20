import Foundation
import XCTest
@testable import OpenUsage

final class AudnTests: XCTestCase {
    func testAccountChoiceAndDashboardLinks() {
        XCTAssertTrue(ProviderKind.allCases.contains(.audn))
        XCTAssertTrue(AddAccountChoice.all.contains(.provider(.audn)))
        XCTAssertEqual(ProviderKind.audn.displayName, "Audn Platform")
        XCTAssertEqual(ProviderKind.audn.authMethods, [.apiKey(keyPage: URL(string: "https://platform.audn.ai/api-keys")!)])
        XCTAssertEqual(ProviderKind.audn.links.map(\.url.host), ["platform.audn.ai", "platform.audn.ai", "platform.audn.ai"])
    }

    func testConnectionDoesNotInventUsageOrPlanFromCatalog() async throws {
        let http = RoutingHTTPClient { request in
            XCTAssertEqual(request.url.absoluteString, "https://platform.audn.ai/api/v1/models")
            XCTAssertEqual(request.method, "GET")
            XCTAssertEqual(request.headers["Authorization"], "Bearer test-key")
            return Self.response(#"{"object":"list","data":[{"id":"necromicon","description":"Unlimited on the $999 package","pricing":{"input":3}}]}"#)
        }
        let usage = try await AudnUsageClient(http: http).connection(apiKey: "test-key")
        XCTAssertNil(usage.plan)
        XCTAssertTrue(usage.lines.isEmpty)
        XCTAssertNil(usage.history)
        XCTAssertTrue(usage.notice?.contains("dashboard") == true)
        XCTAssertEqual(http.requests.count, 1, "No inference or billing request is made")
    }

    func testRefusedKeyAndMalformedSuccessAreNotAccepted() async {
        for (body, status, expected) in [
            ("{}", 401, ProviderError.signInExpired(.audn)),
            ("{}", 429, ProviderError.rateLimited(retryAfter: nil)),
            ("{}", 200, ProviderError.invalidResponse),
            (#"{"object":"list","data":[{"id":""}]}"#, 200, ProviderError.invalidResponse)
        ] {
            let http = RoutingHTTPClient { _ in Self.response(body, status: status) }
            do {
                _ = try await AudnUsageClient(http: http).connection(apiKey: "invalid")
                XCTFail("Accepted an invalid connection")
            } catch { XCTAssertEqual(error as? ProviderError, expected) }
        }
    }

    @MainActor
    func testRuntimeUsesOnlySuppliedCredentialAndKeepsAccount() async throws {
        let http = RoutingHTTPClient { _ in Self.response(#"{"object":"list","data":[]}"#) }
        let account = Account(kind: .audn, label: "Audn Plan")
        let runtime = AccountProviderRuntime(account: account, vault: ProvisionalCredentialVault(.apiKey("test-key")), http: http)
        let snapshot = try await runtime.readSnapshot(using: .apiKey("test-key"))
        XCTAssertEqual(snapshot.providerID, account.cardID)
        XCTAssertTrue(runtime.widgetDescriptors.isEmpty)
        XCTAssertNotNil(snapshot.notice)
    }

    private static func response(_ json: String, status: Int = 200) -> HTTPResponse {
        HTTPResponse(statusCode: status, headers: [:], body: Data(json.utf8))
    }
}
