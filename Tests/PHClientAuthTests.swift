import XCTest
@testable import PB

private final class MockPHURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            let reqCopy = Self.materializeBody(request)
            let (response, data) = try handler(reqCopy)
            if (300...399).contains(response.statusCode),
               let location = response.value(forHTTPHeaderField: "Location"),
               let base = request.url,
               let nextURL = URL(string: location, relativeTo: base)?.absoluteURL {
                var redirected = URLRequest(url: nextURL)
                redirected.httpMethod = "GET"
                client?.urlProtocol(self, wasRedirectedTo: redirected, redirectResponse: response)
                return
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    private static func materializeBody(_ request: URLRequest) -> URLRequest {
        guard request.httpBody == nil, let stream = request.httpBodyStream else {
            return request
        }
        var copy = request
        stream.open()
        defer { stream.close() }
        var buffer = [UInt8](repeating: 0, count: 4096)
        var data = Data()
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read > 0 { data.append(buffer, count: read) } else { break }
        }
        copy.httpBody = data
        return copy
    }
}

final class PHClientAuthTests: XCTestCase {
    private func makeResponse(url: URL, statusCode: Int, headers: [String: String] = [:]) -> HTTPURLResponse {
        HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: headers)!
    }

    func testSignInRedirectCookiesFormEncodingAndProbeSuccess() async throws {
        var capturedAuthBody = ""
        var sawRedirectCookieOnManage = false

        MockPHURLProtocol.handler = { req in
            let url = req.url!
            let host = url.host ?? ""
            let path = url.path

            if host == "www.pornhub.com" && path == "/login" {
                let cookies = req.value(forHTTPHeaderField: "Cookie") ?? ""
                XCTAssertTrue(cookies.contains("accessAgeDisclaimerPH=1"))
                XCTAssertTrue(cookies.contains("age_verified=1"))
                return (
                    self.makeResponse(
                        url: url,
                        statusCode: 302,
                        headers: ["Location": "https://es.pornhub.com/login"]
                    ),
                    Data()
                )
            }

            if host == "es.pornhub.com" && path == "/login" {
                let html = """
                <html><body>
                <form class="js-loginFormModal js-loginForm">
                    <input type="hidden" name="token" value="csrf_tok_123">
                    <input type="hidden" class="js-redirect" value="https://www.pornhub.com/video?a=1&b=2==">
                    <input type="hidden" name="from" value="pc_login_modal_:login">
                </form>
                </body></html>
                """
                return (self.makeResponse(url: url, statusCode: 200), Data(html.utf8))
            }

            if host == "es.pornhub.com" && path == "/front/authenticate" {
                capturedAuthBody = String(data: req.httpBody ?? Data(), encoding: .utf8) ?? ""
                let json = """
                {
                  "success": "1",
                  "username": "Tester_PB",
                  "redirect": "https://www.pornhub.com/user/login_complete?k=v"
                }
                """
                let headers = [
                    "Content-Type": "application/json",
                    "Set-Cookie": "PHPSESSID=sess_xyz; Path=/; Domain=.pornhub.com"
                ]
                return (self.makeResponse(url: url, statusCode: 200, headers: headers), Data(json.utf8))
            }

            if path == "/user/login_complete" {
                return (self.makeResponse(url: url, statusCode: 200), Data("ok".utf8))
            }

            if path == "/" {
                // Force secondary verification via /user/manage across www -> es redirect
                if host == "es.pornhub.com" {
                    return (
                        self.makeResponse(url: url, statusCode: 302, headers: ["Location": "https://www.pornhub.com/"]),
                        Data()
                    )
                }
                return (self.makeResponse(url: url, statusCode: 200), Data("<html><body>home</body></html>".utf8))
            }

            if path == "/user/manage" {
                if host == "es.pornhub.com" {
                    return (
                        self.makeResponse(url: url, statusCode: 302, headers: ["Location": "https://www.pornhub.com/user/manage"]),
                        Data()
                    )
                }
                let cookies = req.value(forHTTPHeaderField: "Cookie") ?? ""
                sawRedirectCookieOnManage = cookies.contains("PHPSESSID=sess_xyz")
                return (
                    self.makeResponse(url: url, statusCode: 200),
                    Data("<html><body><a href=\"/users/Tester_PB\">Perfil</a></body></html>".utf8)
                )
            }

            return (self.makeResponse(url: url, statusCode: 404), Data())
        }

        let client = PHClient(protocolClasses: [MockPHURLProtocol.self])
        let (cookieHeader, profile) = try await client.signIn(
            email: "user@example.com",
            password: "Pa ss+123=&!"
        )

        XCTAssertTrue(capturedAuthBody.contains("token=csrf_tok_123"))
        XCTAssertTrue(capturedAuthBody.contains("password=Pa+ss%2B123%3D%26%21"), "Form encoding failed: \(capturedAuthBody)")
        XCTAssertTrue(capturedAuthBody.contains("redirect=https%3A%2F%2Fwww.pornhub.com%2Fvideo%3Fa%3D1%26b%3D2%3D%3D"), "Redirect encoding failed: \(capturedAuthBody)")
        XCTAssertTrue(cookieHeader.contains("PHPSESSID=sess_xyz"))
        XCTAssertTrue(sawRedirectCookieOnManage, "PHRedirectCookieDelegate did not preserve Cookie across 302 redirect")
        XCTAssertEqual(profile.username, "Tester_PB")
    }

    func testSignInTwoFactorFlowSuccess() async throws {
        var step = 0
        var secondBody = ""

        MockPHURLProtocol.handler = { req in
            let url = req.url!
            let path = url.path

            if path == "/login" {
                let html = "<input type=\"hidden\" name=\"token\" value=\"tok_2fa\">"
                return (self.makeResponse(url: url, statusCode: 200), Data(html.utf8))
            }

            if path == "/front/authenticate" {
                step += 1
                if step == 1 {
                    let json = """
                    {
                      "success": 0,
                      "twoStepVerification": true,
                      "email": "user2fa@example.com",
                      "autoLoginParameter": "tok2_val",
                      "authyId": 9988,
                      "authyIdHashed": "hash9988",
                      "token": "next_tok",
                      "message": "Código 2FA requerido"
                    }
                    """
                    return (self.makeResponse(url: url, statusCode: 200), Data(json.utf8))
                } else {
                    secondBody = String(data: req.httpBody ?? Data(), encoding: .utf8) ?? ""
                    let json = """
                    {
                      "success": 1,
                      "username": "TwoFactorUser"
                    }
                    """
                    let headers = ["Set-Cookie": "PHPSESSID=sess_2fa; Path=/; Domain=.pornhub.com"]
                    return (self.makeResponse(url: url, statusCode: 200, headers: headers), Data(json.utf8))
                }
            }

            if path == "/" {
                let html = "<div id=\"topRightProfile\"><a href=\"/users/TwoFactorUser\">Hi</a></div>"
                return (self.makeResponse(url: url, statusCode: 200), Data(html.utf8))
            }

            return (self.makeResponse(url: url, statusCode: 404), Data())
        }

        let client = PHClient(protocolClasses: [MockPHURLProtocol.self])
        do {
            _ = try await client.signIn(email: "user2fa@example.com", password: "secret")
            XCTFail("Expected 2FA challenge")
        } catch PHClientError.twoFactorRequired(let msg) {
            XCTAssertEqual(msg, "Código 2FA requerido")
        }

        let (_, profile) = try await client.signIn(
            email: "user2fa@example.com",
            password: "secret",
            twoFactorCode: "654321"
        )
        XCTAssertTrue(secondBody.contains("verification_modal=1"))
        XCTAssertTrue(secondBody.contains("token2=tok2_val"))
        XCTAssertTrue(secondBody.contains("authyId=9988"))
        XCTAssertTrue(secondBody.contains("authyIdHashed=hash9988"))
        XCTAssertTrue(secondBody.contains("verification_code=654321"))
        XCTAssertEqual(profile.username, "TwoFactorUser")
    }

    func testCaptchaAndLoggedOutProbeRejection() async throws {
        MockPHURLProtocol.handler = { req in
            let url = req.url!
            if url.path == "/login" {
                return (self.makeResponse(url: url, statusCode: 200), Data("<input type=\"hidden\" name=\"token\" value=\"t1\">".utf8))
            }
            if url.path == "/front/authenticate" {
                return (self.makeResponse(url: url, statusCode: 200), Data("{\"success\":0,\"requireCaptcha\":true}".utf8))
            }
            if url.path == "/" {
                return (self.makeResponse(url: url, statusCode: 200), Data("<html>loggedOut</html>".utf8))
            }
            if url.path == "/user/manage" {
                return (self.makeResponse(url: url, statusCode: 302, headers: ["Location": "https://www.pornhub.com/login"]), Data())
            }
            return (self.makeResponse(url: url, statusCode: 200), Data("login".utf8))
        }

        let client = PHClient(protocolClasses: [MockPHURLProtocol.self])
        do {
            _ = try await client.signIn(email: "a@b.com", password: "pw")
            XCTFail("Expected captchaRequired")
        } catch PHClientError.captchaRequired {
            // Expected
        }

        do {
            _ = try await client.probeAuthenticatedUser(cookieHeader: "accessAgeDisclaimerPH=1; age_verified=1")
            XCTFail("Expected unauthorizedSession")
        } catch PHClientError.unauthorizedSession {
            // Expected
        }
    }
}
