import Foundation
import Observation
import CleanYourMacCore

protocol AgentsScanning: Sendable {
    func run() -> AsyncThrowingStream<AgentsScanEvent, Error>
}

extension AgentsScan: AgentsScanning {}

protocol AgentsRemoving: Sendable {
    /// Resultado por id do alvo.
    func remove(_ targets: [AgentsTarget], mode: RemovalMode) async -> [String: Result<Void, CleanFailure>]
}

extension AgentsRemover: AgentsRemoving {}

/// Máquina de estados de Agentes de IA: Intro → Análise → Resultados ⇄ Gerenciador → Remoção → Concluído.
@MainActor @Observable
final class AgentsFlowModel {
    enum Phase: Equatable {
        case intro, scanning, results, nothingFound, removing
        case done(Outcome)
    }

    enum Section: String, CaseIterable, Hashable { case worktrees, sessions }

    struct Outcome: Equatable {
        var removed: Int
        var freed: Int64
        /// id da sessão ou caminho da pasta → motivo
        var failed: [String: String]
        var mode: RemovalMode = .trash
        /// Repositórios com worktree removida inteira: o git ainda guarda o registro delas.
        var repositories: [String] = []
    }

    private(set) var phase: Phase = .intro
    private(set) var report: AgentsReport? { didSet { index(); measureSelection() } }
    private(set) var scanStep: String?
    var managerOpen = false
    var section: Section = .worktrees
    /// Estado mostrado na lista de worktrees; `nil` mostra todas.
    var statusFilter: WorktreeStatus?
    private(set) var selection: Set<String> = [] { didSet { measureSelection() } }
    /// Marcados e o tamanho deles: a recriável de uma worktree marcada inteira não conta à parte.
    private(set) var selectedCount = 0
    private(set) var selectedSize: Int64 = 0
    /// Ids que o usuário desmarcou à mão: o "Limpar" do cartão não os marca de novo. Marcar outra vez tira daqui.
    private(set) var deselectedByUser: Set<String> = []
    /// Ids marcáveis do relatório (caminho da recriável, worktree inteira ou sessão).
    @ObservationIgnored private var knownIDs: Set<String> = []
    /// O Lixo é o padrão a cada confirmação; a escolha não fica guardada.
    var confirmingRemoval = false { didSet { if confirmingRemoval, !oldValue { removalMode = .trash } } }
    var removalMode: RemovalMode = .trash

    private let scan: any AgentsScanning
    private let remover: any AgentsRemoving
    let dryRun: Bool
    private var task: Task<Void, Never>?

    init(scan: any AgentsScanning, remover: any AgentsRemoving, dryRun: Bool = false) {
        self.scan = scan
        self.remover = remover
        self.dryRun = dryRun
    }

    // MARK: - Análise

