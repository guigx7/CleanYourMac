# CleanYourMac v0.7 — Worktrees encerradas (design)

Data: 2026-12-23 · Antecessor: `2026-10-23-cleanyourmac-v06-agentes-design.md` (tudo que este documento não muda continua valendo).

## Intenção

Tornar o CleanYourMac o app de quem programa com vários agentes de IA ("vibe coders"). Hoje ele acha o espaço das
worktrees, mas não diz quais já terminaram, e a pessoa trava na decisão por medo de perder trabalho. A v0.7 responde
"esta aqui já acabou, e por quê" e deixa mandar a pasta inteira para o Lixo, com revisão.

### O que a máquina do usuário mostrou (2026-12-23, só leitura)

- `cym agents`: 33 worktrees com recriáveis, 117 GB, disco em 91%.
- `organizacao10x`: 42 worktrees ligadas; 27 sem alteração, sem commit fora do remoto e já na `origin/develop`;
  11 com alterações sem commit; 4 com commits fora do remoto (há sobreposição entre os dois últimos grupos).
- A análise é lenta: 3 min 30 s com a compilação; numa segunda medição, já compilada (Debug), foi interrompida sem
  terminar depois de 3 min 47 s. O tempo em Release ainda não foi medido.

## Objetivos

1. Classificar cada worktree e mostrar o motivo em linguagem simples.
2. Permitir remover inteiras só as encerradas, sempre depois de revisão, pelo Lixo ou em definitivo.
3. Avisar sobre o que não volta pela branch (arquivos ignorados pelo git, como `.env`).
4. No modo Lixo, permitir desfazer: "Colocar de Volta" no Finder devolve uma worktree que funciona.

## Não-objetivos

- Apagar branches, commits, stashes ou o checkout principal.
- Consultar GitHub/GitLab, usar `gh` ou rodar `git fetch`. O módulo segue sem rede.
- Projetos principais parados (v0.8), aviso de acúmulo e segundo plano (v0.9).
- Mudar a parte de sessões.

## Anti-objetivos

- Chamar de encerrada uma worktree com trabalho que só existe nela.
- Tirar a pasta debaixo de um agente, terminal ou servidor de desenvolvimento aberto.
- Escrever nos repositórios do usuário durante a análise (índice, referências ou objetos).

## Abordagens

1. **Só o git local (escolhida pelo usuário).** Serve para qualquer remoto, sem login nem rede. Depende do último `fetch`
   e pode não reconhecer alguns squashes; nesse caso a worktree nunca é dada como "encerrada" (fica "parada" se tudo está
   no remoto, ou "com trabalho pendente" se há commit só local).
2. **PRs pelo `gh`.** Explicação mais clara, mas exige `gh` logado, só atende GitHub e consulta a rede.
3. **Git local com `gh` opcional.** Dois caminhos para manter e que podem discordar. Pode entrar depois.

## Decisões do usuário

- A pasta das encerradas pode ir inteira para o Lixo, com revisão; a branch fica. Isso revoga, só para as encerradas, o
  não-objetivo "apagar worktrees" da v0.6.
- Classificação pelo git local, com 7 dias sem uso como mínimo.
- As checagens são refeitas na hora de remover.
- Só esta parte entra na v0.7.
- Dois modos de remoção: **mover para o Lixo** ou **apagar permanentemente** (pedido em 2026-12-23).

## Classificação

A primeira regra que casar vence. Cada estado leva um ou mais motivos para a tela.

| Estado | Quando |
|---|---|
| **Em uso** | Regra atual (atividade em 24 h, sessão viva do Claude, job não terminal, medição interrompida) **ou** processo do usuário com a pasta de trabalho dentro da worktree |
| **Com trabalho pendente** | `git status` mostra algo alterado ou novo; há merge, rebase, cherry-pick, revert ou bisect no meio; ou há commit fora do remoto cujo conteúdo não se provou estar numa base (inclui conflito, erro e git antigo) |
| **Encerrada** | Todas as condições abaixo |
| **Parada** | O resto, inclusive tudo que não deu para verificar |

**Encerrada** exige:

1. worktree ligada, não órfã, não travada (`git worktree lock`), sem submódulo inicializado e sem outro repositório ou
   worktree dentro dela;
2. nada alterado nem novo, e nenhum arquivo marcado como `assume-unchanged` ou `skip-worktree` (o `git status` os esconde);
3. o trabalho está numa base: o `HEAD` é ancestral dela, **ou** o merge do `HEAD` nela não mudaria nada
   (a árvore de `git merge-tree --write-tree <base> HEAD` é igual à da base; reconhece squash);
