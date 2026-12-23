# v0.7 Worktrees encerradas — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** classificar as worktrees e permitir remover inteiras as encerradas, pelo Lixo ou em definitivo.

**Architecture:** o `GitTool` coleta fatos sem escrever no repositório; o `WorktreeClassifier`, puro, decide o estado. O
relatório ganha cartão e alvos de worktree inteira; o `AgentsRemover` refaz a inspeção e aplica o modo escolhido.

**Tech Stack:** Swift 6, Swift Testing, SwiftUI, git das Command Line Tools, libproc.

**Spec:** `docs/superpowers/specs/2026-12-23-cleanyourmac-v07-worktrees-encerradas-design.md`

## Global Constraints

- macOS 14+, Swift 6 strict, sem dependências, sem APIs privadas, sem rede.
- A análise não escreve em nenhum repositório. Encerrada exige 7 dias (604 800 s) sem atividade.
- Bases: `<remoto>/HEAD`, `main`, `master`, `develop`, `dev`. Na dúvida, nunca "encerrada".
- O Lixo é o padrão a cada confirmação. Textos em pt-BR e en em `App/Resources/Strings.tsv`.
- Teste real só com itens `io.github.guigx7.cymtest`. Sem push nem release sem o ok do usuário.

## Review Focus

1. `.env` criado entre a análise e o clique: recusa (Task 5).
2. Servidor aberto na worktree depois da análise: recusa (Task 5).
3. Dois repositórios com worktrees de mesmo nome: alvos distintos pelo caminho (Task 4).
4. Modo permanente com link para fora da worktree: o destino do link fica intacto (Task 5).
5. Pasta e `node_modules` dela marcados juntos: um só alvo, tamanho contado uma vez (Task 4).

---

### Task 1: Análise mais rápida

**Files:** Modify `Core/Sources/CleanYourMacCore/Agents/{RebuildableFinder,WorktreeFinder,AgentsReport}.swift`; Test `Core/Tests/CleanYourMacCoreTests/Agents/{RebuildableFinderTests,WorktreeFinderTests}.swift`

**Interfaces:** Produces `enum FolderSizer { static func allocatedSize(of: URL) -> Int64 }` em `Agents/FolderSizer.swift`.

- [ ] Teste `folderSizerMatchesFileSizer`: árvore com subpastas, link simbólico e hard link; resultado igual ao de `FileSizer(mode: .allocated)`.
- [ ] Rodar com `swift test --package-path Core --filter folderSizer` e ver falhar.
- [ ] Implementar com `SpaceScanner` (`getattrlistbulk`), usar em `RebuildableFinder.entry` e processar até 4 worktrees em paralelo, mantendo a ordem e o cancelamento.
- [ ] Em `findRepos`, trocar `resourceValues` por `lstat`; consultar `isPackage` só em nomes com extensão.
- [ ] Rodar os testes de Agents, medir `cym agents` em Release (meta: 60 s) e fazer commit.

### Task 2: Fatos do git sem escrita

**Files:** Modify `Cleaning/Commands.swift`, `Agents/GitTool.swift`; Test `Agents/GitFactsTests.swift` (git real em `FixtureTree`)

**Interfaces:** Produces
- `CommandRunner.run(_:_:environment:timeout:) -> (status: Int32, output: String)?`, com stdout separado do stderr
- `GitTool.bases(in: URL) -> [String]?`; `containment(of: String, in: String, worktree: URL) -> GitContainment` (`.ancestor`, `.sameContent`, `.no`, `.unknown`)
- `GitTool.localOnlyCommits(in: URL) -> Int?`; `headReachable(in: URL) -> Bool?`; `hasHiddenChanges(in: URL) -> Bool?`; `ignoredEntries(in: URL) -> [String]?`; `head(in: URL) -> (sha: String, date: Date)?`

- [ ] Testes: merge comum `.ancestor`; squash com base avançada `.sameContent`; trabalho fora da base `.no`; conflito `.unknown`; commit local conta 1; detached solto `false`; `assume-unchanged` `true`; `.env` e `São Paulo/` listados.
- [ ] Teste `inspectionWritesNothing`: nomes, tamanhos e datas de tudo em `.git` iguais antes e depois.
- [ ] Ver falhar, implementar (objetos do `merge-tree` em pasta temporária, `GIT_NO_LAZY_FETCH=1`, limite de 20 s), ver passar e fazer commit.

### Task 3: Classificador e inspeção

**Files:** Create `Agents/WorktreeClassifier.swift`, `Agents/WorktreeInspector.swift`, `Agents/ProcessFolders.swift`; Test `Agents/WorktreeClassifierTests.swift`, `Agents/WorktreeInspectorTests.swift`

