import XCTest
@testable import PB

final class PHClientAuthTests: XCTestCase {
    func testLiveSignInEndpointAndFormEncoding() async {
        do {
            _ = try await PHClient.shared.signIn(
                email: "test_qa@example.com",
                password: "TestPass+123!=&"
            )
            XCTFail("Expected fake test credentials to be rejected by Pornhub")
        } catch PHClientError.captchaRequired, PHClientError.twoFactorRequired {
            // Valid structured challenge returned from /front/authenticate JSON
        } catch PHClientError.networkFailure(let detail) {
            XCTAssertFalse(
                detail.contains("Respuesta inesperada"),
                "Unexpected non-JSON auth response: \(detail)"
            )
            XCTAssertFalse(
                detail.contains("No se pudo obtener el token"),
                "CSRF token extraction from /login failed: \(detail)"
            )
        } catch {
            XCTFail("Unexpected error during signIn: \(error)")
        }
    }

    func testProbeAuthenticatedUserRejectsLoggedOutCookies() async {
        do {
            _ = try await PHClient.shared.probeAuthenticatedUser(
                cookieHeader: "accessAgeDisclaimerPH=1; age_verified=1"
            )
            XCTFail("Expected logged-out cookies to throw unauthorizedSession")
        } catch PHClientError.unauthorizedSession {
            // Expected: /user/manage or homepage confirmed not logged in
        } catch {
            XCTFail("Unexpected error for logged-out cookie probe: \(error)")
        }
    }
}
