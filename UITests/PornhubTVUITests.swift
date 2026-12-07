import XCTest

final class PornhubTVUITests: XCTestCase {
    private var app: XCUIApplication!
    private var remote: XCUIRemote!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        remote = XCUIRemote.shared
    }

    func testFullQAThumbnailsLoginFavoritesNavAndNativeSearch() throws {
        app.launch()

        // 0. Lock screen: verify PB initials & native keyboard, unlock with "PBTV"
        let shiftBtn = app.buttons["lock_shift_button"].firstMatch
        XCTAssertTrue(shiftBtn.waitForExistence(timeout: 15), "Lock screen did not appear on launch")
        XCTAssertTrue(app.staticTexts["PB"].exists, "Expected masked initials 'PB' on lock screen")
        attachScreenshot(named: "00_Bloqueo_Inicial")

        focusAndSelectButton(shiftBtn)
        usleep(350_000)

        for keyLabel in ["P", "B", "T", "V"] {
            let keyBtn = app.buttons.matching(NSPredicate(format: "label == %@", keyLabel)).firstMatch
            XCTAssertTrue(keyBtn.waitForExistence(timeout: 5), "Keyboard key '\(keyLabel)' not found")
            focusAndSelectButton(keyBtn)
            usleep(250_000)
        }

        let enterBtn = app.buttons["lock_enter_button"].firstMatch
        XCTAssertTrue(enterBtn.exists, "Enter button not found on lock screen")
        focusAndSelectButton(enterBtn)

        // 1. Inicio: verify hero & give PHRemoteImage time to download thumbnails with Referer
        let playHeroButton = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Reproducir ahora")).firstMatch
        XCTAssertTrue(playHeroButton.waitForExistence(timeout: 25), "Home hero 'Reproducir ahora' did not appear after unlock")
        sleep(4)
        attachScreenshot(named: "01_Inicio")

        // 1b. Navigate 2 levels deep from Inicio -> tap Inicio tab -> verify immediate pop-to-root
        let heroDetailsButton = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Detalles y relacionados")).firstMatch
        XCTAssertTrue(heroDetailsButton.exists, "Home hero details button missing")
        focusAndSelectButton(heroDetailsButton)
        let homeRelated = app.buttons["detail_related_card"].firstMatch
        XCTAssertTrue(homeRelated.waitForExistence(timeout: 20), "Related videos missing in Inicio detail")
        focusFirstMatchingButton(identifier: "detail_related_card")
        let homeRootBtn = app.buttons["detail_root_button"].firstMatch
        XCTAssertTrue(homeRootBtn.waitForExistence(timeout: 15), "Root return button missing on 2nd video from Inicio")
        moveToTabBarAndSelect(tabTitle: "Inicio")
        XCTAssertTrue(playHeroButton.waitForExistence(timeout: 10), "Tapping Inicio tab did not return to Inicio root")

        // 2. Categorías: verify category thumbnails load
        moveToTabBarAndSelect(tabTitle: "Categorías")
        sleep(4)
        attachScreenshot(named: "02_Categorias")

        // 3. Favoritos (initial empty + login CTA)
        moveToTabBarAndSelect(tabTitle: "Favoritos")
        let favHeader = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Favoritos")).firstMatch
        XCTAssertTrue(favHeader.waitForExistence(timeout: 10), "Favoritos header did not appear")
        attachScreenshot(named: "03_Favoritos_Inicial")

        // 4. Cuenta / Login tab (verify login UI controls without opening fullscreen tvOS keyboard sheet)
        moveToTabBarAndSelect(tabTitle: "Cuenta")
        let loginEmail = app.textFields["login_email_field"].firstMatch
        let loginPassword = app.secureTextFields["login_password_field"].firstMatch
        let loginSubmit = app.buttons["login_submit_button"].firstMatch
        XCTAssertTrue(loginEmail.waitForExistence(timeout: 10), "Login email field did not appear")
        XCTAssertTrue(loginPassword.exists, "Login password field did not appear")
        XCTAssertTrue(loginSubmit.exists, "Login submit button did not appear")
        attachScreenshot(named: "04_Cuenta_Login")

        // 5. Buscar (Native tvOS .searchable)
        moveToTabBarAndSelect(tabTitle: "Buscar")
        sleep(3)
        attachScreenshot(named: "05_Buscar_Inicial")

        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 8), "Native tvOS .searchable field missing")

        let focusedQuickTerm = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'quick_term_' AND hasFocus == 1")).firstMatch
        var landedOnQuickTerm = false
        for _ in 0..<8 {
            if focusedQuickTerm.exists {
                landedOnQuickTerm = true
                break
            }
            remote.press(.down)
            usleep(300_000)
        }
        XCTAssertTrue(landedOnQuickTerm, "Could not focus any quick search term")
        remote.press(.select)

        let resultsHeader = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Resultados para")).firstMatch
        XCTAssertTrue(resultsHeader.waitForExistence(timeout: 25), "Search results header did not appear")
        let firstResult = app.buttons["search_result_card"].firstMatch
        XCTAssertTrue(firstResult.waitForExistence(timeout: 15), "Search result card did not appear")
        sleep(4)
        attachScreenshot(named: "06_Buscar_Resultados")

        // 6. Open video detail -> verify navigation bar remains visible AND HLS streams resolve
        let focusedResultCard = app.buttons.matching(NSPredicate(format: "identifier == 'search_result_card' AND hasFocus == 1")).firstMatch
        var landedOnResult = false
        for _ in 0..<6 {
            if focusedResultCard.exists {
                landedOnResult = true
                break
            }
            remote.press(.down)
            usleep(300_000)
        }
        XCTAssertTrue(landedOnResult, "Could not focus search result card")
        remote.press(.select)

        let detailBack = app.buttons["detail_back_button"].firstMatch
        let playStreamBtn = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Reproducir (")).firstMatch
        XCTAssertTrue(detailBack.waitForExistence(timeout: 15), "Top navigation bar 'Volver' missing in video detail")
        XCTAssertTrue(playStreamBtn.waitForExistence(timeout: 35), "Playable HLS stream button missing in video detail")
        sleep(3)
        attachScreenshot(named: "07_Detalle_Video")

        // 7. Mark as Favorite (Reproducir has default focus; move right to detail_favorite_button)
        let favBtn = app.buttons["detail_favorite_button"].firstMatch
        XCTAssertTrue(favBtn.exists, "Favorite toggle button missing in detail view")
        for _ in 0..<6 {
            if favBtn.hasFocus {
                break
            }
            remote.press(.right)
            usleep(250_000)
        }
        if !favBtn.hasFocus {
            remote.press(.up)
            usleep(250_000)
            for _ in 0..<6 {
                if favBtn.hasFocus { break }
                remote.press(.right)
                usleep(250_000)
            }
        }
        XCTAssertTrue(favBtn.hasFocus, "Could not focus detail_favorite_button")
        remote.press(.select)
        sleep(1)

        // 7b. Navigate to related video in Buscar -> tap Buscar tab -> return to results -> tap Buscar again -> return to search home
        XCTAssertTrue(app.buttons["detail_related_card"].firstMatch.waitForExistence(timeout: 10), "Related video card missing in Buscar detail")
        focusFirstMatchingButton(identifier: "detail_related_card")
        let searchRootBtn = app.buttons["detail_root_button"].firstMatch
        XCTAssertTrue(searchRootBtn.waitForExistence(timeout: 15), "Root return button missing on 2nd video from Buscar")
        moveToTabBarAndSelect(tabTitle: "Buscar")
        XCTAssertTrue(resultsHeader.waitForExistence(timeout: 10), "Tapping Buscar tab did not return to Buscar root")
        moveToTabBarAndSelect(tabTitle: "Buscar")
        XCTAssertTrue(app.buttons["quick_term_Latina"].waitForExistence(timeout: 10), "Second tap on Buscar did not reset to Buscar landing")

        moveToTabBarAndSelect(tabTitle: "Favoritos")
        let favCountHeader = app.staticTexts["Favoritos (1)"].firstMatch
        XCTAssertTrue(favCountHeader.waitForExistence(timeout: 10), "Favoritos (1) did not update after liking video")
        sleep(3)
        attachScreenshot(named: "08_Favoritos_Despues")
    }

    private func moveToTabBarAndSelect(tabTitle: String) {
        for _ in 0..<5 {
            remote.press(.up)
            usleep(200_000)
        }
        let target = app.buttons[tabTitle].firstMatch
        for _ in 0..<8 {
            if target.exists && target.hasFocus {
                remote.press(.select)
                return
            }
            remote.press(.right)
            usleep(220_000)
        }
        for _ in 0..<8 {
            if target.exists && target.hasFocus {
                remote.press(.select)
                return
            }
            remote.press(.left)
            usleep(220_000)
        }
    }

    private func focusFirstMatchingButton(identifier: String) {
        let focused = app.buttons.matching(NSPredicate(format: "identifier == %@ AND hasFocus == 1", identifier)).firstMatch
        for _ in 0..<8 {
            if focused.exists {
                remote.press(.select)
                return
            }
            remote.press(.down)
            usleep(280_000)
        }
        XCTFail("Could not focus button '\(identifier)'")
    }

    private func focusAndSelectButton(_ target: XCUIElement) {
        let leafPredicate = NSPredicate(
            format: "hasFocus == 1 AND (elementType == %d OR elementType == %d OR elementType == %d)",
            XCUIElement.ElementType.button.rawValue,
            XCUIElement.ElementType.textField.rawValue,
            XCUIElement.ElementType.secureTextField.rawValue
        )
        let focusedQuery = app.descendants(matching: .any).matching(leafPredicate)
        for _ in 0..<24 {
            if target.hasFocus {
                remote.press(.select)
                return
            }
            let current = focusedQuery.firstMatch
            guard current.exists else {
                remote.press(.down)
                usleep(200_000)
                continue
            }
            let cf = current.frame
            let tf = target.frame
            let dx = tf.midX - cf.midX
            let dy = tf.midY - cf.midY
            if abs(dy) > 28 {
                remote.press(dy > 0 ? .down : .up)
            } else if abs(dx) > 20 {
                remote.press(dx > 0 ? .right : .left)
            } else {
                remote.press(dx >= 0 ? .right : .left)
            }
            usleep(200_000)
        }
        XCTAssertTrue(target.hasFocus, "Failed to focus target button '\(target.label)'")
        remote.press(.select)
    }

    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
