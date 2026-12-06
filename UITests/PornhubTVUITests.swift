import XCTest

final class PornhubTVUITests: XCTestCase {
    private var app: XCUIApplication!
    private var remote: XCUIRemote!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        remote = XCUIRemote.shared
    }

    func testFullNavigationNativeSearchAndDetailFlow() throws {
        app.launch()

        // 1. Wait for Home live content
        let playHeroButton = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Reproducir ahora")).firstMatch
        XCTAssertTrue(playHeroButton.waitForExistence(timeout: 25), "Home hero 'Reproducir ahora' did not appear")
        attachScreenshot(named: "01_Inicio")

        // 2. Move to top tab bar and visit Categorías
        moveToTabBarAndSelect(tabTitle: "Categorías")
        let catHeader = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Tendencias")).firstMatch
        _ = catHeader.waitForExistence(timeout: 15)
        sleep(2)
        attachScreenshot(named: "02_Categorias")

        // 3. Visit Favoritos
        moveToTabBarAndSelect(tabTitle: "Favoritos")
        let favHeader = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Favoritos")).firstMatch
        XCTAssertTrue(favHeader.waitForExistence(timeout: 10), "Favoritos header did not appear")
        attachScreenshot(named: "03_Favoritos")

        // 4. Visit Historial
        moveToTabBarAndSelect(tabTitle: "Historial")
        let histHeader = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Historial")).firstMatch
        XCTAssertTrue(histHeader.waitForExistence(timeout: 10), "Historial header did not appear")
        attachScreenshot(named: "04_Historial")

        // 5. Visit Buscar (Native tvOS .searchable tab)
        moveToTabBarAndSelect(tabTitle: "Buscar")
        sleep(2)
        attachScreenshot(named: "05_Buscar_Inicial")

        // Verify native search field exists or quick suggestions work
        let hasNativeSearchField = app.searchFields.firstMatch.waitForExistence(timeout: 8)
        XCTAssertTrue(hasNativeSearchField || app.buttons["Latina"].exists, "Neither native searchField nor quick suggestion 'Latina' appeared in Buscar")

        if app.buttons["Latina"].waitForExistence(timeout: 8) {
            focusElementAndSelect(app.buttons["Latina"])
        } else if hasNativeSearchField {
            let field = app.searchFields.firstMatch
            focusElementAndSelect(field)
            field.typeText("Latina\n")
        }

        // Wait for live search results
        let resultsHeader = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Resultados para")).firstMatch
        XCTAssertTrue(resultsHeader.waitForExistence(timeout: 25), "Search results header did not appear for 'Latina'")
        sleep(2)
        attachScreenshot(named: "06_Buscar_Resultados")

        // 6. Open first video card in search results
        // Move down past the sort pills and into the grid
        for _ in 0..<4 {
            remote.press(.down)
            usleep(250_000)
        }
        remote.press(.select)

        // Verify detail view loads AND playable HLS stream button appears (proving mediaDefinitions parsing works)
        let playStreamBtn = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Reproducir (")).firstMatch
        XCTAssertTrue(playStreamBtn.waitForExistence(timeout: 25), "Video detail playable HLS stream button did not appear")
        attachScreenshot(named: "07_Detalle_Video")

        // 7. Toggle Favorite and press Menu to verify non-trapped Back navigation
        let likeBtn = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Me gusta")).firstMatch
        if likeBtn.exists {
            focusElementAndSelect(likeBtn)
            usleep(300_000)
        }
        remote.press(.menu)
        XCTAssertTrue(resultsHeader.waitForExistence(timeout: 10), "Menu button did not return cleanly from Detail to Buscar")
        attachScreenshot(named: "08_Despues_Menu_Back")
    }

    private func moveToTabBarAndSelect(tabTitle: String) {
        for _ in 0..<4 {
            remote.press(.up)
            usleep(200_000)
        }
        let target = app.buttons[tabTitle].firstMatch
        if target.exists && target.hasFocus {
            remote.press(.select)
            return
        }
        // Scan right across tab bar, then left if needed
        for _ in 0..<6 {
            if target.exists && target.hasFocus {
                remote.press(.select)
                return
            }
            remote.press(.right)
            usleep(220_000)
        }
        for _ in 0..<6 {
            if target.exists && target.hasFocus {
                remote.press(.select)
                return
            }
            remote.press(.left)
            usleep(220_000)
        }
    }

    private func focusElementAndSelect(_ element: XCUIElement) {
        if element.hasFocus {
            remote.press(.select)
            return
        }
        for _ in 0..<10 {
            if element.hasFocus {
                remote.press(.select)
                return
            }
            remote.press(.down)
            usleep(220_000)
        }
        for _ in 0..<10 {
            if element.hasFocus {
                remote.press(.select)
                return
            }
            remote.press(.right)
            usleep(220_000)
        }
        remote.press(.select)
    }

    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
