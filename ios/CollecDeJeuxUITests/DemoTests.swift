import XCTest

/// Parcours réel : demande le backend sur localhost:8000 et un compte de test.
/// TEST_RUNNER_DEMO_EMAIL et TEST_RUNNER_DEMO_PASSWORD, schéma « Demo ».
final class DemoTests: XCTestCase {
    @MainActor private lazy var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testSignInAndSearch() throws {
        let field = try signIn(showsRefusal: true)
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

    @MainActor func testGame() throws {
        let field = try signIn()
        type("elden ring", in: field)
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Elden Ring'")).firstMatch
        XCTAssert(row.waitForExistence(timeout: 20))
        row.tap()
        let collection = app.scrollViews.buttons["Collection"].firstMatch
        XCTAssert(app.staticTexts["Date de sortie"].waitForExistence(timeout: 20)
            || app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Date de sortie'")).firstMatch.exists)
        sleep(3)
        keep("a1 fiche")
        app.swipeUp()
        sleep(1)
        keep("a2 fiche bas")
        app.swipeDown()

        app.buttons["Envie"].firstMatch.tap()
        XCTAssert(app.buttons["PlayStation 5"].waitForExistence(timeout: 5))
        app.buttons["PlayStation 5"].tap()
        app.buttons["Xbox Series X|S"].tap()
        sleep(1)
        keep("a3 envie")
        app.buttons["Terminé"].tap()
        sleep(1)

        collection.tap()
        XCTAssert(app.buttons["PS5"].waitForExistence(timeout: 5))
        keep("a4 ajout vide")
        app.buttons["PS5"].tap()
        app.buttons["Digital"].tap()
        app.buttons["Autre"].tap()
        type("Steelbook", in: app.textFields["Nom de l'édition"])
        keep("a5 ajout clavier")
        app.swipeUp()
        app.buttons["En cours"].firstMatch.tap()
        keep("a6 ajout rempli")
        app.buttons["Ajouter"].tap()
        let edit = app.buttons["Modifier l'exemplaire PlayStation 5"]
        XCTAssert(edit.waitForExistence(timeout: 5))
        sleep(2)
        keep("a7 ajouté")
        app.buttons["Fini"].firstMatch.tap()
        sleep(2)
        keep("a8 fini")

        // L'état vient bien du serveur après un redémarrage.
        app.terminate()
        app.launch()
        type("elden ring", in: app.textFields["Titre d'un jeu"])
        XCTAssert(row.waitForExistence(timeout: 20))
        row.tap()
        XCTAssert(edit.waitForExistence(timeout: 10))
        XCTAssert(app.buttons["Fini"].firstMatch.isSelected)
        XCTAssert(app.buttons["Envie"].firstMatch.isSelected)
        edit.tap()
        sleep(1)
        keep("a9 modifier")
        app.swipeUp()
        app.buttons["Retirer de ma collection"].tap()
        XCTAssert(app.alerts.buttons["Retirer"].waitForExistence(timeout: 5))
        app.alerts.buttons["Retirer"].tap()
        XCTAssert(edit.waitForNonExistence(timeout: 5))
        sleep(2)
        keep("b1 retiré")
    }

    /// Demande un compte qui a déjà des jeux, dont Elden Ring en cours sur PS5.
    @MainActor func testCollection() throws {
        _ = try signIn()
        app.buttons["Collection"].firstMatch.tap()
        let elden = app.buttons["Elden Ring, PlayStation 5, En cours"]
        XCTAssert(elden.waitForExistence(timeout: 20))
        sleep(4)
        keep("c1 tout")
        app.swipeUp()
        sleep(2)
        keep("c2 bas")
        app.swipeDown()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Filtrer et trier'")).firstMatch.tap()
        XCTAssert(app.buttons["Titre"].waitForExistence(timeout: 5))
        app.buttons["Titre"].tap()
        app.buttons["PS5"].tap()
        sleep(1)
        keep("c3 filtre")
        app.buttons["Terminé"].tap()
        sleep(2)
        keep("c4 filtré")

        // Changer le statut sur la fiche change l'onglet.
        elden.tap()
        XCTAssert(app.buttons["Fini"].firstMatch.waitForExistence(timeout: 15))
        let finished = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Finis'")).firstMatch
        // Deux exemplaires, par date d'ajout : PC puis PS5.
        app.swipeUp()
        app.buttons.matching(identifier: "Fini").element(boundBy: 1).tap()
        sleep(1)
        app.buttons["Retour"].tap()
        finished.tap()
        XCTAssert(app.buttons["Elden Ring, PlayStation 5, Fini"].waitForExistence(timeout: 5))
        sleep(1)
        keep("c5 finis")

        let wishes = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Envie,'")).firstMatch
        if wishes.frame.maxX > app.frame.maxX { finished.swipeLeft() }
        wishes.tap()
        sleep(2)
        keep("c6 envies")
        app.buttons["Statistiques"].tap()
        XCTAssert(app.staticTexts["Par genre"].waitForExistence(timeout: 10))
        keep("c7 stats")
        app.swipeUp()
        sleep(1)
        keep("c8 stats bas")
    }

    /// Même compte que testCollection.
    @MainActor func testBox() throws {
        _ = try signIn()
        app.buttons["Collection"].firstMatch.tap()
        let games = ["Elden Ring, PlayStation 5, En cours", "The Legend of Zelda: Breath of the Wild, Nintendo Switch, Fini"]
        XCTAssert(app.buttons[games[0]].waitForExistence(timeout: 20))
        sleep(4)
        keep("e0 grille")
        for (index, game) in games.enumerated() {
            // Par le rond, puis en restant appuyé.
            if index == 0 {
                app.buttons["Boîte 3D, Elden Ring"].firstMatch.tap()
            } else {
                app.buttons[game].press(forDuration: 1)
            }
            XCTAssert(app.buttons["Ouvrir la boîte"].waitForExistence(timeout: 5))
            sleep(5)
            keep("\(index)a face")
            let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            middle.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)),
                         withVelocity: .slow, thenHoldForDuration: 0.5)
            sleep(1)
            keep("\(index)b tranche")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)),
                       withVelocity: .slow, thenHoldForDuration: 0.5)
            sleep(1)
            keep("\(index)c dos")
            app.buttons["Ouvrir la boîte"].tap()
            XCTAssert(app.buttons["Fermer la boîte"].waitForExistence(timeout: 5))
            sleep(2)
            keep("\(index)d ouverte")
            middle.tap()
            XCTAssert(app.buttons["Ouvrir la boîte"].waitForExistence(timeout: 5))
            app.buttons["Fermer"].tap()
            XCTAssert(app.buttons[game].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["Ouvrir la boîte"].exists)
        }
        // Une envie : la boîte est vide.
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Envie,'")).firstMatch.tap()
        let wish = app.buttons["The Legend of Zelda: Tears of the Kingdom, Nintendo Switch"]
        XCTAssert(wish.waitForExistence(timeout: 5))
        wish.press(forDuration: 1)
        app.buttons["Ouvrir la boîte"].tap()
        sleep(4)
        keep("2d envie")
        // L'ajouter depuis la boîte : la console est déjà choisie, la cartouche apparaît.
        app.buttons["Ajouter à ma collection"].tap()
        XCTAssert(app.buttons["Switch"].waitForExistence(timeout: 5))
        XCTAssert(app.buttons["Switch"].isSelected)
        app.swipeUp()
        app.buttons["Ajouter"].tap()
        XCTAssert(app.buttons["Ajouter à ma collection"].waitForNonExistence(timeout: 5))
        sleep(2)
        keep("2e ajouté")
        app.buttons["Fermer"].tap()
        XCTAssert(wish.waitForNonExistence(timeout: 5))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tout,'")).firstMatch.tap()
        // Un simple toucher ouvre toujours la fiche.
        app.buttons[games[0]].tap()
        XCTAssert(app.buttons["Retour"].waitForExistence(timeout: 10))
        // Deux exemplaires : la fiche demande lequel.
        sleep(3)
        keep("3a fiche")
        app.buttons["Boîte 3D, Elden Ring"].firstMatch.tap()
        let pc = app.buttons["PC (Microsoft Windows), Standard"]
        XCTAssert(pc.waitForExistence(timeout: 5))
        sleep(1)
        keep("3b menu")
        pc.tap()
        XCTAssert(app.buttons["Ouvrir la boîte"].waitForExistence(timeout: 5))
        sleep(4)
        keep("3c boîte")
        app.buttons["Fermer"].tap()
        XCTAssert(app.buttons["Retour"].waitForExistence(timeout: 5))
        app.buttons["Retour"].tap()
        // Un seul exemplaire : la boîte vient tout de suite.
        app.buttons["The Witcher 3: Wild Hunt, PlayStation 5, Fini"].tap()
        XCTAssert(app.buttons["Retour"].waitForExistence(timeout: 10))
        app.buttons["Boîte 3D, The Witcher 3: Wild Hunt"].firstMatch.tap()
        XCTAssert(app.buttons["Ouvrir la boîte"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Ajouter à ma collection"].exists)
        app.buttons["Fermer"].tap()

        // Un jeu qu'on n'a pas, depuis la recherche, finalement ajouté sur une autre console.
        app.buttons["Recherche"].firstMatch.tap()
        type("hades", in: app.textFields["Titre d'un jeu"])
        let hades = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Hades,'")).firstMatch
        XCTAssert(hades.waitForExistence(timeout: 20))
        hades.tap()
        let cover = app.buttons["Boîte 3D, Hades"].firstMatch
        XCTAssert(cover.waitForExistence(timeout: 10))
        sleep(3)
        cover.tap()
        XCTAssert(app.buttons["PlayStation 4"].waitForExistence(timeout: 5))
        app.buttons["PlayStation 4"].tap()
        XCTAssert(app.buttons["Ajouter à ma collection"].waitForExistence(timeout: 5))
        sleep(3)
        keep("4a hades")
        app.buttons["Ajouter à ma collection"].tap()
        XCTAssert(app.buttons["Switch"].waitForExistence(timeout: 5))
        app.buttons["Switch"].tap()
        keep("4b formulaire")
        app.swipeUp()
        app.buttons["Ajouter"].tap()
        XCTAssert(app.buttons["Fermer la boîte"].waitForExistence(timeout: 5))
        sleep(2)
        keep("4c ajouté")
        app.buttons["Fermer"].tap()
        XCTAssert(app.buttons["Modifier l'exemplaire Nintendo Switch"].waitForExistence(timeout: 5))
    }

    /// Elden Ring est en deux exemplaires, PC et PS5.
    @MainActor func testCollectionButton() throws {
        _ = try signIn()
        app.buttons["Collection"].firstMatch.tap()
        let elden = app.buttons["Elden Ring, PlayStation 5, En cours"]
        XCTAssert(elden.waitForExistence(timeout: 20))
        elden.tap()
        let collection = app.scrollViews.buttons["Collection"].firstMatch
        XCTAssert(collection.waitForExistence(timeout: 10))
        sleep(3)
        let ps5 = app.buttons["Modifier l'exemplaire PlayStation 5"], pc = app.buttons["Modifier l'exemplaire PC (Microsoft Windows)"]

        collection.tap()
        XCTAssert(app.alerts.buttons["Ajouter un exemplaire"].waitForExistence(timeout: 5))
        sleep(1)
        keep("f1 deux")
        app.alerts.buttons["Ajouter un exemplaire"].tap()
        XCTAssert(app.staticTexts["Ajouter à ma collection"].waitForExistence(timeout: 5))
        app.staticTexts["Ajouter à ma collection"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        XCTAssert(app.staticTexts["Ajouter à ma collection"].waitForNonExistence(timeout: 5))

        collection.tap()
        app.alerts.buttons["Supprimer un exemplaire"].tap()
        XCTAssert(app.alerts["Lequel supprimer ?"].waitForExistence(timeout: 5))
        sleep(1)
        keep("f2 lequel")
        app.alerts.buttons["PC, Physique, Standard"].tap()
        XCTAssert(pc.waitForNonExistence(timeout: 5))

        collection.tap()
        XCTAssert(app.alerts["Veux-tu le supprimer de ta collection ?"].waitForExistence(timeout: 5))
        sleep(1)
        keep("f3 un seul")
        app.alerts.buttons["Annuler"].tap()
        app.swipeUp()
        XCTAssert(ps5.waitForExistence(timeout: 5))
        app.swipeDown()
        collection.tap()
        app.alerts.buttons["Supprimer"].tap()
        XCTAssert(ps5.waitForNonExistence(timeout: 5))

        // Plus aucun exemplaire : le bouton ajoute.
        collection.tap()
        XCTAssert(app.staticTexts["Ajouter à ma collection"].waitForExistence(timeout: 5))
        sleep(2)
    }

    @MainActor func testCatalog() throws {
        let field = try signIn()
        openStudio(from: field)
        let follow = app.buttons["Suivre FromSoftware"]
        sleep(3)
        keep("d1 studio")
        follow.tap()
        sleep(1)
        XCTAssert(follow.isSelected)
        app.buttons["Tout sélectionner"].tap()
        let add = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ajouter ' AND label ENDSWITH 'à ma collection'")).firstMatch
        XCTAssert(add.waitForExistence(timeout: 5))
        keep("d2 tout")
        add.tap()
        sleep(2)
        keep("d3 lot complet")
        app.swipeDown(velocity: .fast)
        XCTAssert(app.buttons["Tout désélectionner"].waitForExistence(timeout: 5))
        sleep(1)
        app.buttons["Tout désélectionner"].tap()

        // Trois jeux, sur PS5 pour le lot.
        for name in ["Elden Ring Nightreign", "Armored Core VI: Fires of Rubicon", "Sekiro: Shadows Die Twice"] {
            let box = app.buttons["Sélectionner \(name)"]
            for _ in 0..<15 where !(box.exists && box.frame.maxY < app.frame.maxY - 200) { app.swipeUp(velocity: .slow) }
            box.tap()
        }
        keep("d4 trois")
        app.buttons["Ajouter 3 jeux à ma collection"].tap()
        let ps5 = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'PS5 ('")).firstMatch
        XCTAssert(ps5.waitForExistence(timeout: 5))
        ps5.tap()
        app.buttons["Fini"].firstMatch.tap()
        app.swipeUp()
        sleep(1)
        let sekiro = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sekiro'")).allElementsBoundByIndex.last { $0.isHittable }
        sekiro?.tap()
        sleep(1)
        app.swipeUp()
        sleep(1)
        keep("d5 ajuster")
        app.buttons["PS4"].firstMatch.tap()
        sleep(1)
        keep("d6 prêt")
        app.buttons["Ajouter 3 jeux"].tap()
        sleep(3)
        keep("d7 possédés")
        XCTAssertFalse(app.alerts.firstMatch.exists)

        app.buttons["Retour"].tap()
        let franchise = app.buttons["Elden Ring"].firstMatch
        for _ in 0..<3 where !franchise.isHittable { app.swipeUp() }
        franchise.tap()
        XCTAssert(app.buttons["Tout sélectionner"].waitForExistence(timeout: 20))
        sleep(3)
        keep("d8 licence")
        XCTAssertFalse(follow.exists)

        app.terminate()
        app.launch()
        openStudio(from: app.textFields["Titre d'un jeu"])
        sleep(2)
        XCTAssert(follow.isSelected)
    }

    @MainActor func testPlanning() throws {
        _ = try signIn()
        app.buttons["Planning"].firstMatch.tap()
        XCTAssert(app.buttons["Choisir des consoles"].waitForExistence(timeout: 10))
        keep("e1 vide")
        app.buttons["Choisir des consoles"].tap()
        XCTAssert(app.buttons["Nintendo Switch 2"].waitForExistence(timeout: 10))
        app.buttons["Nintendo Switch 2"].tap()
        app.buttons["PlayStation 5"].tap()
        type("dreamcast", in: app.textFields["Nom d'une console"])
        XCTAssert(app.buttons["Dreamcast"].waitForExistence(timeout: 5))
        app.buttons["Effacer"].tap()
        sleep(1)
        keep("e2 suivis")
        app.buttons["Retour"].tap()
        let switch2 = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Nintendo Switch 2' AND label CONTAINS 'suivie'")).firstMatch
        XCTAssert(switch2.waitForExistence(timeout: 40))
        sleep(4)
        keep("e3 planning")

        app.buttons["Filtrer"].tap()
        XCTAssert(app.buttons["Tout le planning"].waitForExistence(timeout: 5))
        keep("e4 filtre")
        app.buttons["Nintendo Switch 2"].firstMatch.tap()
        app.buttons["Terminé"].tap()
        sleep(1)
        let undated = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Date à confirmer'")).firstMatch
        app.buttons["À confirmer"].tap()
        XCTAssert(undated.waitForExistence(timeout: 5))
        sleep(3)
        XCTAssert(undated.isHittable)
        XCTAssertEqual(undated.value as? String, "Ouvert")
        keep("e5 à confirmer")
        app.swipeUp()
        sleep(2)
        keep("e6 ouvert")
    }

    @MainActor func testNews() throws {
        _ = try signIn()
        app.buttons["Nouveautés"].firstMatch.tap()
        let rows = app.scrollViews.buttons.matching(NSPredicate(format: "label CONTAINS '202'"))
        XCTAssert(rows.firstMatch.waitForExistence(timeout: 20))
        sleep(3)
        keep("f1 récentes")
        app.buttons["Tous les genres"].tap()
        XCTAssert(app.buttons["Jeu de rôle"].waitForExistence(timeout: 10))
        app.buttons["Jeu de rôle"].tap()
        app.buttons["Plateforme"].tap()
        keep("f2 genres")
        let save = app.buttons["Enregistrer"]
        if !save.isHittable { app.swipeUp() }
        save.tap()
        XCTAssert(app.buttons["2 genres"].waitForExistence(timeout: 10))
        app.buttons["À venir"].tap()
        sleep(4)
        keep("f3 à venir")
        app.buttons["Toutes les plateformes"].tap()
        XCTAssert(app.buttons["Switch 2"].waitForExistence(timeout: 10))
        app.buttons["Switch 2"].tap()
        keep("f4 plateformes")
        app.buttons["Terminé"].tap()
        sleep(4)
        keep("f5 switch 2")
        for _ in 0..<8 { app.swipeUp(velocity: .fast) }
        sleep(3)
        keep("f6 suite")
        rows.allElementsBoundByIndex.first { $0.isHittable }?.tap()
        XCTAssert(app.scrollViews.buttons["Envie"].waitForExistence(timeout: 10))

        app.terminate()
        app.launch()
        app.buttons["Nouveautés"].firstMatch.tap()
        XCTAssert(app.buttons["2 genres"].waitForExistence(timeout: 10))
        XCTAssert(app.buttons["Switch 2"].exists)
    }

    /// Crée puis supprime demo-nouveau@example.com. Lit le code dans DEMO_MAIL_LOG, la console du backend.
    @MainActor func testOnboardingAndSettings() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let password = environment["DEMO_PASSWORD"], let log = environment["DEMO_MAIL_LOG"] else {
            throw XCTSkip("Réglages de test absents")
        }
        let email = "demo-nouveau@example.com"
        if let size = environment["DEMO_TEXT_SIZE"] {
            app.launchArguments = ["-UIPreferredContentSizeCategoryName", size]
        }
        app.launch()
        XCTAssert(app.buttons["Inscription"].waitForExistence(timeout: 10))
        sleep(1)
        keep("g1 connexion")
        app.buttons["Inscription"].tap()
        type(email, in: app.textFields["E-mail"])
        typeNew(password, in: app.secureTextFields["Mot de passe"])
        reveal(app.buttons["Créer mon compte"]).tap()
        XCTAssert(app.buttons["Passer"].waitForExistence(timeout: 15))
        closePasswordSheet()
        XCTAssert(app.buttons["Jeu de rôle"].waitForExistence(timeout: 10))
        reveal(app.buttons["Jeu de rôle"]).tap()
        sleep(1)
        keep("g2 genres")
        app.buttons["Continuer"].tap()
        XCTAssert(app.buttons["Nintendo Switch 2"].waitForExistence(timeout: 10))
        reveal(app.buttons["Nintendo Switch 2"]).tap()
        sleep(1)
        keep("g3 consoles")
        app.buttons["Terminer"].tap()

        app.buttons["Nouveautés"].firstMatch.tap()
        XCTAssert(app.buttons["1 genre"].waitForExistence(timeout: 15))
        app.buttons["Réglages"].firstMatch.tap()
        XCTAssert(app.staticTexts[email].waitForExistence(timeout: 10)
            || app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", email)).firstMatch.exists)
        keep("g4 réglages")
        app.buttons["À propos"].tap()
        sleep(1)
        keep("g5 à propos")
        app.buttons["Retour"].tap()
        reveal(app.buttons["Me déconnecter"]).tap()
        app.alerts.buttons["Me déconnecter"].tap()

        // Mot de passe oublié, avec le code envoyé par le backend.
        XCTAssert(reveal(app.buttons["Mot de passe oublié"]).waitForExistence(timeout: 10))
        app.buttons["Mot de passe oublié"].tap()
        type(email, in: app.textFields["Adresse du compte"])
        reveal(app.buttons["Envoyer le code"]).tap()
        let field = app.textFields["Code reçu"]
        XCTAssert(field.waitForExistence(timeout: 10))
        sleep(1)
        let mail = try String(contentsOfFile: log, encoding: .utf8)
        let code = try XCTUnwrap(mail.components(separatedBy: "Ton code : ").last).prefix(8)
        type("00000000", in: field)
        typeNew(password + "z", in: app.secureTextFields["Nouveau mot de passe"])
        keep("g6 code")
        reveal(app.buttons["Changer le mot de passe"]).tap()
        XCTAssert(app.staticTexts["Code incorrect ou expiré."].waitForExistence(timeout: 10))
        type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8) + code, in: reveal(field))
        reveal(app.buttons["Changer le mot de passe"]).tap()
        XCTAssert(app.textFields["Titre d'un jeu"].waitForExistence(timeout: 15))
        closePasswordSheet()

        app.buttons["Réglages"].firstMatch.tap()
        reveal(app.buttons["Supprimer mon compte"]).tap()
        sleep(1)
        keep("g7 suppression")
        app.alerts.buttons["Supprimer"].tap()
        XCTAssert(app.buttons["Me connecter"].waitForExistence(timeout: 15))
        type(email, in: app.textFields["E-mail"])
        type(password + "z", in: app.secureTextFields["Mot de passe"])
        reveal(app.buttons["Me connecter"]).tap()
        XCTAssert(app.staticTexts["E-mail ou mot de passe incorrect."].waitForExistence(timeout: 10))
    }

    /// iOS propose un mot de passe robuste à la place du clavier : on referme.
    @MainActor private func typeNew(_ password: String, in field: XCUIElement) {
        field.tap()
        let close = app.buttons.matching(NSPredicate(format: "label IN {'Fermer', 'Close', 'close'}")).firstMatch
        if close.waitForExistence(timeout: 4) {
            close.tap()
            sleep(1)
        } else {
            print("ARBRE", app.debugDescription)
        }
        type(password, in: field)
    }

    @discardableResult
    @MainActor private func reveal(_ element: XCUIElement) -> XCUIElement {
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        return element
    }

    /// Même compte que testCollection. DEMO_SWITCH est un fichier lu par un script qui coupe ou relance le backend.
    @MainActor func testOffline() throws {
        guard let path = ProcessInfo.processInfo.environment["DEMO_SWITCH"] else { throw XCTSkip("Interrupteur absent") }
        func backend(_ state: String) throws {
            try state.write(toFile: path, atomically: true, encoding: .utf8)
            sleep(4)
        }
        _ = try signIn()
        app.buttons["Collection"].firstMatch.tap()
        let elden = app.buttons["Elden Ring, PlayStation 5, En cours"]
        XCTAssert(elden.waitForExistence(timeout: 20))
        elden.tap()
        XCTAssert(app.buttons["FromSoftware"].firstMatch.waitForExistence(timeout: 20))
        sleep(2)

        try backend("off")
        app.swipeUp()
        app.buttons.matching(identifier: "Fini").element(boundBy: 1).tap()
        let bar = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Hors ligne'")).firstMatch
        XCTAssert(bar.waitForExistence(timeout: 10))
        XCTAssertEqual(bar.label, "Hors ligne. 1 modification à envoyer.")
        app.swipeDown()
        app.buttons["Envie"].firstMatch.tap()
        XCTAssert(app.buttons["Xbox One"].waitForExistence(timeout: 5))
        app.buttons["Xbox One"].tap()
        app.buttons["Terminé"].tap()
        sleep(1)
        keep("h1 modifié hors ligne")

        // Redémarrage sans serveur.
        app.terminate()
        app.launch()
        app.buttons["Collection"].firstMatch.tap()
        let done = app.buttons["Elden Ring, PlayStation 5, Fini"]
        XCTAssert(done.waitForExistence(timeout: 10))
        XCTAssert(bar.waitForExistence(timeout: 10))
        XCTAssertEqual(bar.label, "Hors ligne. 2 modifications à envoyer.")
        sleep(2)
        keep("h2 collection hors ligne")
        done.tap()
        XCTAssert(app.buttons["FromSoftware"].firstMatch.waitForExistence(timeout: 10))
        keep("h3 fiche hors ligne")
        app.buttons["Retour"].tap()
        app.buttons["Hollow Knight, Nintendo Switch, En cours"].tap()
        XCTAssert(app.buttons["Réessayer"].waitForExistence(timeout: 10))
        keep("h4 fiche jamais ouverte")

        // Retour du serveur : la file part toute seule.
        try backend("on")
        XCTAssert(bar.waitForNonExistence(timeout: 45))
        app.buttons["Réessayer"].tap()
        XCTAssert(app.buttons["Team Cherry"].firstMatch.waitForExistence(timeout: 20))
        keep("h5 retour")
    }

    @MainActor private func openStudio(from field: XCUIElement) {
        type("elden ring", in: field)
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Elden Ring'")).firstMatch
        XCTAssert(row.waitForExistence(timeout: 20))
        row.tap()
        XCTAssert(app.buttons["FromSoftware"].firstMatch.waitForExistence(timeout: 20))
        sleep(1)
        app.buttons["FromSoftware"].firstMatch.tap()
        XCTAssert(app.buttons["Tout sélectionner"].waitForExistence(timeout: 20))
    }

    /// Démarre l'app, se connecte si besoin et renvoie le champ de recherche.
    @MainActor private func signIn(showsRefusal: Bool = false) throws -> XCUIElement {
        let environment = ProcessInfo.processInfo.environment
        guard let email = environment["DEMO_EMAIL"], let password = environment["DEMO_PASSWORD"] else {
            throw XCTSkip("Compte de test absent")
        }
        // Par exemple UICTContentSizeCategoryAccessibilityL, pour vérifier les grandes tailles.
        if let size = environment["DEMO_TEXT_SIZE"] {
            app.launchArguments = ["-UIPreferredContentSizeCategoryName", size]
        }
        app.launch()
        if app.buttons["Me connecter"].waitForExistence(timeout: 5) {
            type(email, in: app.textFields["E-mail"])
            if showsRefusal {
                type("faux", in: app.secureTextFields["Mot de passe"])
                app.buttons["Me connecter"].tap()
                XCTAssert(app.staticTexts["E-mail ou mot de passe incorrect."].waitForExistence(timeout: 10))
                keep("1 refus")
                type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4), in: app.secureTextFields["Mot de passe"])
            }
            type(password, in: app.secureTextFields["Mot de passe"])
            app.buttons["Me connecter"].tap()
        }

        // L'app s'ouvre sur les Nouveautés : la recherche est le quatrième onglet.
        XCTAssert(app.buttons["Recherche"].firstMatch.waitForExistence(timeout: 10))
        closePasswordSheet()
        app.buttons["Recherche"].firstMatch.tap()
        let field = app.textFields["Titre d'un jeu"]
        XCTAssert(field.waitForExistence(timeout: 10))
        return field
    }

    @MainActor private func closePasswordSheet() {
        // iOS propose d'enregistrer le mot de passe, dans l'app ou au-dessus selon la version.
        let sheets = [app, XCUIApplication(bundleIdentifier: "com.apple.springboard")].map { $0.buttons["Plus tard"] }
        for _ in 0..<8 {
            if let later = sheets.first(where: { $0.exists }) {
                later.tap()
                if later.waitForNonExistence(timeout: 3) { break }
            }
            sleep(1)
        }
        sleep(2)
    }

    @MainActor private func type(_ text: String, in element: XCUIElement) {
        element.tap()
        if !app.keyboards.firstMatch.waitForExistence(timeout: 3) { element.tap() }
        element.typeText(text)
    }

    @MainActor private func keep(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