4. nenhum commit fora do remoto; se houver, só passa pela comparação de conteúdo do item 3 (caso comum: squash e branch
   remota apagada);
5. `HEAD` destacado só passa se for alcançável por alguma branch, tag ou referência remota; senão os commits se perderiam;
6. a branch não é ela mesma uma base;
7. última atividade há 7 dias ou mais. A data é a mais nova entre: a atividade da v0.6, a data do commit do `HEAD`, a do
   registro da worktree (o arquivo `HEAD` em `.git/worktrees/<n>`) e a dos arquivos ignorados não recriáveis. As duas do
   meio cobrem o reflog expirado pelo `git gc`, que deixaria as worktrees mais antigas sem data. Sem nenhuma data: "parada".
   Esta medida é só da classificação; a regra de 24 h da remoção de `node_modules` não muda.

**Bases:** para cada remoto, o `<remoto>/HEAD` e as que existirem entre `main`, `master`, `develop` e `dev`. Basta uma.
Repositório sem remoto ou sem base reconhecida: "parada", com o motivo.

**Worktree recém-criada:** sem commits próprios, ela já é ancestral da base. Os 7 dias sem uso evitam o falso positivo.

**Falhas:** erro do git, tempo esgotado ou versão sem `merge-tree --write-tree` (anterior à 2.38) nunca levam a
"encerrada" pelo caminho afetado.

**Sem escrita:** todo comando usa `--no-optional-locks`; os objetos que o `merge-tree` grava vão para uma pasta temporária
(`GIT_OBJECT_DIRECTORY`, com o banco real em `GIT_ALTERNATE_OBJECT_DIRECTORIES`), apagada no fim. Exceção conhecida: o git renova a data de um objeto que já existe, sem mudar o conteúdo; só adia a coleta
de lixo dele.
O `CommandRunner` precisa aceitar variáveis de ambiente e separar o stderr. `GIT_NO_LAZY_FETCH=1` impede que um clone
parcial acesse a rede; objeto ausente conta como não verificado.

**Órfãs e sem git:** sem classificação; seguem as regras da v0.6 (só `node_modules`).

## Arquivos que não voltam pela branch

Para cada encerrada, listar os ignorados pelo git (`status --ignored`) que não são recriáveis do catálogo.

- **Descartáveis** não contam: `.DS_Store`, `*.tsbuildinfo`, `next-env.d.ts`, `*.log`, `.eslintcache`, `Pods` e
  `.build`. (`.vercel` fica de fora da lista porque pode guardar `.env`.) A lista é curta e fixa no catálogo; na dúvida, o arquivo é mostrado.
- Pasta ignorada é um item só, com o tamanho total, e conta sempre como "só existe aqui". Só arquivos soltos são comparados.
- Arquivo igual, byte a byte, ao do mesmo caminho no checkout principal aparece como "há cópia no projeto principal".
- Os outros aparecem como "só existe aqui", com nome e tamanho. A confirmação os destaca.
- Eles não impedem a classificação, mas uma worktree com algum "só existe aqui" precisa ser marcada individualmente.

## Tela

O módulo e o visual continuam os mesmos.

- **Resultados:** cartão novo, primeiro da lista: "27 worktrees encerradas · 74 GB" (números de exemplo), só com o botão
  **Revisar**. O cartão de `node_modules` e builds continua com **Limpar**. Os cartões podem falar das mesmas pastas, mas o
  total do cabeçalho conta cada byte uma vez.
- **Gerenciador, seção Worktrees:** filtro por estado; em cada linha, selo do estado e motivo.

```
[ ] v  feat/crm-painel-redesign   Encerrada                      3,1 GB
       ~/…/crm-painel-redesign · já está em origin/develop · parada há 18 dias
       ( ) Pasta inteira        3,1 GB
       ( ) node_modules         1,6 GB
       ! .env.local: só existe aqui
```

- "Pasta inteira" só existe nas encerradas. Marcá-la inclui as pastas de dentro, sem somar o tamanho duas vezes.
- O cartão novo abre o Gerenciador sem marcar nada. O cartão atual de `node_modules` continua marcando as pastas dele,
  nunca "Pasta inteira". "Marcar encerradas" leva só as que não têm arquivo "só existe aqui".
- **Confirmação:** o modo (Lixo ou permanente), quantas pastas inteiras, que as branches ficam, os arquivos "só existe aqui" e a
  data do último `fetch` de cada repositório envolvido (ou "desconhecida").
