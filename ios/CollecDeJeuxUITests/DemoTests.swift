import XCTest

/// Parcours réel : demande le backend sur localhost:8000 et un compte de test.
/// TEST_RUNNER_DEMO_EMAIL et TEST_RUNNER_DEMO_PASSWORD, schéma « Demo ».
final class DemoTests: XCTestCase {
    @MainActor private lazy var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testSignInAndSearch() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let email = environment["DEMO_EMAIL"], let password = environment["DEMO_PASSWORD"] else {
            throw XCTSkip("Compte de test absent")
        }
        app.launch()
        if app.buttons["Me connecter"].waitForExistence(timeout: 5) {
            type(email, in: app.textFields["E-mail"])
            type("faux", in: app.secureTextFields["Mot de passe"])
            app.buttons["Me connecter"].tap()
            XCTAssert(app.staticTexts["E-mail ou mot de passe incorrect."].waitForExistence(timeout: 10))
            keep("1 refus")
            type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + password, in: app.secureTextFields["Mot de passe"])
            app.buttons["Me connecter"].tap()
        }

        let field = app.textFields["Titre d'un jeu"]
        XCTAssert(field.waitForExistence(timeout: 10))
        // iOS propose d'enregistrer le mot de passe, dans l'app ou au-dessus selon la version.
        let sheets = [app, XCUIApplication(bundleIdentifier: "com.apple.springboard")].map { $0.buttons["Plus tard"] }
        for _ in 0..<8 {
            if let later = sheets.first(where: { $0.exists }) {
                later.tap()
                break
            }
            sleep(1)
        }
        sleep(1)
        keep("2 recherche vide")
        type("zelda", in: field)
        XCTAssert(app.staticTexts["The Legend of Zelda: Breath of the Wild"].firstMatch.waitForExistence(timeout: 20)
            || app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Breath of the Wild'")).firstMatch.exists)
        sleep(3)
        keep("3 jeux")
        for _ in 0..<6 { app.swipeUp(velocity: .fast) }
        sleep(3)
        keep("4 page suivante")

        app.buttons["Studio"].tap()
        type("fromsoft", in: app.textFields["Nom d'un studio"])
        XCTAssert(app.staticTexts["FromSoftware"].waitForExistence(timeout: 15))
        keep("5 studio")

        app.buttons["Genre"].tap()
        XCTAssert(app.buttons["Aventure"].waitForExistence(timeout: 10))
        keep("6 genres")
        app.buttons["Aventure"].tap()
        XCTAssert(app.buttons["Retour"].waitForExistence(timeout: 5))
        sleep(4)
        keep("7 genre")
        // Geste de retour depuis le bord.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        XCTAssert(app.buttons["Aventure"].waitForExistence(timeout: 5))
    }

    @MainActor private func type(_ text: String, in element: XCUIElement) {
        element.tap()
        element.typeText(text)
    }

    @MainActor private func keep(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
