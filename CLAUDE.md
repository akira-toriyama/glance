# CLAUDE.md

この repo で作業する Claude / agent のための、構造・制約・house style。人間向けの README は
[README.md](README.md)（英語のみ — fleet の
[doc-consistency-policy](https://github.com/akira-toriyama/.github/blob/main/docs/doc-consistency-policy.md)）。

## 用語

UI / config / コードの名前は [`docs/glossary.md`](docs/glossary.md) に従う。正式な名前（`ViewerPanel`、
`non-activating panel`、`dismiss paths`、`stdin pipeline`、`--auto-close`、`GLANCE_DEBUG`、
`one-shot CLI`、…）だけを使い、`Don't call it:` の側にある同義語は決して使わない。用語の追加と改名は、
コードの変更と**同じ PR で** glossary に入れる。

panel か文の描画を変えるときは、[`docs/capabilities.md`](docs/capabilities.md)（sill に移る前にできたことの表）の
行を受け入れ条件に写し、機能を減らさない。

## これは何か

**glance** は、stdin で受け取った文字列を **non-activating な macOS の NSPanel** に表示する
one-shot CLI。pipeline の「結果を表示する端」にあたる。

```
some-cmd | glance --title "Result" --at 800 500
```

設計の核は「**focus を決して奪わない**」こと。`.nonactivatingPanel` の style mask と
`becomesKeyOnlyIfNeeded`（sill の `WindowShellSpec` の `nonactivating` と `keyMode: .onDemand`）により、panel を
見ながら元のアプリで入力を続けられる（元のアプリの focus を保つ、toolbar のような UX）。

想定する連鎖（正本の図は README § Pipeline。glossary と docs/pipeline.md はそこにリンクする）:

```
trigger（検出） → wand（menu で action を選ぶ） → shell action（curl/jq …） → glance（表示）
```

## アーキテクチャ（SwiftPM の 3 層）

`facet` / `chord` / `perch` と同じ hexagonal の分割:

```
Sources/
  GlanceCore/             純粋なロジック: CLI（sill の CLIKit の文法表
                          GlanceCLI と、値の意味を判定する Args）、Defaults、PanelGeometry
                          （auto-height の clamp / anchor → frame / 画面内への
                          clamp）、GlanceVersion、`log` の instance（sill の
                          LogKit）。Foundation のみ — AppKit は無し。
                          XCTest で unit test できる。
  GlanceAdapterMacOS/     ViewerPanel: sill の窓殻（ThemeKit）を作り、置き、
                          fade させ、dismiss する。ViewerContent: その中の
                          SwiftUI（ScrollView と、sill の MarkdownKitUI の
                          text view）。AppKit と SwiftUI があるのはここだけ。
  GlanceApp/              @main: GlanceCLI に stdin の読み方と panel の出し方を
                          渡して dispatch → NSApp を起動 → ViewerPanel.present。
                          ライフサイクル。
Tests/GlanceCoreTests/    GlanceCLITests / PanelGeometryTests。
Tests/GlanceAdapterMacOSTests/
                          ViewerPanelTests: panel の位置、自動の高さ、focus、
                          Esc と find bar。CloseButtonTests: panel の close
                          button が `onDismiss` に届く。どちらも AppKit から
                          見えるものだけを見る。Markdown の見た目の契約は、
                          sill の `MarkdownKitUITests` にある。
```

## Build / 実行

build は SwiftPM（`swift build -c release`）。`build.sh` はそれを包み、`bin/glance` の配置と codesign をする。

| script | 目的 |
|---|---|
| `./build.sh` | swift build（版を binary に入れる） → `bin/glance` に cp → codesign（`CODESIGN_ID` > `.signing-id` > ad-hoc） |
| `./run.sh`（引数なし） / `--demo` | build + verbose の demo（`GLANCE_DEBUG=1`。panel + stderr + `/tmp/glance.log`）。ほかのアプリの `./run.sh`（起動）にあたる |
| `./run.sh --install` / `-i` | `install.sh` に委ねる（`~/.local/bin/glance` に置く、quiet）。ほかのアプリの brew install にあたる |
| `./stop.sh` | panel が残って消えないとき用: 動いている glance をすべて止める。ふだんはユーザーの dismiss で自分から終了する |
| `./install.sh` | build → `~/.local/bin/glance` に置く。PATH に別の `glance` があれば何もしない |
| `./setup-signing-cert.sh` | 永続する self-signed の identity（`glance-dev`）を作り、`codesign` がその鍵を使えるようにする。login password は、鍵にまだ必要なときだけ、端末で 1 度だけ尋ねる |

`setup-signing-cert.sh` は、fleet-sync が配る正本の写しである。直すときは、`akira-toriyama/.github` の
`fleet/setup-signing-cert.sh` を変える。鍵の partition list を広げる理由、password を端末で尋ねる理由、
`/usr/bin/openssl` を使う理由は、その script のコメントにある。identity の名前は [app.vars](app.vars) の
`SIGNING_CN` に書く。

本番の配置も `~/.local/bin/glance`（daemon ではないので LaunchAgent は無い）か、Homebrew の
`akira-toriyama/tap/glance`（formula は release tag の tarball を素の `swift build` で build する。
formula の正本は [packaging/homebrew/glance.rb](packaging/homebrew/glance.rb)）。

commit の前に、`swift build` と `swift test` の両方を手元で通す。どの toolchain で動くかと、`no such module 'XCTest'`
で落ちたときの直し方は、hub の [docs/swift-toolchain.md](https://github.com/akira-toriyama/.github/blob/main/docs/swift-toolchain.md) にある。

## アーキテクチャ（制約）

- **macOS 26+（Tahoe+）** — sill の `Palette` / `PaletteKit` が macOS 26 の下限を持つため（t-tbar）。
  sill の窓殻と `MarkdownKitUI` も、この下限の中で動く。
- **One-shot CLI**: stdin を読み終える → NSApp.run() → ユーザーの dismiss → ViewerPanel の `onDismiss` →
  GlanceApp で NSApp.terminate(nil) → プロセスの終了。adapter は自分の panel を閉じるだけで、NSApp を自分で
  terminate することは決してない。
- **focus を決して奪わない**: `.nonactivatingPanel` の style mask、`becomesKeyOnlyIfNeeded`、そして前面に出すための
  `orderFrontRegardless()`（sill の `ShellFade.fadeIn`）。`makeKey` を呼ぶのは、panel の中が click されたときだけ。
- **dismiss paths**: (1) panel の外の click、(2) panel が一時的に key の間の Esc / ⌘W、(3) `--auto-close N` の timer、
  (4) panel の標準の close button。(1)(2)(4) は sill の `ShellDismissMonitor` が見張る。`--sticky` は (1)(3) を無効に
  し、X button + Esc/⌘W を主にする。`--hud` は borderless で、(4) を持たない。find bar（⌘F）が出ている間の Esc は、
  先に find bar を閉じる。
- **panel と文の大きさ**: `--at` は、タイトルバーを含む panel 全体の左上。自動の高さと `--height` は、タイトルバーの下の
  高さ。自動の高さは、panel に載せるのと同じ `ViewerText` を同じ幅で測る。測る文と載せる文を分けると、panel でだけ
  折り返す行が高さに入らず、最後の行が隠れる（v2.0.1 まで）。
- **余白の click は文に渡す**（`ViewerHostingView`）: sill の text view は文の大きさで終わり、その外の click を受ける
  view は key を求めない。渡さないと、余白を click した後に Esc が効かず、余白から選択を始められない。
- **Markdown の描画**: sill の `MarkdownView` に任せる。Markdown でない文は `PlainTextView`。見た目を変えるときは、sill の
  `MarkdownKitUI` を変える。code block は `foreground` の等幅 font 1 つで、syntax highlighting は無い。fence の言語は、
  block の右上の label としてだけ表示する。
- **binary は単独で動く**: `install.sh`、tap の formula、release の asset は、どれも `glance` の binary だけを置き、ほかには
  何も置かない。だから glance は、実行時に自分の隣のファイルを何も読まない。resource を持つ SwiftPM の依存は `.bundle` を
  build し、その依存の生成された accessor は、binary の隣にその bundle を探す。bundle が無いとプロセスは trap する:
  v1.0.0 は Highlightr の bundle が無かったために、panel を出すすべての入力で exit 133 になった（2026-12-07 に測定）。
  build.yml の "Binary alone shows a panel" の step は、`.build` をよそへ移したうえで、空のディレクトリから binary を
  動かす。
- **空の stdin は no-op**: pipeline の上流が何も出さなかったときに、空の panel を決して出さない（= 静かに exit 0）。
  UTF-8 でない stdin は空として扱わず、stderr に 1 行出して exit 1 にする。
- **network を呼ばない**: HTTP は pipeline の上流の仕事。glance は表示だけをする。

### 決着済みの scope（再提案しない）

- **複数の panel**: 1 プロセス = 1 panel。複数の panel を持つ UI は別の tool。
- **編集**: 表示のみ。stdin が正本で、glance は read-only の viewer。
- **操作**: link の click は許容する。それを超えるものは、Raycast の extension などの領分。
- **syntax highlighting**: ユーザーが求めるまで、code block に syntax highlighting は付けない（2026-12-07 のユーザーの
  決定。付ける方法の候補 2 つは furrow の t-ma6k に記録してある）。

## CLI の surface

flag の reference は `glance --help` で、sill の `CLIKit` が GlanceCore の文法表 `GlanceCLI` から描画する。表は数を
`Defaults` から引く（panel の幅 / 本文の font size / auto-height の clamp / 文の余白は `Defaults` だけにあり、ほかの
どこにも無い）。文法の規則と、採用の手順は sill の
[docs/clikit.md](https://github.com/akira-toriyama/sill/blob/main/docs/clikit.md) にある。
README § CLI はその出力をそのまま貼ったもので、build.yml が両者を diff する。だから help の変更は、同じ PR での README の
変更でもある。このファイルは 3 つ目の写しを持たず、help の text が示せない規則だけを持つ:

flag の形（未知の flag、値の数、2 回目の同じ flag）は CLIKit が判定し、値の意味は `Args.init(_:)` が判定する。どちらの
誤りも exit 2 で、stderr に 1 行出す。`--sticky` は、`--hud`（X button が無い）とも `--auto-close`（矛盾する）とも排他。
大きさを取る option（`--auto-close` / `--width` / `--height` / `--font-size`）は、0 と負の数を拒む。「0 = off」という
書き方は無い。flag を省く。stdin を読むのは、すべての flag を判定した後: 誤った flag は、入力を待たずに失敗する。

**atelier Phase 3（family の CLI 文法の統一）: glance に domain と verb は無い。** データ処理（stdin→panel の
one-shot）なので、yabai 式の domain-verb 文法の外にあり、CLIKit の domain の無い文法を使う。横断的な副規約には適合して
いる:

- canonical-only — 短い alias は、family の例外である `-h` / `-V` だけ（ほかに素の flag の alias は無い）。
  `--at <x> <y>` は、すでに空白区切り。
- 未知の flag は、はっきり失敗させる: stderr + **exit 2**（黙った fallback は無い）。
- **守り通す例外**: 空の stdin は**黙った exit 0**（上流が何も返さないときに、空の panel を決して出さない = Unix filter の
  末尾。`GlanceCLI` の guard）。

正本: [cli-grammar.md](https://github.com/akira-toriyama/atelier/blob/main/docs/cli-grammar.md)。

## デバッグ

| log の出力先 | 条件 |
|---|---|
| stderr | flag の誤り / UTF-8 でない stdin / 起動の失敗、または `GLANCE_DEBUG=1` の debug の mirror |
| `/tmp/glance.log` | `GLANCE_DEBUG=1` での verbose な trace（args / stdin の大きさ / panel の frame / dismiss） |
| （なし） | 通常の動作では何も出さない。「結果が出ない」→ 上流の pipeline を疑う |

調査の近道:

- 表示の最小の確認は `printf 'x' | glance --title test`（trace を見るには `GLANCE_DEBUG=1` を前に付ける:
  `printf 'x' | GLANCE_DEBUG=1 glance --title test`）
- `./run.sh`（引数なし） / `--demo` は `GLANCE_DEBUG=1` で起動する（stderr + /tmp/glance.log）
- 上流の問題では、`... | tee /tmp/glance-in.txt | glance ...` で入力を調べられる

**verbose にする引き金は、環境変数 `GLANCE_DEBUG` だけ**（`--debug` の flag は無い — facet/chord/wand/perch の family と
統一）。通常の pipe での起動はこれを決して設定せず、静かなまま。logger は sill の `LogKit`（`Log(app: "glance")`、
`GlanceCore` にある `log` の instance。常に出る `log.line` + 条件付きの `log.debug`）で、glance は自前の Log.swift を
持たない。

## 規約

- **Commit**: gitmoji 駆動 — `<:gitmoji:>[(<scope>)][!] <subject>`。先頭の `:code:` が type そのもの（Conventional の
  `<type>` の語は廃止。古い `<type>(scope):` の token は、lint が受け入れて無視するので、古い履歴は通る）。機械の正本は
  `glyph rules`。local の hook は `glyph hook install` で入れる
- **PR**: タイトルは同じ形式を使う（`commit-lint.yml` が検査する）。
- **コメント**: WHY を書く。WHAT は識別子が語る。docstring を積み重ねない。
- **依存**: SwiftPM での追加はしてよい。license は MIT / Apache-2 互換に限る。`Package.swift` への追加は、PR の説明で
  理由を示す。build 時間と binary の大きさに気を配る。

## CI（.github/workflows）

| ファイル | 役割 |
|---|---|
| `build.yml` | PR で: `./build.sh` + `swift test` + `--version` の sanity check + README § CLI ≡ `--help` の diff + binary 単独での panel の表示。macos runner で動く |
| `shellcheck.yml` | shell script の lint |
| `commit-lint.yml` | commit / PR のタイトルが規約に従っているか（reusable に委ねる） |
| `glossary.yml` | `docs/glossary.md` から glossary の SPA を build し、GitHub Pages に deploy する（PR では build だけ） |
| `taplo.yml` | `**/*.toml` の TOML の lint（reusable に委ねる） |
| `release.yml` | glyph の reusable（binary mode）に委ねる — semver/notes は gitmoji から導き、rolling draft を upsert する。`version-sync` の job は、`GlanceVersion.current`（`Sources/GlanceCore/Version.swift`）≠ draft の tag なら失敗する: 判定を動かす PR が定数を上げる（glyph は source を決して書き換えない。tap の formula の `brew test` が `--version` を assert する） |
| `update-tap.yml` | release の publish の後に、`packaging/homebrew/glance.rb` を `akira-toriyama/homebrew-tap` に写す |

残りの 5 つ（`actionlint.yml` / `repo-policy.yml` / `task-lane.yml` / `version-preview.yml` / `zizmor.yml`）と、上の
`commit-lint.yml` と `taplo.yml` は、fleet-sync が配る正本の写し。repo ごとの写しは決して編集せず、
`akira-toriyama/.github` にある元を変えて、fleet-sync に行き渡らせる。

`update-tap.yml` には `HOMEBREW_TAP_DEPLOY_KEY` が要る（tap の write 権限の deploy key の秘密鍵の側。fleet-sync が各 repo に
配る — t-6bhz）。認証はこの鍵だけで、repo にこの secret が無ければ、run は tap を checkout する前に、直し方を示して
失敗する。

## 参照（house style の出どころ）

glance の style は、意図して次のものに揃えている:

- [facet](https://github.com/akira-toriyama/facet) — workspace + window manager
- [chord](https://github.com/akira-toriyama/chord) — hotkey daemon
- [perch](https://github.com/akira-toriyama/perch) — キーボードで操作する UI navigator
- [wand](https://github.com/akira-toriyama/wand) — gesture + launcher

共通するもの: SwiftPM の 3 層の分割 / 英語のみの docs（fleet の doc-consistency policy） / `run.sh` `stop.sh` /
`--help` `--version` の CLI / commit-msg hook / 複数の workflow による CI / repo の外に置く Homebrew tap。

連携の相手（glance から見て）:

- trigger（chord の hotkey、text の選択の監視、…） — 選択された text を `$SELECTION` として pipeline に流す。
- [wand](https://github.com/akira-toriyama/wand) — `wand tome --open` が action を選ぶ UI を出す。click された項目の
  action-cmd が、pipeline の末尾で glance を呼ぶ。

## 共有 library（atelier）

このアプリは、swift のアプリ family の共有 library に乗っている（計画:
[atelier](https://github.com/akira-toriyama/atelier)）。共有 library が持つ責務は、**library の側で拡張し、決して
再実装しない**（最終的な目標: 「facet の theme を真似て」と二度と言わない）。module → target の正確な配線は、
[Package.swift](Package.swift) が正本。

- **[sill](https://github.com/akira-toriyama/sill)** — 共有の theming の土台。設計 →
  [`docs/DESIGN.md`](https://github.com/akira-toriyama/sill/blob/main/docs/DESIGN.md)。
  glance が使うもの: `CLIKit`（CLI の文法表。`GlanceCore` から使う）、`ThemeKit`（窓殻、fade、dismiss）、
  `MarkdownKitUI`（選択できる文）、`Palette` / `PaletteKit`（theming）、
  `LogKit`（`/tmp/glance.log` + `GLANCE_DEBUG` の logger。`GlanceCore` から使う）。
- **[swift-toml-edit](https://github.com/akira-toriyama/swift-toml-edit)**（family で唯一の TOML の実装）は、glance では
  **使っていない**（config.toml を持たない、データ処理のアプリ）。

## Roadmap の board（GitHub Projects）

issue の操作（集約の Project "roadmap" #5、既定は Inbox / Status の流れ / `Closes #N`）は、family 全体の方針。正本 →
https://github.com/akira-toriyama/atelier/blob/main/docs/roadmap-board.md