**Interfaces:** Produces
- `enum WorktreeStatus: String { case inUse, pending, finished, idle }`
- `enum WorktreeReason: Hashable, Sendable`: um caso por linha da tabela da spec, com valor associado quando a tela o mostra (`merged(base: String)`, `changes(Int)`, `localCommits(Int)`)
- `struct WorktreeFacts`; `WorktreeClassifier.classify(_: WorktreeFacts, now: Date) -> (WorktreeStatus, [WorktreeReason])`
- `struct UniqueFile { path: String; size: Int64; modified: Date?; hasCopyInMain: Bool }`
- `struct WorktreeInspection { status; reasons; head: String?; uniqueFiles: [UniqueFile]; lastFetch: Date? }`
- `WorktreeInspector(git:home:now:processFolders:).inspect(_: Worktree, entry: WorktreeEntry) -> WorktreeInspection`

- [ ] Testes puros: um por linha da tabela e por condição de "encerrada", mais a ordem uso > pendente > encerrada > parada e o limite exato de 7 dias.
- [ ] Testes com git real: travada, submódulo, worktree aninhada, rebase no meio, sem remoto, branch que é base, recém-criada, `.env` igual/diferente/ausente no principal, reflog vazio, processo com `cwd` dentro.
- [ ] Ver falhar, implementar (`proc_listpids` + `PROC_PIDVNODEPATHINFO`), ver passar e fazer commit.

### Task 4: Relatório, cartão e alvos

**Files:** Modify `Agents/AgentsReport.swift`, `Agents/RebuildableFinder.swift`; Test `Agents/AgentsReportTests.swift`

**Interfaces:** Produces `WorktreeEntry.inspection: WorktreeInspection?` e `.totalSize: Int64` (pasta inteira); `WorktreeEntry.wholeID` = `"worktree:" + caminho`; `AgentsTile.Kind.finishedWorktrees`; `AgentsTarget.Kind.worktree(head: String, branch: String?, uniqueFiles: [UniqueFile])`; `AgentsReport.size(ofSelection: Set<String>) -> Int64`.

- [ ] Testes: cartão de encerradas primeiro; encerrada sem recriáveis aparece; outros estados sem recriáveis não; total sem contar em dobro; pasta inteira absorve os alvos de dentro; mesmo nome em dois repositórios gera dois alvos; `removing` tira a worktree inteira.
- [ ] Ver falhar, implementar, ver passar e fazer commit.

### Task 5: Remoção nos dois modos

**Files:** Modify `Agents/AgentsRemoval.swift`, `Cleaning/CleanupLog.swift`; Test `Agents/WorktreeRemovalTests.swift`

**Interfaces:** Produces `enum RemovalMode: String { case trash, permanent }`; `AgentsRemover.remove(_: [AgentsTarget], mode: RemovalMode)`; o log ganha modo, repositório, branch e `HEAD`.

- [ ] Testes nos dois modos: encerrada sai e a branch fica; mudança, commit, troca de branch, `.env` novo ou alterado e processo aberto recusam; link para fora preserva o destino; simulação não mexe; falha parcial informa o que sobrou.
- [ ] Teste de ida e volta: mover para o lixo falso, devolver, e `git status` funciona.
- [ ] Ver falhar, implementar (permanente com `FileManager.removeItem`, depois da mesma validação), ver passar e fazer commit.

### Task 6: CLI

**Files:** Modify `Core/Sources/cym/main.swift`

- [ ] `cym agents` mostra estado e motivos; `--json` ganha `status`, `reasons`, `uniqueFiles`, `totalSize` e `lastFetch`.
- [ ] Rodar no Mac do usuário, só leitura, comparar com o levantamento manual feito pelo git e fazer commit.

### Task 7: Telas

**Files:** Modify `App/Agents/*.swift`, `App/Resources/Strings.tsv`; Create `App/Agents/AgentsRemovalSheet.swift`; Test `AppTests/AgentsFlowModelTests.swift`

**Interfaces:** Produces `AgentsFlowModel.removalMode`, `.statusFilter`, `selectFinished()`, `confirmRemoval()`.

- [ ] Testes: cartão novo abre sem marcar; `selectFinished` pula as que têm "só existe aqui"; o modo volta a `.trash` a cada confirmação; o modo chega ao removedor; pasta inteira não soma em dobro.
- [ ] Ver falhar e implementar cartão, filtro, selos, motivos, linha "Pasta inteira", confirmação com os dois modos e conclusão com o comando `git worktree prune`.
- [ ] Rodar `scripts/gen-strings.py` e `scripts/test-app.sh`, conferir capturas em pt-BR e en e fazer commit.

### Task 8: Verificação final

- [ ] Suítes completas do Core e do app; teste real com itens `cymtest` nos dois modos.
- [ ] README e versão 0.7.0 (build 8); revisão do branch por um agente novo; corrigir os achados.
