import XCTest
import UIKit

@MainActor
final class VillageTrackerUITests: XCTestCase {
    private let app = XCUIApplication()

    func testCompletionDatesNotificationControlsAndOptionalUpdate() {
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--ui-preview", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        let availableVersion = "1.6.1"
        app.launchEnvironment["VILLAGE_UI_TEST_UPDATE"] = availableVersion
        app.launch()
        XCTAssertTrue(app.buttons["importVillageButton"].waitForExistence(timeout: 20))
        let count = app.staticTexts["scheduledNotificationCount"]
        XCTAssertTrue(count.label.contains("条通知已安排"))
        XCTAssertFalse(app.buttons["测试"].exists)
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "upgrade-")).firstMatch
        XCTAssertTrue(row.label.contains("完成时间"))
        XCTAssertNotNil(row.label.range(of: #"\d{2}-\d{2} \d{2}:\d{2}"#, options: .regularExpression))
        screenshot("1.5.0-01-完成时间")
        app.tabBars.buttons["设置"].tap()
        let test = app.buttons["sendTestNotification"]
        reveal(test)
        XCTAssertTrue(test.exists)
        XCTAssertFalse(app.buttons["5 秒测试通知"].exists)
        XCTAssertFalse(app.buttons["测试冷却提醒"].exists)
        screenshot("1.5.0-02-通知设置")
        let update = app.descendants(matching: .any).matching(identifier: "availableRelease").firstMatch
        reveal(update)
        XCTAssertTrue(update.label.contains(availableVersion))
        XCTAssertTrue(app.buttons["checkReleaseUpdate"].exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        screenshot("1.5.0-03-可选更新")
    }

    func testWidgetSettingsKeepControlsWithoutStandalonePreview() {
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--ui-preview", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        XCTAssertTrue(app.buttons["importVillageButton"].waitForExistence(timeout: 20))

        app.tabBars.buttons["设置"].tap()
        let sharing = app.cells.containing(.staticText, identifier: "小组件共享检查").firstMatch
        reveal(sharing)
        XCTAssertFalse(app.staticTexts["添加小组件与自动化教程"].exists)
        XCTAssertFalse(app.buttons["预览桌面卡片"].exists)
        XCTAssertFalse(app.staticTexts["预览桌面卡片"].exists)
        for label in ["当前桌面账号", "主题与卡片风格", "进度样式"] {
            let control = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
            XCTAssertTrue(control.exists, label)
        }
        screenshot("桌面小组件设置")
        sharing.tap()
        XCTAssertTrue(app.navigationBars["小组件共享检查"].waitForExistence(timeout: 5))
    }

    func testDashboardPotionsAddRemoveAndRestoreOriginalTimes() throws {
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--ui-preview", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        let fixture: [String: Any] = [
            "tag": "#POTIONS", "timestamp": Int(Date().timeIntervalSince1970),
            "buildings": [["data": 1000001, "lvl": 19], ["data": 1000015, "lvl": 1, "cnt": 6],
                          ["data": 1000008, "lvl": 20, "timer": 72000]],
            "units": [["data": 4000053, "lvl": 8, "timer": 260000]],
            "pets": [["data": 73000009, "lvl": 11, "timer": 172800]],
            "heroes2": [["data": 28000005, "lvl": 31, "timer": 36000]]
        ]
        app.launchEnvironment["VILLAGE_UI_TEST_PREVIEW_EXPORT"] = String(decoding: try JSONSerialization.data(withJSONObject: fixture), as: UTF8.self)
        app.launch()
        XCTAssertTrue(app.buttons["importVillageButton"].waitForExistence(timeout: 20))
        let countBefore = app.staticTexts["scheduledNotificationCount"].label
        let potions = [("builderPotion", "1000008_21_buildings_1"),
                       ("researchPotion", "4000053_9_units_1"),
                       ("petPotion", "73000009_12_pets_1")]
        let originals = potions.map { completionDate(app.buttons["upgrade-\($0.1)"]) }
        let builderBase = app.buttons["upgrade-28000005_32_heroes2_1"]
        let builderBaseDate = completionDate(builderBase)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "simulatePotion-")).count, 3)
        for (potion, upgradeID) in potions {
            let index = potions.firstIndex { $0.0 == potion }!
            let row = app.buttons["upgrade-\(upgradeID)"]
            let icon = app.buttons["simulatePotion-\(potion)-#POTIONS"]
            revealTowardsTop(icon)
            XCTAssertGreaterThanOrEqual(icon.frame.width, 44)
            XCTAssertGreaterThanOrEqual(icon.frame.height, 44)
            icon.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.15)).tap()
            let add = app.buttons["addPotion-\(potion)-#POTIONS"]
            let minus = app.buttons["removePotion-\(potion)-#POTIONS"]
            XCTAssertTrue(add.isHittable)
            XCTAssertTrue(minus.isHittable)
            for button in [add, minus] {
                XCTAssertGreaterThanOrEqual(button.frame.width, 44)
                XCTAssertGreaterThanOrEqual(button.frame.height, 44)
            }
            XCTAssertEqual(icon.value as? String, "1 瓶，共 60 分钟")
            let one = completionDate(row)
            XCTAssertNotEqual(one, originals[index])
            XCTAssertTrue(row.label.contains("模拟完成时间"))
            add.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.15)).tap()
            XCTAssertEqual(icon.value as? String, "2 瓶，共 120 分钟")
            XCTAssertNotEqual(completionDate(row), one)
            minus.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.85)).tap()
            XCTAssertEqual(completionDate(row), one)
        }
        XCTAssertEqual(completionDate(builderBase), builderBaseDate)
        XCTAssertEqual(app.staticTexts["scheduledNotificationCount"].label, countBefore)
        screenshot("1.5.0-04-首页三种药水模拟")
        for (index, entry) in potions.enumerated() {
            let minus = app.buttons["removePotion-\(entry.0)-#POTIONS"]
            revealTowardsTop(minus)
            minus.tap()
            XCTAssertEqual(completionDate(app.buttons["upgrade-\(entry.1)"]), originals[index])
            XCTAssertFalse(minus.exists)
        }
        screenshot("1.5.0-05-撤销药水恢复原时间")
        XCTAssertEqual(app.staticTexts["scheduledNotificationCount"].label, countBefore)
        app.buttons["simulatePotion-builderPotion-#POTIONS"].tap()
        app.tabBars.buttons["设置"].tap()
        app.tabBars.buttons["升级"].tap()
        XCTAssertEqual(completionDate(app.buttons["upgrade-\(potions[0].1)"]), originals[0])
        app.buttons["villageActions-#POTIONS"].tap()
        XCTAssertTrue(app.buttons["管理账号"].exists)
        XCTAssertFalse(app.buttons["模拟加速"].exists)
        app.buttons["管理账号"].tap()
        XCTAssertTrue(app.navigationBars["管理账号"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["模拟药水与助手加速"].exists)
        app.buttons["关闭"].tap()
        app.terminate()
        app.launchArguments.insert("--keep-preview-data", at: 2)
        app.launch()
        XCTAssertTrue(app.buttons["importVillageButton"].waitForExistence(timeout: 20))
        for (index, entry) in potions.enumerated() {
            XCTAssertEqual(completionDate(app.buttons["upgrade-\(entry.1)"]), originals[index])
        }
    }

    private func completionDate(_ row: XCUIElement) -> String {
        let label = row.label
        XCTAssertTrue(label.contains("完成时间"), label)
        return label.components(separatedBy: "完成时间 ").last ?? label
    }

    private func revealTowardsTop(_ element: XCUIElement) {
        for _ in 0..<12 {
            if element.isHittable { return }
            app.swipeDown()
        }
        XCTAssertTrue(element.isHittable)
    }

    func testThemePreviewCardSelectsAtItsCenterAndPersists() {
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--ui-preview", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        XCTAssertTrue(app.buttons["importVillageButton"].waitForExistence(timeout: 20))
        app.tabBars.buttons["设置"].tap()
        let themes = app.staticTexts["主题与卡片风格"]
        reveal(themes)
        themes.tap()
        for theme in ["elixir", "clash", "royal", "glass", "mono", "graphite"] {
            let choice = app.buttons["themeChoice-\(theme)"]
            revealPreview(choice)
            XCTAssertTrue(choice.isHittable)
            // The lower part is the actual widget preview, below the title.
            choice.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).tap()
            XCTAssertTrue(waitFor(NSPredicate(format: "value == %@", "已选择"), element: choice))
        }
        screenshot("15-点击预览卡片选择主题")
        app.terminate()
        app.launchArguments.insert("--keep-preview-data", at: 2)
        app.launch()
        XCTAssertTrue(app.buttons["importVillageButton"].waitForExistence(timeout: 20))
        app.tabBars.buttons["设置"].tap()
        reveal(themes)
        themes.tap()
        let graphite = app.buttons["themeChoice-graphite"]
        reveal(graphite)
        XCTAssertEqual(graphite.value as? String, "已选择")
    }

    func testDashboardScrollRemainsInteractive() {
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--ui-preview", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launchEnvironment["VILLAGE_PREVIEW_THEME"] = "graphite"
        app.launch()
        XCTAssertTrue(app.buttons["importVillageButton"].waitForExistence(timeout: 20))
        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric], options: options) {
            app.swipeUp()
            app.swipeDown()
        }
        XCTAssertTrue(app.buttons["importVillageButton"].isHittable)
        let upgrade = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "upgrade-")).firstMatch
        XCTAssertTrue(upgrade.isHittable)
        upgrade.tap()
        XCTAssertTrue(app.buttons["关闭详情"].waitForExistence(timeout: 5))
        screenshot("16-滚动后仍可打开升级详情")
    }

    func testWidgetURLImportsClipboardAndNeverOpensAnUpgrade() throws {
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--reset-test-villages", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launchEnvironment["VILLAGE_UI_TEST_CLIPBOARD"] = try export(age: 3 * 86400)
        app.launch()
        XCTAssertTrue(app.buttons["importVillageButton"].waitForExistence(timeout: 20))
        dismissSystemAlert()
        let syncURL = try XCTUnwrap(URL(string: "rapsvillagetracker://sync"))
        XCUIDevice.shared.system.open(syncURL)
        dismissSystemAlert()
        XCTAssertTrue(app.buttons["syncVillage-#UITEST0001"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["关闭详情"].exists)

        relaunchWithClipboard(try export(age: 0))
        XCTAssertTrue(app.buttons["syncVillage-#UITEST0001"].waitForExistence(timeout: 20))
        let oldURL = try XCTUnwrap(URL(string: "rapsvillagetracker://account?tag=%23UITEST0001&upgrade=1000106_3_buildings_1"))
        XCUIDevice.shared.system.open(oldURL)
        dismissSystemAlert()
        let toast = app.descendants(matching: .any).matching(identifier: "statusToast").firstMatch
        XCTAssertTrue(toast.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["关闭详情"].exists)
        waitForToastToDisappear()

        relaunchWithClipboard(try export(age: 0, tag: "#OTHER01"))
        let recoverURL = try XCTUnwrap(URL(string: "rapsvillagetracker://recover-widgets"))
        XCUIDevice.shared.system.open(recoverURL)
        XCTAssertTrue(toast.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["syncVillage-#UITEST0001"].exists)
        XCTAssertFalse(app.buttons["syncVillage-#OTHER01"].exists)
        waitForToastToDisappear()

        XCUIDevice.shared.system.open(syncURL)
        dismissSystemAlert()
        XCTAssertTrue(app.buttons["syncVillage-#OTHER01"].waitForExistence(timeout: 20))
        waitForToastToDisappear()
        app.buttons["全部"].tap()
        XCTAssertTrue(app.buttons["syncVillage-#UITEST0001"].exists)
        XCTAssertTrue(app.buttons["syncVillage-#OTHER01"].exists)

        for text in ["not village json", ""] {
            relaunchWithClipboard(text)
            XCUIDevice.shared.system.open(syncURL)
            dismissSystemAlert()
            XCTAssertTrue(toast.waitForExistence(timeout: 10))
            XCTAssertFalse(app.buttons["关闭详情"].exists)
            XCTAssertFalse(app.navigationBars["添加村庄"].exists)
            XCTAssertTrue(app.buttons["syncVillage-#OTHER01"].exists)
            waitForToastToDisappear()
        }

        app.terminate()
        app.launchEnvironment.removeValue(forKey: "VILLAGE_UI_TEST_CLIPBOARD")
        UIPasteboard.general.string = try export(age: 0, tag: "#COLDSTART")
        app.open(syncURL)
        dismissSystemAlert()
        XCTAssertTrue(app.buttons["syncVillage-#COLDSTART"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["关闭详情"].exists)
        screenshot("17-点击小组件读取剪贴板")
    }

    private func revealPreview(_ choice: XCUIElement) {
        for _ in 0..<14 {
            let exists = choice.exists
            let previewY = exists ? choice.frame.minY + choice.frame.height * 0.72 : .infinity
            if exists, choice.isHittable, previewY > 150, previewY < app.frame.maxY - 80 { return }
            let downward = previewY < 150
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: downward ? 0.35 : 0.65))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: downward ? 0.60 : 0.40))
            from.press(forDuration: 0.1, thenDragTo: to)
        }
    }

    func testQuietHoursCooldownAndSettingsPreviews() throws {
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--ui-preview", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launchEnvironment["VILLAGE_PREVIEW_THEME"] = "elixir"
        app.launch()
        XCTAssertTrue(app.buttons["importVillageButton"].waitForExistence(timeout: 20))
        for kind in ["clockTower", "apprentice", "assistant"] {
            let cooldown = app.descendants(matching: .any).matching(identifier: "cooldown-\(kind)").firstMatch
            XCTAssertTrue(cooldown.exists)
            XCTAssertFalse(cooldown.label.contains("天"))
            XCTAssertLessThan(cooldown.frame.height, 50)
        }
        screenshot("11-首页冷却单行预览")
        app.tabBars.buttons["设置"].tap()
        let quietToggle = app.switches["quietHoursEnabled"]
        reveal(quietToggle)
        XCTAssertEqual(quietToggle.value as? String, "1")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "quietHoursStart").firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "quietHoursEnd").firstMatch.exists)
        screenshot("12-自定义免打扰预览")
        quietToggle.switches.firstMatch.tap()
        app.terminate()
        app.launchArguments.insert("--keep-preview-data", at: 2)
        app.launch()
        XCTAssertTrue(app.buttons["importVillageButton"].waitForExistence(timeout: 20))
        app.tabBars.buttons["设置"].tap()
        reveal(quietToggle)
        XCTAssertEqual(quietToggle.value as? String, "0")
        let sharing = app.cells.containing(.staticText, identifier: "小组件共享检查").firstMatch
        reveal(sharing)
        sharing.tap()
        XCTAssertTrue(app.navigationBars["小组件共享检查"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["LCSign 重签检查"].exists)
        screenshot("13-共享检查精简预览")
        app.navigationBars.buttons.firstMatch.tap()
        let about = app.staticTexts["关于"]
        reveal(about)
        XCTAssertFalse(app.staticTexts["游戏更新后怎么办"].exists)
        screenshot("14-关于页面精简预览")
    }

    func testAllThemeAppPreviews() {
        continueAfterFailure = false
        for theme in ["elixir", "clash", "royal", "glass", "mono", "graphite"] {
            app.launchArguments = ["--ui-testing", "--ui-preview", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
            app.launchEnvironment["VILLAGE_PREVIEW_THEME"] = theme
            app.launch()
            XCTAssertTrue(app.buttons["importVillageButton"].waitForExistence(timeout: 20))
            screenshot("theme-app-\(theme)")
            app.terminate()
        }
    }

    private func reveal(_ element: XCUIElement) {
        for _ in 0..<8 {
            if element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }

    func testBoostHeadersAndExtraWorkSlots() throws {
        continueAfterFailure = false
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(export(age: 0, tag: "#BOOSTTEST").utf8)) as? [String: Any])
        var buildings = try XCTUnwrap(object["buildings"] as? [[String: Any]])
        buildings[1]["cnt"] = 5
        buildings.append(["data": 1000064, "lvl": 1])
        buildings.append(["data": 1000008, "lvl": 20, "timer": 86400, "goblin": 1])
        object["buildings"] = buildings
        object["units"] = [["data": 4000053, "lvl": 8, "timer": 185029], ["data": 4000000, "lvl": 10, "timer": 86400, "goblin": 1]]
        object["pets"] = [["data": 73000009, "lvl": 11, "timer": 155100]]
        object["boosts"] = ["builder_boost": 1800, "builder_consumable": 3600, "lab_boost": 1800,
                             "lab_consumable": 3600, "pet_boost": 1800, "clocktower_boost": 600, "clocktower_cooldown": 3600]
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launchEnvironment["VILLAGE_UI_TEST_CLIPBOARD"] = String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
        app.launch()
        XCTAssertTrue(app.buttons["importVillageButton"].waitForExistence(timeout: 20))
        dismissSystemAlert()
        app.buttons["importVillageButton"].tap()
        XCTAssertTrue(app.buttons["pasteVillageClipboard"].waitForExistence(timeout: 5))
        app.buttons["pasteVillageClipboard"].tap()
        dismissSystemAlert()
        XCTAssertTrue(app.buttons["syncVillage-#BOOSTTEST"].waitForExistence(timeout: 15))
        waitForToastToDisappear()
        XCTAssertTrue(app.staticTexts["空闲 0 / 7"].exists)
        XCTAssertTrue(app.staticTexts["空闲 0 / 2"].exists)
        XCTAssertFalse(app.staticTexts["含活动 1"].exists)
        for (category, kind, name) in [("builder", "builderPotion", "建筑工人药水"),
                                        ("builder", "builderBite", "建筑工人大餐"),
                                        ("lab", "researchPotion", "研究药水"),
                                        ("lab", "studySoup", "研究浓汤")] {
            assertBoostHeader(category: category, kind: kind, title: name)
        }
        screenshot("06-药水大餐倒计时与工位")
        app.swipeUp()
        screenshot("07-战宠与时光钟楼倒计时")
        assertBoostHeader(category: "pets", kind: "petPotion", title: "战宠药水")
        assertBoostHeader(category: "bb", kind: "clockTower", title: "时光钟楼")
        assertBoostHeader(category: "starlab", kind: "clockTower", title: "时光钟楼")
    }

    private func assertBoostHeader(category: String, kind: String, title: String) {
        // Query the combined title/countdown element directly. A text-containing
        // query also matches its descendants and double-counts Clock Tower labels.
        let header = app.descendants(matching: .any)
            .matching(identifier: "boostHeader-\(category)-#BOOSTTEST|\(kind)").firstMatch
        XCTAssertTrue(header.exists, "Missing boost in \(category): \(title)")
        XCTAssertTrue(header.label.contains(title))
        XCTAssertTrue(header.label.contains("秒"), "Missing countdown: \(header.label)")
        XCTAssertFalse(header.label.contains("天"), "Boost countdown should use hours: \(header.label)")
        let categoryTitle = app.descendants(matching: .any)
            .matching(identifier: "upgradeCategory-\(category)-#BOOSTTEST").firstMatch
        XCTAssertGreaterThanOrEqual(header.frame.minY, categoryTitle.frame.maxY,
                                    "Boost must appear below its category title")
    }

    func testDirectClipboardImportSyncAndAppearance() throws {
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--reset-test-villages", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        addUIInterruptionMonitor(withDescription: "系统授权") { alert in
            for title in ["允许粘贴", "Allow Paste", "允许", "Allow", "好", "OK"] where alert.buttons[title].exists {
                alert.buttons[title].tap()
                return true
            }
            return false
        }
        app.launchEnvironment["VILLAGE_UI_TEST_CLIPBOARD"] = try export(age: 3 * 86400)
        app.launch()
        XCTAssertTrue(app.buttons["importVillageButton"].waitForExistence(timeout: 20))
        dismissSystemAlert()
        app.buttons["importVillageButton"].tap()
        XCTAssertTrue(app.buttons["pasteVillageClipboard"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.textViews["villageJSONEditor"].exists)
        screenshot("01-添加村庄-浅色")
        app.buttons["pasteVillageClipboard"].tap()
        dismissSystemAlert()
        let sync = app.buttons["syncVillage-#UITEST0001"]
        XCTAssertTrue(sync.waitForExistence(timeout: 15))
        waitUntilEnabled(sync)
        XCTAssertFalse(app.textViews["villageJSONEditor"].exists)
        XCTAssertFalse(app.navigationBars["添加村庄"].exists)

        relaunchWithClipboard(try export(age: 0))
        XCTAssertTrue(sync.waitForExistence(timeout: 15))
        sync.tap()
        dismissSystemAlert()
        waitUntilEnabled(sync)
        waitForToastToDisappear()
        XCTAssertTrue(app.buttons["upgrade-1000106_3_buildings_1"].isHittable)
        XCTAssertTrue(app.buttons["upgrade-1000107_1_buildings_2"].isHittable)
        screenshot("02-首页-浅色")

        relaunchWithClipboard(try export(age: 0, tag: "#OTHER01"))
        XCTAssertTrue(sync.waitForExistence(timeout: 15))
        sync.tap()
        dismissSystemAlert()
        waitUntilEnabled(sync)
        XCTAssertTrue(sync.exists)
        XCTAssertFalse(app.buttons["syncVillage-#OTHER01"].exists)
        XCTAssertFalse(app.navigationBars["添加村庄"].exists)
        waitForToastToDisappear()

        app.tabBars.buttons["设置"].tap()
        let follows = app.switches["followSystemAppearance"]
        XCTAssertTrue(follows.waitForExistence(timeout: 5))
        XCTAssertEqual(follows.value as? String, "1")
        screenshot("03-设置-跟随系统")
        follows.switches.firstMatch.tap()
        let appearance = app.segmentedControls["manualAppearance"]
        XCTAssertTrue(appearance.waitForExistence(timeout: 5))
        appearance.buttons["深色"].tap()
        app.tabBars.buttons["升级"].tap()
        screenshot("04-首页-手动深色")

        app.terminate()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        XCTAssertTrue(sync.waitForExistence(timeout: 15))
        app.tabBars.buttons["设置"].tap()
        XCTAssertTrue(appearance.waitForExistence(timeout: 5))
        XCTAssertTrue(appearance.buttons["深色"].isSelected)
        follows.switches.firstMatch.tap()
        XCTAssertTrue(waitFor(NSPredicate(format: "exists == false"), element: appearance))
        XCTAssertEqual(follows.value as? String, "1")
        app.tabBars.buttons["升级"].tap()
        screenshot("05-首页-恢复跟随系统")
    }

    func testVillageNameFeedbackAndPersistenceFromBothSettingsEntrances() {
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--ui-preview", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launchEnvironment["VILLAGE_UI_TEST_PREVIEW_EXPORT"] = #"{"tag":"HOME","buildings":[{"data":1000008,"lvl":2,"timer":86400}]}"#
        app.launch()
        let actions = app.descendants(matching: .any).matching(identifier: "villageActions-#HOME").firstMatch
        XCTAssertTrue(actions.waitForExistence(timeout: 20))
        actions.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let manage = app.buttons["管理账号"]
        XCTAssertTrue(manage.waitForExistence(timeout: 8))
        manage.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5))
        app.buttons["保存名称"].tap()
        XCTAssertTrue(app.staticTexts["村庄名称不能为空。"].waitForExistence(timeout: 3))
        field.tap()
        field.typeText("  2468  ")
        app.buttons["保存名称"].tap()
        let saved = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "已保存村庄名称")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 3))
        XCTAssertEqual(field.value as? String, "2468")
        app.buttons["关闭"].tap()
        XCTAssertTrue(waitFor(NSPredicate(format: "exists == false"), element: field))
        app.terminate()

        app.launchArguments.insert("--keep-preview-data", at: 2)
        app.launch()
        XCTAssertTrue(app.staticTexts["2468"].waitForExistence(timeout: 20))
        app.tabBars.buttons["设置"].tap()
        let account = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "#HOME")).firstMatch
        reveal(account)
        account.tap()
        app.buttons["恢复自动名称"].tap()
        let restored = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "已恢复自动名称")).firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 3))
        XCTAssertEqual(field.value as? String, "#HOME")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["#HOME"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["upgrade-1000008_3_buildings_1"].exists)
    }

    func testAccountNotificationManagement() throws {
        app.launchArguments = ["--ui-testing", "--ui-preview", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()

        let manageButton = app.buttons["manageNotifications-#DEMO0001"]
        let syncButton = app.buttons["syncVillage-#DEMO0001"]
        XCTAssertTrue(manageButton.waitForExistence(timeout: 20))
        XCTAssertTrue(syncButton.exists)
        screenshot("01-首页-管理通知按钮")

        manageButton.tap()
        let helperToggle = app.switches["toggleHelperCooldowns"]
        let clockToggle = app.switches["toggleClockTowerCooldown"]
        let bbToggle = app.switches["toggleBuilderBaseUpgrades"]
        XCTAssertTrue(helperToggle.waitForExistence(timeout: 10))
        XCTAssertTrue(clockToggle.exists)
        XCTAssertTrue(bbToggle.exists)
        XCTAssertEqual(helperToggle.value as? String, "1")
        XCTAssertEqual(clockToggle.value as? String, "1")
        XCTAssertEqual(bbToggle.value as? String, "1")
        screenshot("02-管理通知弹窗-默认全开")

        helperToggle.switches.firstMatch.tap()
        bbToggle.switches.firstMatch.tap()
        XCTAssertTrue(waitFor(NSPredicate(format: "value == '0'"), element: helperToggle))
        XCTAssertTrue(waitFor(NSPredicate(format: "value == '0'"), element: bbToggle))
        XCTAssertEqual(clockToggle.value as? String, "1")
        screenshot("03-管理通知弹窗-自定义开关")

        app.buttons["完成"].tap()
        XCTAssertTrue(waitFor(NSPredicate(format: "exists == false"), element: helperToggle))
        screenshot("04-首页-部分通知已关闭")

        app.terminate()
        app.launchArguments.insert("--keep-preview-data", at: 2)
        app.launch()
        XCTAssertTrue(app.buttons["manageNotifications-#DEMO0001"].waitForExistence(timeout: 20))
        app.buttons["manageNotifications-#DEMO0001"].tap()
        XCTAssertTrue(app.switches["toggleHelperCooldowns"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.switches["toggleHelperCooldowns"].value as? String, "0")
        XCTAssertEqual(app.switches["toggleClockTowerCooldown"].value as? String, "1")
        XCTAssertEqual(app.switches["toggleBuilderBaseUpgrades"].value as? String, "0")
    }

    func testHotUpdateBannerAndApply() throws {
        app.launchArguments = ["--ui-testing", "--ui-preview", "--ui-preview-hot-update", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        if let iconURL = ProcessInfo.processInfo.environment["VILLAGE_UI_TEST_HOT_ICON_URL"] {
            app.launchEnvironment["VILLAGE_UI_TEST_HOT_ICON_URL"] = iconURL
        }
        app.launch()

        let banner = app.descendants(matching: .any).matching(identifier: "hotUpdateBanner").firstMatch
        let applyButton = app.buttons["applyHotUpdateButton"]
        XCTAssertTrue(banner.waitForExistence(timeout: 20))
        XCTAssertTrue(applyButton.exists)
        screenshot("01-首页-热更新提示")

        applyButton.tap()
        XCTAssertTrue(waitFor(NSPredicate(format: "exists == false"), element: applyButton, timeout: 15))
        sleep(1)
        screenshot("02-首页-热更新已应用")
    }

    private func dismissSystemAlert() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.exists {
            for title in ["允许粘贴", "Allow Paste", "允许", "Allow", "好", "OK"] where alert.buttons[title].exists {
                alert.buttons[title].tap()
                return
            }
        }
    }
    private func relaunchWithClipboard(_ text: String) {
        app.terminate()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launchEnvironment["VILLAGE_UI_TEST_CLIPBOARD"] = text
        app.launch()
    }
    private func waitUntilEnabled(_ element: XCUIElement) {
        XCTAssertTrue(waitFor(NSPredicate(format: "enabled == true"), element: element, timeout: 30))
    }
    private func waitForToastToDisappear() {
        let toast = app.descendants(matching: .any).matching(identifier: "statusToast").firstMatch
        _ = waitFor(NSPredicate(format: "exists == false"), element: toast)
    }
    private func waitFor(_ predicate: NSPredicate, element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: timeout) == .completed
    }
    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    private func export(age: Int, tag: String = "#UITEST0001") throws -> String {
        let timestamp = Int(Date().timeIntervalSince1970) - age
        let buildings: [[String: Any]] = [
            ["data": 1000001, "lvl": 19], ["data": 1000015, "lvl": 1, "cnt": 6],
            ["data": 1000106, "lvl": 2, "timer": 131152 + age],
            ["data": 1000108, "lvl": 0, "timer": 362295 + age],
            ["data": 1000107, "lvl": 0, "timer": 398008 + age],
            ["data": 1000027, "lvl": 11, "timer": 495431 + age],
            ["data": 1000108, "lvl": 0, "timer": 505077 + age],
            ["data": 1000107, "lvl": 0, "timer": 608871 + age]
        ]
        let object: [String: Any] = [
            "tag": tag, "timestamp": timestamp, "buildings": buildings,
            "units": [["data": 4000053, "lvl": 8, "timer": 185029 + age]],
            "pets": [["data": 73000009, "lvl": 11, "timer": 1551 + age]],
            "buildings2": [["data": 1000039, "lvl": 8], ["data": 1000045, "lvl": 8, "timer": 140529 + age]],
            "heroes2": [["data": 28000005, "lvl": 31, "timer": 171000 + age]],
            "units2": [["data": 4000031, "lvl": 18, "timer": 200000 + age]],
            "boosts": ["clocktower_cooldown": 3600 + age],
            "helpers": [["data": 93000000, "lvl": 8, "helper_cooldown": 0], ["data": 93000001, "lvl": 4, "helper_cooldown": 46200 + age]]
        ]
        return String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
    }
}
