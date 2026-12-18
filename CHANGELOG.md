# 変更履歴

このプロジェクトの主な変更を記録します。
形式は [Keep a Changelog 1.1.0](https://keepachangelog.com/ja/1.1.0/) に準拠し、バージョン番号は [Semantic Versioning 2.0.0](https://semver.org/lang/ja/) に従います。

## [Unreleased]

## [0.3.1] - 2026-12-19

### Fixed

- Migemo のインクリメンタル検索で、検索語を編集しても前の検索結果の強調表示が残ることがある不具合を修正しました。

## [0.3.0] - 2026-12-18

### Changed

- 回数指定なしの Migemo プレビューは、検索開始時の Neovim 標準オプション `incsearch`・`hlsearch`・`wrapscan` に従います。検索中の変更は次回から反映します。
- `incsearch` がオンなら、専用設定がなくても `/` と `?` で入力中に Migemo の検索結果をプレビューします。

### Removed

- 専用設定 `vim.g.goda_migemo_incsearch`、`vim.g.goda_migemo_hlsearch`、`vim.g.goda_migemo_wrapscan` を廃止しました。

## [0.2.1] - 2026-12-18

### Changed

- Migemo のインクリメンタル検索プレビューでは、入力のたびにバッファ内の一致箇所をすべて列挙せず、最寄りの一致箇所を検索するようにしました。
- プレビュー中の強調表示を検索開始時のウィンドウに限定しました。同じバッファを表示している他のウィンドウには表示しません。
- 一致箇所が重なる場合は、Neovim の `cpoptions` の `c` 設定に従って次の一致箇所を選ぶようにしました。

## [0.2.0] - 2026-12-18

### Added

- Migemo のインクリメンタル検索プレビューを追加しました。`vim.g.goda_migemo_incsearch = true` にすると、回数を指定せずに `/` または `?` で検索語を入力するたびに、Migemo 変換後の正規表現に一致する最寄りの箇所に移動し、強調表示します。
- プレビュー中は、未割り当ての `<C-g>` で次の一致に、`<C-t>` で前の一致に移動できます。Enter で選択を確定し、Esc または `<C-c>` で検索開始時のカーソル位置と表示範囲に戻ります。
- `vim.g.goda_migemo_hlsearch` で他の一致の強調表示を、`vim.g.goda_migemo_wrapscan` で検索の折り返しを有効にできます。プレビュー用の設定はすべて既定で `false` です。

## [0.1.0] - 2026-12-13

### Added

- Neovim の `/` と `?` で、マジックモードにかかわらずローマ字で日本語を検索できるようになりました。Enter で検索を確定すると、Migemo が検索語を正規表現に変換します。
- 検索の確定時と再検索時に、展開した正規表現の代わりに元の入力を表示します。
- 既存のキーマッピングから Migemo 変換を呼び出せる `<Plug>(goda-migemo-convert)` を追加しました。
- `:GodaMigemoJump` で複数のウィンドウに表示された候補を検索し、ラベルのキーで移動できます。Migemo 変換の対象外の入力にはファジー照合を使います。
- ジャンプの開始時に、レジスタの内容、カーソル位置の単語、前回の入力を検索語に指定できます。Lua からは `require("goda_migemo").jump()` で呼び出せます。

[Unreleased]: https://github.com/nejimakidoriiii/goda-migemo.nvim/compare/v0.3.1...devel
[0.3.1]: https://github.com/nejimakidoriiii/goda-migemo.nvim/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/nejimakidoriiii/goda-migemo.nvim/compare/v0.2.1...v0.3.0
[0.2.1]: https://github.com/nejimakidoriiii/goda-migemo.nvim/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/nejimakidoriiii/goda-migemo.nvim/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/nejimakidoriiii/goda-migemo.nvim/tree/v0.1.0
