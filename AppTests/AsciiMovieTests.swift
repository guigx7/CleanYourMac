import Foundation
import Testing
@testable import CleanYourMac

@Suite struct AsciiMovieTests {
    private func cleanup() throws -> (Data, AsciiMovie) {
        let url = try #require(AsciiMovie.url(for: .cleanup))
        let data = try Data(contentsOf: url)
        return (data, try #require(AsciiMovie(data: data)))
    }

    @Test func bundledMovieHasEveryStage() throws {
        let (_, movie) = try cleanup()
        #expect(movie.columns == 100 && movie.fps == 24)
        for stage in AsciiStage.allCases {
            let clip = try #require(movie.clips[stage])
            #expect(clip.count > 24)
            #expect(clip.allSatisfy { $0.glyphs.count == movie.columns * movie.rows && $0.glyphs.contains { $0 != 0 } })
        }
    }

    /// O fim de cada ciclo emenda no começo: a troca não é maior que a maior diferença entre quadros vizinhos.
    @Test func loopsHaveNoVisibleJump() throws {
        let (_, movie) = try cleanup()
        for (stage, clip) in movie.clips {
            func changed(_ a: AsciiMovie.Frame, _ b: AsciiMovie.Frame) -> Int { zip(a.glyphs, b.glyphs).filter { $0 != $1 }.count }
            let steps = zip(clip, clip.dropFirst()).map(changed)
            let widest = try #require(steps.max())
            #expect(changed(clip[clip.count - 1], clip[0]) <= widest, "\(stage)")
        }
    }

    @Test func brokenFilesAreRefused() throws {
        let (data, _) = try cleanup()
        #expect(AsciiMovie(data: Data()) == nil)
        #expect(AsciiMovie(data: data.prefix(5000)) == nil)
        #expect(AsciiMovie(data: Data("nada".utf8) + data.dropFirst(4)) == nil)
    }

    @Test func dissolveGoesFromOldToNew() throws {
        let old = AsciiMovie.Frame(glyphs: [UInt8](repeating: 1, count: 1000), colors: [UInt8](repeating: 0, count: 1000))
        let new = AsciiMovie.Frame(glyphs: [UInt8](repeating: 2, count: 1000), colors: [UInt8](repeating: 8, count: 1000))
        #expect(AsciiMovie.dissolve(from: old, to: new, progress: 0) == old)
        #expect(AsciiMovie.dissolve(from: old, to: new, progress: 1) == new)
        let half = AsciiMovie.dissolve(from: old, to: new, progress: 0.5).glyphs.filter { $0 == 2 }.count
        #expect((400...600).contains(half))
    }

    /// Na chegada ao módulo a cena se monta do vazio; entre fases, continua do último quadro dele.
    @Test func scenesComeFromNothingOrFromTheLastFrame() throws {
        let library = AsciiLibrary.shared
        let movie = try #require(library.movie(for: .clutter)), frame = try #require(movie.clips[.idle]?.first)
        #expect(movie.blank.glyphs.count == frame.glyphs.count && movie.blank.glyphs.allSatisfy { $0 == 0 })
        #expect(AsciiMovie.dissolve(from: movie.blank, to: frame, progress: 0) == movie.blank)
        library.remember(frame, of: .clutter)
        #expect(library.lastFrame(of: .clutter) == frame)
        #expect(library.lastFrame(of: .agents) == nil)
    }

    @Test func rasterFitsTheSpaceAndDrawsSomething() throws {
        let (_, movie) = try cleanup()
        let raster = try #require(AsciiRaster(movie: movie, pixels: CGSize(width: 1080, height: 964)))
        let frame = try #require(movie.clips[.idle]?.first)
        let image = try #require(raster.image(frame))
        #expect(image.width <= 1080 && image.height <= 964 && image.width >= 900)
        let bytes = try #require(image.dataProvider?.data as Data?)
        #expect(bytes.contains { $0 > 200 })
        #expect(AsciiRaster(movie: movie, pixels: CGSize(width: 50, height: 50)) == nil)
    }
}
