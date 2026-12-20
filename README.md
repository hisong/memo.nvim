# memo.nvim

Neovim 内で完結する Markdown メモ管理プラグインです。`fzf-lua` と `ripgrep (rg)` を利用して、メモの作成・一覧・プレビュー・全文検索・編集・削除を行います。

## 動作要件

- Neovim 0.9.0 以上（Linux / macOS 推奨）
- [ibhagwan/fzf-lua](https://github.com/ibhagwan/fzf-lua)
- [ripgrep (`rg`)](https://github.com/BurntSushi/ripgrep)（`:MemoGrep` 利用時に必須）

## インストール（lazy.nvim 設定例）

ローカル配置または Git リポジトリとして読み込む場合の `lazy.nvim` 設定例です。

```lua
-- ~/.config/nvim/lua/plugins/memo.lua
return {
  {
    dir = "~/path/to/memo.nvim", -- Git リポジトリで管理する場合は "owner/memo.nvim" を指定
    name = "memo.nvim",
    dependencies = {
      "ibhagwan/fzf-lua",
    },
    cmd = {
      "Memo",
      "MemoNew",
      "MemoEdit",
      "MemoList",
      "MemoGrep",
      "MemoRename",
      "MemoDelete",
      "MemoConfig",
    },
    opts = {
      directory = "~/memo",
      filename = {
        format = "%Y-%m-%d_%s.md",
        date_validation = true,
      },
      template = {
        default = "default",
        directory = "~/.config/nvim/memo/templates",
      },
      picker = {
        provider = "fzf-lua",
        preview = true,
      },
      delete = {
        confirm = true,
      },
      -- 任意: :MemoConfig で編集する設定ファイルパスを明示指定
      -- config_file = "~/.config/nvim/lua/plugins/memo.lua",
    },
  },
}
```

## コマンド一覧

| コマンド | 動作 |
| --- | --- |
| `:Memo` | `fzf-lua` で `New / Edit / List / Grep / Rename / Delete / Config` の操作メニューを表示 |
| `:MemoNew [オプション] [タイトル]` | 新規メモを作成して現在のセッションで開く。省略時はタイトル入力プロンプトを表示 |
| `:MemoEdit` | `fzf-lua` でメモを選択して編集 |
| `:MemoList` | メモ一覧を表示（プレビュー、分割表示、削除確認に対応） |
| `:MemoGrep [語句]` | `rg` で保存先直下の `.md` を全文検索し、選択したファイル・行へ移動 |
| `:MemoRename` | `fzf-lua` で対象メモを選択し、ファイル名をリネーム（本文・Front Matter は非改変） |
| `:MemoDelete` | `fzf-lua` で対象メモを選択し、確認ダイアログ後に削除 |
| `:MemoConfig` | 現在の設定をフローティングウィンドウで表示し、`e` キーで設定ファイルを編集 |

### `:MemoNew` の使用例

```vim
" 当日日付を自動付与（当日が 2026-12-16 の場合 -> 2026-12-16_Goの学習.md）
:MemoNew Goの学習

" 日付を明示指定（実在日付として厳密に検証）
:MemoNew 2026-12-01_Goの学習

" テンプレートを指定して作成
:MemoNew -t meeting 定例会議
:MemoNew -t manual サーバー構築手順
```

## キーマッピング（fzf-lua 画面）

| キー | 動作 |
| --- | --- |
| `Ctrl-n` / `Ctrl-p` | 次の項目 / 前の項目 |
| `Enter` | 決定・現在のセッションで開く |
| `Esc` / `Ctrl-[` | キャンセル |
| `Ctrl-v` | 垂直分割で開く（`:MemoList` / `:MemoEdit`） |
| `Ctrl-x` | 水平分割で開く（`:MemoList` / `:MemoEdit`） |
| `Ctrl-r` | 選択中のメモをリネーム（`:MemoList`） |
| `Ctrl-d` | 削除確認へ進む（`:MemoList`） |

## テンプレートと Front Matter

標準テンプレートとして `default`、`meeting`、`manual` の 3 種類を同梱しています。  
カスタムテンプレートは `template.directory`（既定: `~/.config/nvim/memo/templates`）に `<名前>.md` として配置すると優先的に読み込まれます。存在しないテンプレート名を指定した場合は `default` にフォールバックします。

利用可能な置換変数:

- `{{title}}`: タイトル（Front Matter 内では YAML 文字列として自動エスケープ、本文ではそのまま展開）
- `{{date}}`: ファイル名と整合した日付（`YYYY-MM-DD`）
- `{{filename}}`: 生成されたファイル名

## ファイル名規則とデータ保護

- 全メモは保存先ディレクトリ直下の `.md` ファイルとして保存・検索されます（サブディレクトリは対象外）。
- 日付は実在日付として厳密に検証されます（例: `2026-02-30` は拒否、`2024-02-29` は許可）。
- 既存の同名ファイルが存在する場合、**上書きやテンプレート再適用は一切行わず**既存ファイルをそのまま開きます。
- 削除時は必ず事前確認ダイアログ（デフォルト `No`）を表示します。

## 自動テストの実行

プラグインルートディレクトリで以下を実行します（外部テストプラグイン不要）。

```bash
nvim --headless -u tests/minimal_init.lua -c "lua require('tests.memo_spec').run()"
```
