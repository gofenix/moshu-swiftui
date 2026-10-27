import XCTest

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
    private func tap(_ name: String) { let button = app.buttons[name].firstMatch; XCTAssertTrue(button.waitForExistence(timeout: 5), name); if !button.isHittable { app.swipeUp() }; button.tap() }
    private func tab(_ name: String) { tap("tab-" + name) }
    private func answerWrong() {
        let options = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "answer-")).allElementsBoundByIndex
        let wrong = options.first { !$0.label.contains("Apache服务器") }!
        wrong.tap(); XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
    }
    func testFiveTabsWrongAnswerAndRetainedQueue() {
        shot("01-单词")
        answerWrong()
        XCTAssertTrue(app.staticTexts["正确答案"].exists)
        tap("切换到卡片"); XCTAssertTrue(app.staticTexts["正确答案"].exists); tap("切换到选择题")
        tap("加入收藏"); XCTAssertTrue(app.buttons["已收藏"].exists)
        tap("移除该词"); XCTAssertTrue(app.alerts["移除该词？"].waitForExistence(timeout: 5)); tap("取消")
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
        for _ in 0..<2 { app.buttons["answer-0"].tap(); if app.buttons["继续"].waitForExistence(timeout: 1) { tap("继续") } }
        XCTAssertTrue(app.staticTexts["点击播放发音"].waitForExistence(timeout: 5)); shot("08-听音")
        app.buttons["answer-0"].tap(); if app.buttons["继续"].waitForExistence(timeout: 1) { tap("继续") }
        let field = app.textFields["spelling-answer"]; XCTAssertTrue(field.waitForExistence(timeout: 5)); field.tap(); field.typeText("  ABOUT  "); shot("09-拼写"); tap("确认")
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
            XCTAssertEqual(button.frame.height, 80, accuracy: 1)
            XCTAssertLessThan(button.frame.maxY, app.frame.maxY - 20, "Footer content must exclude the home-indicator area")
        }
        tab("图表")
        XCTAssertFalse(app.buttons["返回"].exists)
        let title = app.staticTexts["page-title"].firstMatch
        XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 1)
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

}
