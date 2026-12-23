import Foundation
import Testing
@testable import CleanYourMacCore

@Suite struct FolderSizerTests {
    /// Mesma conta do `FileSizer`: tamanho alocado, sem seguir links e com cada hard link contado uma vez.
    @Test func folderSizerMatchesFileSizer() {
        let fx = FixtureTree()
        fx.file("wt/a.bin", bytes: 10_000)
        fx.file("wt/sub/São Paulo/b.bin", bytes: 70_000)
        fx.file("fora/grande.bin", bytes: 900_000)
        let original = fx.file("wt/sub/c.bin", bytes: 50_000)
        fx.hardlink("wt/outra/c2.bin", to: original)
        fx.symlink("wt/link", to: fx.url("fora"))
        fx.dir("wt/vazia")
        let expected = FileSizer(mode: .allocated).allocatedSize(of: fx.url("wt"))
        #expect(expected > 130_000 && expected < 900_000)
        #expect(FolderSizer.allocatedSize(of: fx.url("wt")) == expected)
        #expect(FolderSizer.allocatedSize(of: fx.url("nao-existe")) == 0)
    }
}
