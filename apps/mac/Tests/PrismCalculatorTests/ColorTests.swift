import Testing
@testable import PrismCalculator

@Suite struct ColorTests {
    @Test(arguments: [
        ("#ff8800", "#FF8800", "rgb(255, 136, 0)", "hsl(32, 100%, 50%)"),
        ("#F80", "#FF8800", "rgb(255, 136, 0)", "hsl(32, 100%, 50%)"),
        ("rgb(255, 136, 0)", "#FF8800", "rgb(255, 136, 0)", "hsl(32, 100%, 50%)"),
        ("rgb(255 136 0)", "#FF8800", "rgb(255, 136, 0)", "hsl(32, 100%, 50%)"),
        ("hsl(32, 100%, 50%)", "#FF8800", "rgb(255, 136, 0)", "hsl(32, 100%, 50%)"),
        ("hsl(-120deg 100% 50%)", "#0000FF", "rgb(0, 0, 255)", "hsl(240, 100%, 50%)"),
        ("#808080", "#808080", "rgb(128, 128, 128)", "hsl(0, 0%, 50%)"),
        ("#ffffff", "#FFFFFF", "rgb(255, 255, 255)", "hsl(0, 0%, 100%)"),
        ("rgba(0, 0, 0, 0.5)", "#00000080", "rgba(0, 0, 0, 0.5)", "hsla(0, 0%, 0%, 0.5)"),
        ("rgb(0 0 0 / 50%)", "#00000080", "rgba(0, 0, 0, 0.5)", "hsla(0, 0%, 0%, 0.5)"),
    ])
    func converts(query: String, hex: String, rgb: String, hsl: String) throws {
        let color = try #require(ColorConversion.parse(query))
        #expect(color.text(.hex) == hex)
        #expect(color.text(.rgb) == rgb)
        #expect(color.text(.hsl) == hsl)
    }

    @Test(arguments: ["", "ff8800", "#ff", "#ff880", "#gg8800", "rgb(256, 0, 0)", "rgb(1, 2)", "rgba(1, 2, 3, 2)", "hsl(10, 120%, 50%)", "color #ff8800", "123456"])
    func ignoresEverythingElse(query: String) {
        #expect(ColorConversion.parse(query) == nil)
        #expect(InstantAnswers.color(query).isEmpty)
    }

    @Test func answersLeadWithTheOtherFormat() {
        let hex = InstantAnswers.color(" #ff8800 ")
        #expect(hex.map(\.id) == ["color:rgb", "color:hsl", "color:swiftui"])
        #expect(hex.map(\.presentation) == [.card, .cell, .cell])
        #expect(hex.last?.copyValue == "Color(red: 1, green: 0.533, blue: 0)")
        #expect(InstantAnswers.color("rgb(255, 136, 0)").map(\.id) == ["color:hex", "color:hsl", "color:swiftui"])
    }
}
