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

        // 1. Wait for Home live content and hero image
        let playHeroButton = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Reproducir ahora")).firstMatch
        XCTAssertTrue(playHeroButton.waitForExistence(timeout: 25), "Home hero 'Reproducir ahora' did not appear")
        sleep(2)
        attachScreenshot(named: "01_Inicio")

        // 2. Navigate across top TabBar: Categorías -> Favoritos -> Historial -> Buscar
        moveToTabBarAndSelect(tabTitle: "Categorías")
        sleep(3)
        attachScreenshot(named: "02_Categorias")

        moveToTabBarAndSelect(tabTitle: "Favoritos")
        let favHeader = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Favoritos")).firstMatch
        XCTAssertTrue(favHeader.waitForExistence(timeout: 10), "Favoritos header did not appear")
        attachScreenshot(named: "03_Favoritos")

        moveToTabBarAndSelect(tabTitle: "Historial")
        let histHeader = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Historial")).firstMatch
        XCTAssertTrue(histHeader.waitForExistence(timeout: 10), "Historial header did not appear")
        attachScreenshot(named: "04_Historial")

        // 3. Buscar (Native tvOS .searchable)
        moveToTabBarAndSelect(tabTitle: "Buscar")
        sleep(2)
        attachScreenshot(named: "05_Buscar_Inicial")

        // Confirm native tvOS search keyboard / search field is rendered
        let hasNativeSearchField = app.searchFields.firstMatch.waitForExistence(timeout: 8)
        let quickLatina = app.buttons["quick_term_Latina"].firstMatch
        XCTAssertTrue(hasNativeSearchField, "Native tvOS .searchable field did not appear in Buscar")
        XCTAssertTrue(quickLatina.waitForExistence(timeout: 10), "Quick search term 'Latina' did not appear")

        // Step down cleanly from Buscar tab -> native keyboard -> Relevancia -> quick_term_Latina
        XCTAssertTrue(focusDownUntilFocused(quickLatina, maxSteps: 6), "Could not focus quick_term_Latina via Siri Remote")
        remote.press(.select)

        // Wait for live search results from pornhub.com
        let resultsHeader = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Resultados para")).firstMatch
        XCTAssertTrue(resultsHeader.waitForExistence(timeout: 25), "Search results header did not appear for 'Latina'")
        let firstResult = app.buttons["search_result_card"].firstMatch
        XCTAssertTrue(firstResult.waitForExistence(timeout: 15), "Search result card did not appear")
        sleep(2)
        attachScreenshot(named: "06_Buscar_Resultados")

        // 4. Open first search result video detail
        XCTAssertTrue(focusDownUntilFocused(firstResult, maxSteps: 6), "Could not focus first search result card")
        remote.press(.select)

        // Verify detail view & parsed HLS stream button
        let playStreamBtn = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Reproducir (")).firstMatch
        XCTAssertTrue(playStreamBtn.waitForExistence(timeout: 25), "Video detail playable HLS stream button did not appear")
        sleep(2)
        attachScreenshot(named: "07_Detalle_Video")

        // 5. Press Menu / Back and verify we return cleanly to Buscar results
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

    private func focusDownUntilFocused(_ target: XCUIElement, maxSteps: Int) -> Bool {
        if target.exists && target.hasFocus {
            return true
        }
        for _ in 0..<maxSteps {
            remote.press(.down)
            usleep(300_000)
            if target.exists && target.hasFocus {
                return true
            }
        }
        return false
    }

    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
