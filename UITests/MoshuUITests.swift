import XCTest

@MainActor final class MoshuUITests: XCTestCase {
    private var app: XCUIApplication!
    override func setUp() async throws {
        await MainActor.run {
            continueAfterFailure = false
            app = XCUIApplication()
            app.launchArguments = ["--uitesting"]
            app.launchEnvironment["MOSHU_DISABLE_AUDIO_NETWORK"] = "1"
            app.launch()
        }
    }
    override func tearDown() async throws { await MainActor.run { app.terminate() } }
    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    private func tap(_ name: String) {
        let button = app.buttons[name].firstMatch
        if !button.isHittable { app.swipeUp() }
        XCTAssertTrue(button.waitForExistence(timeout: 5), name)
        button.tap()
    }
    func testFiveTabsWrongAnswerAndRetainedQueue() {
        XCTAssertTrue(app.staticTexts["看单词选释义"].waitForExistence(timeout: 10))
        shot("01-单词")
        tap("不知道，查看解析")
        XCTAssertTrue(app.staticTexts["再记一次"].waitForExistence(timeout: 5))
        shot("02-错题")
        tap("继续，稍后重试")
        for tab in ["阅读", "图表", "词书", "设置"] {
            app.tabBars.buttons[tab].tap()
            XCTAssertTrue(app.navigationBars[tab].waitForExistence(timeout: 5))
            shot("入口-" + tab)
        }
        app.tabBars.buttons["单词"].tap()
        XCTAssertTrue(app.staticTexts["session-progress"].label.contains("已答 1"))
    }
    func testGeneratedReadingTranslationQuizAndWordDetail() {
        app.tabBars.buttons["阅读"].tap()
        tap("生成阅读")
        XCTAssertTrue(app.staticTexts["模拟生成的阅读"].waitForExistence(timeout: 10))
        shot("03-生成阅读")
        tap("中文翻译")
        XCTAssertTrue(app.staticTexts["这是一篇仅用于界面验收的模拟阅读。"].exists)
        tap("查看释义：abbreviate")
        XCTAssertTrue(app.navigationBars["单词详情"].waitForExistence(timeout: 5))
        shot("04-单词详情")
        tap("完成")
        app.swipeUp()
        tap("正确答案")
        XCTAssertTrue(app.staticTexts["回答正确"].firstMatch.waitForExistence(timeout: 5))
        shot("05-理解题")
        app.navigationBars["阅读"].buttons["完成"].tap()
        XCTAssertTrue(app.buttons.containing(.staticText, identifier: "模拟生成的阅读").firstMatch.waitForExistence(timeout: 5))
    }
    func testCardBackPreferencesAndBookSwitch() {
        app.segmentedControls["learning-mode"].buttons["卡片"].tap()
        XCTAssertTrue(app.staticTexts["Apache服务器的性能测试工具"].waitForExistence(timeout: 5))
        shot("06-卡片")
        tap("下一个")
        tap("上一个")
        XCTAssertTrue(app.staticTexts["session-progress"].label.contains("已答 1"))
        app.tabBars.buttons["设置"].tap()
        app.switches["spelling-toggle"].tap()
        app.switches["listening-toggle"].tap()
        app.tabBars.buttons["词书"].tap()
        app.buttons["book-qwerty_ai"].tap()
        XCTAssertTrue(app.navigationBars["单词"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["AI词汇"].waitForExistence(timeout: 5))
        shot("07-切换词书")
    }
    func testListeningAndSpellingRecall() {
        app.terminate()
        app.launchArguments.append("--all-question-types")
        app.launch()
        for _ in 0..<2 { tap("不知道，查看解析"); tap("跳过重试") }
        XCTAssertTrue(app.buttons["播放听音题"].waitForExistence(timeout: 5))
        shot("08-听音")
        tap("不知道，查看解析"); tap("跳过重试")
        let field = app.textFields["spelling-answer"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText("  ABOUT  ")
        shot("09-拼写")
        tap("提交")
        XCTAssertTrue(app.staticTexts["session-progress"].label.contains("正确 1"))
    }
}
