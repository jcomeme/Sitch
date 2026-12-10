import CoreGraphics
import Foundation
import Testing
@testable import SitchCore

// Test spec: claude_docs/arrow-length-scaling-setting-test.md (IDs T-01…T-20).

private func arrow(_ a: CGPoint, _ b: CGPoint, width: CGFloat, scales: Bool) -> ArrowAnnotation {
    let ar = ArrowAnnotation()
    ar.a = a; ar.b = b
    ar.strokeWidth = width
    ar.scalesWithLength = scales
    return ar
}

private func horizontal(_ length: CGFloat, width: CGFloat, scales: Bool) -> ArrowAnnotation {
    arrow(CGPoint(x: 100, y: 100), CGPoint(x: 100 + length, y: 100), width: width, scales: scales)
}

private func solidImage(_ w: Int, _ h: Int) -> CGImage {
    let ctx = Draw.makeContext(width: w, height: h)!
    ctx.setFillColor(RGBAColor.white.cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    return ctx.makeImage()!
}

// MARK: - Effective width (S2-1, S3)

@Test func t01_newArrowFlagIsOff() {
    #expect(ArrowAnnotation().scalesWithLength == false)
}

@Test func t02_offIgnoresLength() {
    for len: CGFloat in [30, 150, 1000] {
        #expect(horizontal(len, width: 20, scales: false).effectiveWidth == 20)
    }
}

@Test func t03_offFloorsAtTwo() {
    #expect(horizontal(150, width: 1, scales: false).effectiveWidth == 2)
}

@Test func t04_onAtReferenceLengthEqualsWidth() {
    #expect(horizontal(150, width: 20, scales: true).effectiveWidth == 20)
}

@Test func t05_onScalesBetweenLimits() {
    #expect(horizontal(300, width: 20, scales: true).effectiveWidth == 40)
}

@Test func t06_onClampsAtHalf() {
    #expect(horizontal(75, width: 20, scales: true).effectiveWidth == 10)
    #expect(horizontal(30, width: 20, scales: true).effectiveWidth == 10)
}

@Test func t07_onClampsAtFourTimes() {
    #expect(horizontal(600, width: 20, scales: true).effectiveWidth == 80)
    #expect(horizontal(1000, width: 20, scales: true).effectiveWidth == 80)
}

@Test func t08_onFloorsAtTwo() {
    #expect(horizontal(30, width: 2, scales: true).effectiveWidth == 2)
}

@Test func t20_onUsesDiagonalLength() {
    let ar = arrow(CGPoint(x: 0, y: 0), CGPoint(x: 180, y: 240), width: 20, scales: true)
    #expect(abs(ar.effectiveWidth - 40) < 1e-9)
}

@Test func t09_offBoundsMarginIndependentOfLength() {
    let long = horizontal(1000, width: 20, scales: false)
    let short = horizontal(150, width: 20, scales: false)
    // Margin = how far the box reaches past the tail (both tails sit at x = 100).
    #expect(100 - long.bounds.minX == 100 - short.bounds.minX)
}

@Test func t10_onBoundsMatchOffAtEffectiveWidth() {
    let a = horizontal(1000, width: 20, scales: true)
    let b = horizontal(1000, width: 80, scales: false)
    #expect(a.bounds == b.bounds)
}

@Test func t11_onHitTestMatchesOffAtEffectiveWidth() {
    let a = horizontal(1000, width: 20, scales: true)
    let b = horizontal(1000, width: 80, scales: false)
    let c = horizontal(1000, width: 20, scales: false)
    let p = CGPoint(x: 600, y: 150)  // 50 px off the segment's midpoint
    #expect(a.hitTest(p) == b.hitTest(p))
    #expect(a.hitTest(p))
    #expect(!c.hitTest(p))
}

// MARK: - Flag carry-over (S2-4, S2-5)

@Test func t12_cloneCarriesFlag() throws {
    let on = try #require(horizontal(300, width: 20, scales: true).clone() as? ArrowAnnotation)
    #expect(on.scalesWithLength == true)
    let off = try #require(horizontal(300, width: 20, scales: false).clone() as? ArrowAnnotation)
    #expect(off.scalesWithLength == false)
}

@Test func t13_undoRedoKeepFlag() throws {
    let doc = Document(base: solidImage(10, 10))
    doc.add(horizontal(300, width: 20, scales: true))
    doc.add(LineAnnotation())
    doc.undo()
    let afterUndo = try #require(doc.annotations.first as? ArrowAnnotation)
    #expect(afterUndo.scalesWithLength == true)
    doc.redo()
    let afterRedo = try #require(doc.annotations.first as? ArrowAnnotation)
    #expect(afterRedo.scalesWithLength == true)
}

@Test func t14_editsKeepFlag() {
    let ar = horizontal(300, width: 20, scales: true)
    ar.moveHandle(1, to: CGPoint(x: 700, y: 300))
    ar.move(by: CGVector(dx: 10, dy: 10))
    ar.strokeWidth = 30
    #expect(ar.scalesWithLength == true)
}

// MARK: - Settings (S1) and demo document (S2-6)

@Test func t15_settingDefaultsOff() {
    #expect(AppSettings().arrowScalesWithLength == false)
}

private func withTempSettings(_ body: (URL) throws -> Void) rethrows {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    try body(dir.appendingPathComponent("settings.json"))
}

@Test func t16_settingRoundTripsOn() {
    withTempSettings { url in
        var s = AppSettings()
        s.arrowScalesWithLength = true
        SettingsStore.save(s, to: url)
        #expect(SettingsStore.load(from: url).settings.arrowScalesWithLength == true)
    }
}

@Test func t17_missingKeyDefaultsOff() throws {
    try withTempSettings { url in
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"theme":"Light"}"#.utf8).write(to: url)
        let s = SettingsStore.load(from: url).settings
        #expect(s.arrowScalesWithLength == false && s.theme == "Light")
    }
}

@Test func t18_mistypedKeyDefaultsOff() throws {
    try withTempSettings { url in
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"theme":"Light","arrowScalesWithLength":"yes"}"#.utf8).write(to: url)
        let s = SettingsStore.load(from: url).settings
        #expect(s.arrowScalesWithLength == false && s.theme == "Light")
    }
}

@Test func t19_demoArrowsAreOff() {
    let arrows = DemoDocument.annotations().compactMap { $0 as? ArrowAnnotation }
    #expect(!arrows.isEmpty)
    #expect(arrows.allSatisfy { !$0.scalesWithLength })
}
