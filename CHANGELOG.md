# 変更履歴

このプロジェクトの主な変更を記録します。
形式は [Keep a Changelog 1.1.0](https://keepachangelog.com/ja/1.1.0/) に準拠し、バージョン番号は [Semantic Versioning 2.0.0](https://semver.org/lang/ja/) に従います。

## [Unreleased]

## [0.1.0] - 2026-12-13

### Added

- Neovim の `/` と `?` で、マジックモードにかかわらずローマ字で日本語を検索できるようになりました。Enter で検索を確定すると、Migemo が検索語を正規表現に変換します。
- 検索の確定時と再検索時に、展開した正規表現の代わりに元の入力を表示します。
- 既存のキーマッピングから Migemo 変換を呼び出せる `<Plug>(goda-migemo-convert)` を追加しました。
- `:GodaMigemoJump` で複数のウィンドウに表示された候補を検索し、ラベルのキーで移動できます。Migemo 変換の対象外の入力にはファジー照合を使います。
- ジャンプの開始時に、レジスタの内容、カーソル位置の単語、前回の入力を検索語に指定できます。Lua からは `require("goda_migemo").jump()` で呼び出せます。

[Unreleased]: https://github.com/nejimakidoriiii/goda-migemo.nvim/compare/v0.1.0...devel
[0.1.0]: https://github.com/nejimakidoriiii/goda-migemo.nvim/tree/v0.1.0