    func start() {
        task?.cancel()
        phase = .scanning
        report = nil
        scanStep = nil
        selection = []
        deselectedByUser = []
        let stream = scan.run()
        task = Task {
            do {
                for try await event in stream {
                    // Parar (ou outra análise) cancela esta: evento que já estava na fila não vale mais.
                    guard !Task.isCancelled else { break }
                    switch event {
                    case .progress(let step): scanStep = step
                    case .finished(let r):
                        report = r
                        phase = r.isEmpty ? .nothingFound : .results
                    }
                }
            } catch {
                if phase == .scanning { phase = .intro }
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        phase = .intro
    }

    /// Voltar dos Resultados para a Intro sem analisar de novo.
    func back() {
        task?.cancel()
        task = nil
        managerOpen = false
        confirmingRemoval = false
        selection = []
        deselectedByUser = []
        phase = .intro
    }

    func restart() {
        managerOpen = false
        start()
    }

    private func index() {
        guard let report else { knownIDs = []; return }
        knownIDs = Set(report.worktrees.flatMap { e in e.items.map(\.url.path) + (e.wholeID.map { [$0] } ?? []) } + report.sessions.map(\.id))
    }

    private func measureSelection() {
        let targets = selection.isEmpty ? [] : report?.targets(for: selection) ?? []
        selectedCount = targets.count
        selectedSize = targets.reduce(0) { $0 + $1.size }
    }

    // MARK: - Gerenciador

    /// Com `autoselect` (cartão), marca os ids dos cartões da seção; sem (revisar tudo), a seleção fica como está.
    func openManager(_ section: Section, autoselect: Bool = false) {
        self.section = section
        statusFilter = nil
        if autoselect { selection.formUnion(tileIDs(section)) }
        managerOpen = true
    }

    func closeManager() { managerOpen = false }

    /// "Revisar" do cartão das encerradas: abre só elas, sem marcar nada.
    func openFinished() {
        // Nada fica marcado de antes, escondido pelo filtro.
        selection = []
        openManager(.worktrees)
        statusFilter = .finished
    }

    private var finished: [WorktreeEntry] { (report?.worktrees ?? []).filter { $0.wholeID != nil } }

    /// Encerradas sem nada que só exista nelas; as outras a pessoa marca uma a uma.
    var easyFinishedIDs: Set<String> { Set(finished.filter { $0.inspection?.onlyHere.isEmpty == true }.compactMap(\.wholeID)) }

    func selectFinished() { setAll(Array(easyFinishedIDs), selected: true) }

    /// Worktrees marcadas para sair inteiras.
    var selectedWorktrees: [WorktreeEntry] { finished.filter { $0.wholeID.map(selection.contains) ?? false } }

    private func tileIDs(_ section: Section) -> Set<String> {
        guard let report else { return [] }
        var ids = Set<String>()
        for tile in report.tiles {
            switch (section, tile.kind) {
            case (.worktrees, .worktrees), (.sessions, .sessions): ids.formUnion(tile.ids)
            default: break
            }
        }
        return ids
    }

    func isSelected(_ id: String) -> Bool { selection.contains(id) }

    func toggle(_ id: String) {
        if selection.contains(id) {
            selection.remove(id)
            deselectedByUser.insert(id)
        } else {
            selection.insert(id)
            deselectedByUser.remove(id)
        }
    }

    func setAll(_ ids: [String], selected: Bool) {
        if selected {
            selection.formUnion(ids)
            deselectedByUser.subtract(ids)
        } else {
            selection.subtract(ids)
            deselectedByUser.formUnion(ids)
        }
    }

    func clearSelection() {
        deselectedByUser.formUnion(selection)
        selection = []
    }

    /// "Limpar" de um cartão: marca os ids dele (já só os seguros) menos os que o usuário desmarcou à mão, e pede a
    /// confirmação; quem remove é `confirmRemoval`. Sem nada a marcar, a seleção fica como está.
    func cleanTile(_ tile: AgentsTile) {
        let ids = tile.ids.subtracting(deselectedByUser)
        guard !ids.isEmpty else { return }
        selection = ids
        confirmingRemoval = true
    }

    var canRemove: Bool { selectedCount > 0 }

    /// Pastas `node_modules` marcadas (fora das worktrees que saem inteiras) e em quantas worktrees.
    var selectedNodeModules: (folders: Int, worktrees: Int) {
        let counts = (report?.worktrees ?? []).filter { !($0.wholeID.map(selection.contains) ?? false) }
            .map { $0.items.filter { $0.name == "node_modules" && selection.contains($0.url.path) }.count }.filter { $0 > 0 }
        return (counts.reduce(0, +), counts.count)
    }

    /// Quantas pastas de build a confirmação nomeia.
    static let confirmListLimit = 8

    /// Pastas marcadas que não são `node_modules`, como `<worktree>/<caminho relativo>`, na ordem do relatório: as
    /// primeiras `confirmListLimit` e quantas sobram ("e mais N"). A confirmação mostra o que sai além das dependências.
    var selectedBuildFolders: (names: [String], more: Int) {
        guard let report else { return ([], 0) }
        var names: [String] = []
        for e in report.worktrees where !(e.wholeID.map(selection.contains) ?? false) {
            let root = e.worktree.url.path
            for item in e.items where item.name != "node_modules" && selection.contains(item.url.path) {
                let path = item.url.path
                let rel = path.hasPrefix(root + "/") ? String(path.dropFirst(root.count + 1)) : path
                names.append(e.worktree.url.lastPathComponent + "/" + rel)
            }
        }
        return (Array(names.prefix(Self.confirmListLimit)), max(0, names.count - Self.confirmListLimit))
    }

    // MARK: - Remoção

    func requestRemoval() {
        guard canRemove else { return }
        confirmingRemoval = true
    }

    func confirmRemoval() {
        confirmingRemoval = false
        guard canRemove, let report else { return }
        let mode = removalMode
        let targets = report.targets(for: selection)
        managerOpen = false
        phase = .removing
        task = Task {
            var repositories = Set<String>()
            var removed = Set<String>(), failed: [String: String] = [:], freed: Int64 = 0
            let results = await remover.remove(targets, mode: mode)
            for t in targets {
                switch results[t.id] ?? .failure(.cancelled) {
                case .success:
                    removed.insert(t.id)
                    freed += t.size
                    if case .worktree(let wt, _) = t.kind, let repo = wt.repo { repositories.insert(repo.path) }
                case .failure(let e): failed[t.id] = e.reason
                }
            }
            // Fora da lista o que saiu (na simulação também, para o fluxo seguir igual).
            self.report = report.removing(removed)
            selection = selection.subtracting(removed).intersection(knownIDs)
            phase = .done(Outcome(removed: removed.count, freed: freed, failed: failed, mode: mode, repositories: repositories.sorted()))
        }
    }

    /// "Revisar Mais Itens": volta ao Gerenciador com o que sobrou.
    func reviewMore() {
        guard let report else { return }
        if report.isEmpty {
            phase = .nothingFound
            return
        }
        phase = .results
        statusFilter = nil
        managerOpen = true
    }
}

/// Monta o fluxo de produção. Debug: `CYM_DRY_RUN=0` desliga a simulação.
@MainActor
enum AgentsEnvironment {
    static func makeModel() -> AgentsFlowModel {
        #if DEBUG
        let dryRun = ProcessInfo.processInfo.environment["CYM_DRY_RUN"] != "0"
        if ProcessInfo.processInfo.environment["CYM_AGENTS_DEMO"] == "1" {
            return AgentsFlowModel(scan: AgentsDemoScan(), remover: AgentsRemover(dryRun: true, log: .standard), dryRun: true)
        }
        #else
        let dryRun = false
        #endif
        return AgentsFlowModel(scan: AgentsScan(), remover: AgentsRemover(dryRun: dryRun, log: .standard), dryRun: dryRun)
    }
}
