import XCTest
import UIKit

@MainActor final class MoshuUITests: XCTestCase {
    private var app: XCUIApplication!
    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication(); app.launchArguments = ["--uitesting"]
        app.launchEnvironment["MOSHU_DISABLE_AUDIO_NETWORK"] = "1"; app.launch()
        XCTAssertTrue(app.staticTexts["question-prompt"].waitForExistence(timeout: 10))
    }
    override func tearDown() async throws { app.terminate() }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func assertPaperAppearance(dark: Bool, file: StaticString = #filePath, line: UInt = #line) {
        guard let image = app.screenshot().image.cgImage else {
            XCTFail("Screenshot must contain image data", file: file, line: line)
            return
        }
        let scale = CGFloat(image.width) / app.frame.width
        // Sample the unobstructed paper inside the app, below the status bar.
        guard let sample = image.cropping(to: CGRect(x: 8 * scale, y: 100 * scale, width: 1, height: 1)) else {
            XCTFail("Paper sample must be inside the screenshot", file: file, line: line)
            return
        }
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(sample, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        XCTAssertEqual(pixel[0] < 128, dark, "Rendered paper must match the requested appearance", file: file, line: line)
    }
    private func tap(_ name: String) { let button = app.buttons[name].firstMatch; XCTAssertTrue(button.waitForExistence(timeout: 5), name); if !button.isHittable { app.swipeUp() }; button.tap() }
    private func tab(_ name: String) { tap("tab-" + name) }
    private func answerWrong(correctLabel: String = "Apache服务器") {
        let options = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "answer-")).allElementsBoundByIndex
        let wrong = options.first { !$0.label.contains(correctLabel) }!
        wrong.tap(); XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
    }
    private func turnCardPage(forward: Bool) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        let end = start.withOffset(CGVector(dx: 0, dy: forward ? -260 : 260))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0.05)
        Thread.sleep(forTimeInterval: 0.9)
    }
    func testFiveTabsWrongAnswerAndRetainedQueue() {
        shot("01-单词")
        answerWrong()
        XCTAssertFalse(app.descendants(matching: .any)["learning-meta-line"].exists)
        XCTAssertTrue(app.staticTexts["question-prompt"].exists)
        tap("切换到卡片"); XCTAssertTrue(app.staticTexts["question-prompt"].exists); tap("切换到选择题")
        tap("收藏"); XCTAssertTrue(app.buttons["已收藏"].exists)
        tap("移出本轮"); XCTAssertTrue(app.alerts["移除该词？"].waitForExistence(timeout: 5)); tap("取消")
        shot("02-错题"); tap("继续")
        let prompt = app.staticTexts["question-prompt"].label
        for name in ["阅读", "图表", "词书", "设置"] { tab(name); XCTAssertTrue(app.staticTexts["page-title"].firstMatch.waitForExistence(timeout: 5)); shot("入口-" + name) }
        tab("单词"); XCTAssertEqual(app.staticTexts["question-prompt"].label, prompt)
        XCTAssertFalse(app.segmentedControls["learning-mode"].exists)
        XCTAssertFalse(app.buttons["不知道，查看解析"].exists)
    }
    func testGeneratedReadingTranslationQuizAndWordList() {
        tab("阅读"); tap("选择目标词并生成")
        XCTAssertTrue(app.staticTexts["选择目标词"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tab-单词"].exists)
        tap("生成阅读 · 3 词")
        XCTAssertTrue(app.buttons["开始阅读"].waitForExistence(timeout: 15)); shot("03-生成阅读")
        tap("开始阅读"); XCTAssertTrue(app.staticTexts["模拟生成的阅读"].waitForExistence(timeout: 5))
        tap("article-word-abbreviate")
        XCTAssertTrue(app.staticTexts["abbreviate"].waitForExistence(timeout: 5)); shot("04-单词释义")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        tap("翻译"); XCTAssertTrue(app.staticTexts["这是一篇仅用于界面验收的模拟阅读。"].exists)
        tap("生词表"); XCTAssertTrue(app.staticTexts["本篇生词"].waitForExistence(timeout: 5)); XCTAssertTrue(app.staticTexts["abbreviate"].exists); shot("04-生词表")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.34)).press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        XCTAssertTrue(app.buttons["返回"].firstMatch.isHittable)
        let answer = app.buttons["reading-answer-0-0"]
        for _ in 0..<3 { if answer.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(answer.waitForExistence(timeout: 5)); answer.tap(); shot("05-理解题")
        tap("返回"); XCTAssertTrue(app.buttons["阅读 模拟生成的阅读"].waitForExistence(timeout: 5))
    }
    func testCardBackPreferencesAndBookSwitch() {
        tap("切换到卡片"); XCTAssertTrue(app.staticTexts["Apache服务器的性能测试工具"].waitForExistence(timeout: 5)); shot("06-卡片")
        let first = app.staticTexts["question-prompt"].label
        app.swipeUp()
        let advanced = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", first), object: app.staticTexts["question-prompt"])
        XCTAssertEqual(XCTWaiter.wait(for: [advanced], timeout: 5), .completed)
        app.swipeDown()
        let returned = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", first), object: app.staticTexts["question-prompt"])
        XCTAssertEqual(XCTWaiter.wait(for: [returned], timeout: 5), .completed)
        tab("设置"); app.switches["spelling-toggle"].tap(); app.switches["listening-toggle"].tap()
        XCTAssertEqual(app.switches["spelling-toggle"].value as? String, "1"); XCTAssertEqual(app.switches["listening-toggle"].value as? String, "1")
        tab("词书")
        let search = app.textFields["book-search"]; search.tap(); search.typeText("AI词汇\n")
        tap("book-qwerty_ai")
        let selectedBook = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: app.buttons["切换到选择题"])
        XCTAssertEqual(XCTWaiter.wait(for: [selectedBook], timeout: 5), .completed); shot("07-切换词书")
        tab("词书"); XCTAssertTrue(app.buttons["当前词书：AI词汇"].waitForExistence(timeout: 5))
    }
    func testListeningAndSpellingRecall() {
        app.terminate(); app.launchArguments.append("--all-question-types"); app.launch()
        let meta = app.descendants(matching: .any)["learning-meta-line"].firstMatch
        for next in [2, 3] {
            app.buttons["answer-0"].tap()
            if app.buttons["继续"].waitForExistence(timeout: 1) { tap("继续") }
            let advanced = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", "第 \(next) 张"), object: meta)
            XCTAssertEqual(XCTWaiter.wait(for: [advanced], timeout: 5), .completed)
        }
        XCTAssertTrue(app.staticTexts["点击播放发音"].waitForExistence(timeout: 5)); shot("08-听音")
        app.buttons["answer-0"].tap(); if app.buttons["继续"].waitForExistence(timeout: 1) { tap("继续") }
        let field = app.textFields["spelling-answer"]; XCTAssertTrue(field.waitForExistence(timeout: 5)); field.tap(); field.typeText("  ABOUT  ")
        XCTAssertGreaterThan(meta.frame.minY, app.buttons["确认"].frame.maxY)
        shot("09-拼写"); tap("确认")
        XCTAssertTrue(app.staticTexts["question-prompt"].waitForExistence(timeout: 5)); XCTAssertFalse(app.staticTexts["正确答案"].exists)
    }
    func testAISetupPresetsValidationAndDiscard() {
        app.terminate(); app.launchArguments.append("--without-ai"); app.launch()
        tab("阅读"); XCTAssertTrue(app.buttons["配置 AI 阅读"].waitForExistence(timeout: 5)); XCTAssertFalse(app.staticTexts["阅读记录"].exists)
        tap("配置 AI 阅读"); tap("验证并保存")
        XCTAssertTrue(app.staticTexts["请输入 API Key"].waitForExistence(timeout: 5)); shot("10-AI配置")
        tap("ai-provider-selector"); app.buttons.containing(.staticText, identifier: "OpenAI").firstMatch.tap()
        XCTAssertEqual(app.textFields["ai-model"].value as? String, "gpt-5-mini")
        tap("ai-advanced-toggle"); app.swipeUp()
        XCTAssertTrue(app.textFields["ai-base-url"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["ai-base-url"].value as? String, "https://api.openai.com/v1")
        tap("返回"); XCTAssertTrue(app.alerts["放弃未保存的更改？"].waitForExistence(timeout: 5)); tap("继续编辑")
        tap("返回"); tap("放弃更改")
        XCTAssertTrue(app.buttons["配置 AI 阅读"].waitForExistence(timeout: 5))
    }

    func testPaperChromeStatisticsSelectionAndClearCancellation() {
        for name in ["单词", "阅读", "图表", "词书", "设置"] {
            let button = app.buttons["tab-" + name]
            XCTAssertEqual(button.frame.height, 72, accuracy: 1)
            XCTAssertLessThan(button.frame.maxY, app.frame.maxY - 20, "Footer content must exclude the home-indicator area")
        }
        tab("图表")
        XCTAssertFalse(app.buttons["返回"].exists)
        let title = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@", "page-title", "图表")).firstMatch
        XCTAssertTrue(title.isHittable)
        XCTAssertEqual(title.frame.minX, 24, accuracy: 1)
        let day = app.staticTexts["statistics-selected-day"]
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        let latest = day.label
        tap("前一天"); XCTAssertNotEqual(day.label, latest)
        tap("后一天"); XCTAssertEqual(day.label, latest)
        tap("时长"); XCTAssertTrue(day.label.contains("分钟")); shot("11-图表选日时长")
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["每列一周 · 周一在上，周日在下"].isHittable, "The chart must not swallow vertical page scrolling")
        shot("12-学习节奏")
        tab("设置"); tap("clear-learning-data")
        XCTAssertTrue(app.alerts["清理学习数据"].waitForExistence(timeout: 5))
        shot("13-清理确认"); tap("取消")
        app.swipeUp(); shot("14-关于与版本")
        tab("阅读")
        XCTAssertTrue(app.buttons["阅读 离线阅读夹具"].waitForExistence(timeout: 5), "Cancel must preserve reading history")
    }

    func testCategoriesAndSettingsRemainReachableAboveFooter() {
        tab("词书")
        let general = app.buttons["category-综合"]
        XCTAssertTrue(general.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(general.frame.maxX, app.frame.maxX - 20, "Default-size categories must fit without cutting 综合")
        general.tap()
        XCTAssertTrue(general.isSelected)
        shot("15-完整分类胶囊")
        tab("设置")
        app.swipeUp()
        app.swipeUp()
        let sources = app.buttons.containing(.staticText, identifier: "数据与开源来源").firstMatch
        XCTAssertTrue(sources.isHittable)
        XCTAssertLessThan(sources.frame.maxY, app.buttons["tab-设置"].frame.minY)
        XCTAssertTrue(app.staticTexts["墨书 · 本地优先背单词"].isHittable)
        shot("16-设置完整底部")
    }

    func testSystemReducedTransparencyFallback() {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.activate()
        let reduced = settings.switches.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "降低透明度", "Reduce Transparency")).firstMatch
        if !reduced.exists {
            let accessibility = settings.buttons["com.apple.settings.accessibility"]
            if accessibility.exists { accessibility.tap() }
            let display = settings.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "显示与文字大小", "Display & Text Size")).firstMatch
            if display.exists { display.tap() }
        }
        XCTAssertTrue(reduced.waitForExistence(timeout: 5))
        guard reduced.exists else { return }
        let original = reduced.value as? String
        // Settings exposes the whole label row as the switch's AX frame.
        // Its center is inert; target the control at the row's trailing edge.
        if original != "1" { reduced.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap() }
        defer {
            settings.activate()
            if original != "1", reduced.value as? String == "1" { reduced.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap() }
            let restored = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", original ?? "0"), object: reduced)
            XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 5), .completed)
            app.activate()
        }
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: reduced)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 5), .completed)
        app.activate()
        XCTAssertTrue(app.buttons["answer-0"].waitForExistence(timeout: 5))
        shot("17-系统降低透明度")
    }

    func testLongCardDefinitionWrapsWithoutTruncation() {
        app.terminate()
        app.launchArguments.append("--long-card")
        app.launch()
        XCTAssertTrue(app.staticTexts["aboveboard"].waitForExistence(timeout: 5))
        // displayMeaning now uses CJK punctuation and puts each part of speech on its own line.
        let definition = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "adv. 光明正大地，率直地")).firstMatch
        XCTAssertTrue(definition.isHittable)
        XCTAssertGreaterThan(definition.frame.height, 30, "The complete definition needs multiple lines at the default phone width")
        XCTAssertLessThan(definition.frame.maxY, app.buttons["tab-单词"].frame.minY)
        shot("18-长释义完整换行")
    }

    /// Records the switching states for design review: mode switch, correct
    /// advance, wrong-answer correction, and the card page turn.
    func testTransitionReviewWalkthrough() {
        let device = XCUIDevice.shared
        let originalAppearance = device.appearance
        device.appearance = .light
        defer { device.appearance = originalAppearance }
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["question-prompt"].waitForExistence(timeout: 5))
        assertPaperAppearance(dark: false)
        transitionWalkthrough()
    }

    func testDarkTransitionReviewWalkthrough() {
        let device = XCUIDevice.shared
        let originalAppearance = device.appearance
        device.appearance = .dark
        defer { device.appearance = originalAppearance }
        app.terminate()
        app.launch()
        XCTAssertEqual(device.appearance, .dark)
        XCTAssertTrue(app.staticTexts["question-prompt"].waitForExistence(timeout: 5))
        assertPaperAppearance(dark: true)
        transitionWalkthrough()
    }

    private func transitionWalkthrough() {
        shot("t0-四选一")
        let promptY = app.staticTexts["question-prompt"].frame.midY
        tap("切换到卡片"); Thread.sleep(forTimeInterval: 1.0); shot("t1-卡片")
        XCTAssertEqual(app.staticTexts["question-prompt"].frame.midY, promptY, accuracy: 12)
        tap("切换到选择题"); Thread.sleep(forTimeInterval: 1.0); shot("t2-回到选择题")
        let correct = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "answer-")).allElementsBoundByIndex
            .first { $0.label.contains("Apache服务器") }!
        correct.tap(); Thread.sleep(forTimeInterval: 1.6); shot("t3-答对后下一题")
        // Next item may be a Chinese prompt; word-header locking applies to EN word surfaces, not every kind.
        XCTAssertTrue(app.staticTexts["question-prompt"].waitForExistence(timeout: 3))
        answerWrong(correctLabel: "able"); Thread.sleep(forTimeInterval: 0.8); shot("t4-纠偏页")
        XCTAssertTrue(app.staticTexts["reveal-meaning"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["刚才选错"].exists)
        XCTAssertFalse(app.staticTexts["正确答案"].exists)
        XCTAssertFalse(app.buttons["继续"].label.contains("↑"))
        tap("继续"); Thread.sleep(forTimeInterval: 0.8); shot("t5-纠偏后")
        tap("切换到卡片"); Thread.sleep(forTimeInterval: 0.8)
        let beforeSwipe = app.staticTexts["question-prompt"].label
        turnCardPage(forward: true); shot("t6-滑动后下一张")
        XCTAssertNotEqual(app.staticTexts["question-prompt"].label, beforeSwipe)
        turnCardPage(forward: false); shot("t7-回看")
        XCTAssertEqual(app.staticTexts["question-prompt"].label, beforeSwipe)
    }

    func testCardEdgeAndShortDragDoNotAdvance() {
        tap("切换到卡片")
        let prompt = app.staticTexts["question-prompt"]
        let original = prompt.label
        app.swipeDown()
        XCTAssertEqual(prompt.label, original, "The first page resists a backward turn")
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.48))
        let end = start.withOffset(CGVector(dx: 0, dy: -18))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        XCTAssertEqual(prompt.label, original, "A short adjustment must settle without turning")
        turnCardPage(forward: true)
        XCTAssertNotEqual(prompt.label, original)
    }

    func testModeSwitchAnswersAndCorrectionKeepOneFlow() {
        let meta = app.descendants(matching: .any)["learning-meta-line"].firstMatch
        XCTAssertTrue(meta.waitForExistence(timeout: 5))
        XCTAssertEqual(meta.value as? String, "队列第 1 张，当前共 16 张")
        // Quiz -> card -> quiz keeps the same word and the same footer position.
        let frame = meta.frame
        tap("切换到卡片")
        XCTAssertEqual(app.staticTexts["question-prompt"].label, "ab")
        XCTAssertEqual(meta.frame, frame)
        tap("切换到选择题")
        XCTAssertEqual(app.staticTexts["question-prompt"].label, "ab")
        XCTAssertEqual(meta.frame, frame)
        // A correct choice advances the queue without leaving a stale footer.
        let correct = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "answer-")).allElementsBoundByIndex
            .first { $0.label.contains("Apache服务器") }!
        correct.tap()
        let next = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", "第 2 张"), object: meta)
        XCTAssertEqual(XCTWaiter().wait(for: [next], timeout: 6), .completed)
        // A wrong choice must stop at the correction page, where the footer is gone.
        answerWrong(correctLabel: "able")
        XCTAssertTrue(app.staticTexts["reveal-meaning"].waitForExistence(timeout: 3))
        XCTAssertFalse(meta.exists, "The correction page has no queue footer")
        tap("继续")
        XCTAssertTrue(app.staticTexts["question-prompt"].waitForExistence(timeout: 5))
        XCTAssertTrue(meta.waitForExistence(timeout: 5))
        XCTAssertEqual(meta.frame, frame, "The footer must return to the same baseline")
    }

    func testMetaLineRemainsStableAndClearOfAnswers() {
        let meta = app.descendants(matching: .any)["learning-meta-line"].firstMatch
        XCTAssertTrue(meta.waitForExistence(timeout: 5))
        XCTAssertEqual(meta.label, "掌握程度：新词")
        XCTAssertEqual(meta.value as? String, "队列第 1 张，当前共 16 张")
        let initialFrame = meta.frame
        let started = Date()
        for checkpoint in [0, 8, 18] {
            let remaining = Double(checkpoint) - Date().timeIntervalSince(started)
            if remaining > 0 { Thread.sleep(forTimeInterval: remaining) }
            XCTAssertEqual(meta.label, "掌握程度：新词")
            XCTAssertEqual(meta.value as? String, "队列第 1 张，当前共 16 张")
            XCTAssertEqual(meta.frame, initialFrame)
            XCTAssertLessThanOrEqual(meta.frame.maxY, app.buttons["tab-单词"].frame.minY)
            XCTAssertGreaterThan(meta.frame.minY, app.buttons["answer-3"].frame.maxY)
            shot("19-四选一页脚-\(checkpoint)秒")
        }
        tap("切换到卡片")
        XCTAssertTrue(meta.isHittable)
        XCTAssertEqual(meta.label, "掌握程度：新词")
        XCTAssertEqual(meta.value as? String, "队列第 1 张，当前共 16 张")
        XCTAssertEqual(meta.frame, initialFrame)
        shot("20-卡片页脚")
        app.swipeUp()
        let advanced = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", "第 2 张"), object: meta)
        XCTAssertEqual(XCTWaiter.wait(for: [advanced], timeout: 5), .completed)
        app.swipeDown()
        // Existing backtracking inserts a retry at the current queue index.
        // It revisits the word without rewinding the queue's numerical position.
        let restored = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "ab"), object: app.staticTexts["question-prompt"])
        XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 5), .completed)
        XCTAssertEqual(meta.value as? String, "队列第 2 张，当前共 17 张")
    }

}