- A data do `fetch` é a mais nova entre os `FETCH_HEAD` do checkout principal e das worktrees.
- **Conclusão:** no modo permanente, o espaço já foi liberado. No modo Lixo, ele volta ao esvaziar o Lixo; dá para usar "Colocar de Volta" antes disso.
- Textos em pt-BR e en.

## Remoção

- **Dois modos, escolhidos na confirmação** (decisão do construtor: valem para tudo no módulo, inclusive `node_modules` e
  sessões):
  - **Mover para o Lixo:** o padrão. Usa o `Trasher` atual.
  - **Apagar permanentemente:** libera o espaço na hora e não tem volta. O padrão volta a ser o Lixo a cada confirmação; a
    escolha não fica guardada. O texto diz que não dá para desfazer e repete os arquivos "só existe aqui".
- Os dois modos passam pelas mesmas checagens e pela mesma simulação (`CYM_DRY_RUN`). O log registra o modo usado.
- O modo permanente apaga sem seguir links. Falha no meio vira "removida em parte", com o caminho do que sobrou.
- O app não usa `git worktree remove`: ele também apagaria o registro, e as checagens do app são mais rígidas.
- **O registro em `.git/worktrees/<n>` fica.** Num teste isolado, mover a pasta e devolvê-la manteve tudo funcionando; sem
  o registro, ela voltou quebrada. Consequência: até o registro ser limpo (`git worktree prune`), o git considera a
  branch em uso e recusa apagá-la. A conclusão explica isso e oferece copiar o comando; o app não o executa. O texto avisa para rodá-lo **só depois de esvaziar o Lixo**, porque o `prune`
  limpa os registros de todas as pastas ausentes daquele repositório. O `git gc` também limpa registros antigos (cerca de 3
  meses, por padrão).
- **Revalidação imediatamente antes de mover:** caminho real sem links, registro apontando de volta, mesma branch e mesmo
  `HEAD` da análise, classificação inteira refeita e ainda "encerrada", e nenhum arquivo "só existe
  aqui" novo ou alterado (data ou tamanho). Qualquer diferença recusa o item com o motivo.
- Se a pasta inteira está marcada, os alvos de dentro não geram remoções separadas.
- O registro em `~/Library/Logs/CleanYourMac/` ganha caminho, repositório, branch e `HEAD` de cada worktree removida.

## Encaixe no código

- `WorktreeEntry` passa a existir também sem recriáveis (hoje `RebuildableFinder.entry` devolve `nil`), senão uma
  encerrada já sem `node_modules` sumiria. Só as encerradas entram nesse caso. `AgentsReport.removing` acompanha.
- Classificador novo em `Core/.../Agents/`, puro sobre fatos coletados pelo `GitTool`, para testar a tabela sem git.
- `AgentsTarget.Kind` ganha o caso de worktree inteira; `AgentsRemover` ganha a validação dele.
- `cym agents` e `--json` mostram estado, motivos e arquivos "só existe aqui"; continuam só de leitura.
- O helper privilegiado não muda.

## Restrições

- macOS 14+, Swift 6 strict, sem dependências e sem APIs privadas.
- **Primeira tarefa do plano:** com o ok do usuário, conferir numa worktree `cymtest` se o "Colocar de Volta" do Finder
  funciona com o `FileTrasher` real. O teste feito até aqui só moveu a pasta. Se falhar, o app precisa de um "Desfazer"
  próprio, e o plano muda.
- Medir a análise em Release antes de mudar o código, por etapa, e reduzir o maior gargalo ainda nesta versão. Meta: até
  1 minuto na máquina do usuário. A classificação roda em paralelo com limite (sugestão: 4) e não
  deve somar mais de 20% ao tempo já reduzido; é uma meta, não um bloqueio de release. Se passar, comparar os
  arquivos ignorados só ao abrir o Gerenciador.
- TDD em repositórios temporários. Teste real só com itens `io.github.guigx7.cymtest`, e release, só com o ok do usuário.

## Casos que os testes precisam cobrir

Merge comum, squash com base avançada, squash com branch remota apagada, rebase, commit só local, detached alcançável e não
alcançável, sem remoto, base como branch atual, recém-criada, travada, submódulo, worktree aninhada, rebase no meio,
`assume-unchanged`, `.env` igual/diferente/ausente no principal, processo com `cwd` dentro, mudança entre análise e
remoção, ida e volta do Lixo, acentos no caminho, git antigo e git ausente. Conferir também que a análise não altera nada
em `.git`.

## Fica para o construtor

Nomes de tipos, textos finais, cores dos selos, ordenação, forma de obter o `cwd` dos processos (sugestão: `libproc`) e
divisão das tarefas.
