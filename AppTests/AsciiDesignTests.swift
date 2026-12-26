import AppKit
import Testing
import CleanYourMacCore
@testable import CleanYourMac

@MainActor
@Suite struct AsciiDesignTests {
    @Test func fontsAreBundled() {
        for name in ["GeistMono-Regular", "GeistMono-Medium", "GeistMono-SemiBold", "GeistMono-Bold", "Jersey15-Regular"] {
            #expect(NSFont(name: name, size: 12)?.fontName == name)
        }
    }

    @Test func iconsFillTheGrid() {
        for art in PixelArt.allCases {
            #expect(art.rows.count == 13 && art.rows.allSatisfy { $0.count == 13 }, "\(art)")
        }
    }

    /// Todo símbolo que o app ou o Core usa tem desenho próprio (o `doc` é só para documentos).
    @Test func symbolsHaveTheirOwnArt() {
        let used = GroupID.allCases.map(\.symbol) + MaintenanceTaskID.allCases.map(\.symbol)
            + AgentsFlowModel.Section.allCases.map(\.symbol) + AppsFlowModel.Section.allCases.map(\.symbol)
            + PerformanceFlowModel.Section.allCases.map(\.symbol) + ClutterCategory.allCases.map(\.symbol)
        for symbol in used where !symbol.hasPrefix("doc") {
            #expect(PixelArt(symbol: symbol) != .doc, "\(symbol)")
        }
        #expect(PixelArt(symbol: "arrow.triangle.branch") == .branch)
        #expect(PixelArt(symbol: "doc.on.doc.fill") == .photos)
        #expect(PixelArt(symbol: "doc.text") == .doc)
    }

    @Test func everyModuleHasAScene() throws {
        for module in AppModule.allCases {
            let url = try #require(AsciiMovie.url(for: module), "\(module)")
            let data = try Data(contentsOf: url)
            let movie = try #require(AsciiMovie(data: data), "\(module)")
            #expect(Set(movie.clips.keys) == Set(AsciiStage.allCases))
        }
    }

    @Test func scrambleSettlesOnTheText() {
        let text = "Lupa de Espaço"
        #expect(Scramble.text(text, progress: 1) == text)
        let mixed = Scramble.text(text, progress: 0.3)
        #expect(mixed != text && mixed.count == text.count)
        #expect(mixed.enumerated().filter { $0.element == " " }.map(\.offset) == [4, 7])
    }

    @Test func barCellsAlwaysFit() {
        #expect(AsciiBar.cells(value: 0, marked: 0, count: 20) == (0, 0, 20))
        #expect(AsciiBar.cells(value: 0.001, marked: 0, count: 20) == (1, 0, 19))
        #expect(AsciiBar.cells(value: 0.5, marked: 0.1, count: 20) == (8, 2, 10))
        #expect(AsciiBar.cells(value: 3, marked: 9, count: 20) == (0, 20, 0))
        #expect(AsciiBar.cells(value: .nan, marked: 0, count: 20) == (0, 0, 20))
    }
}
