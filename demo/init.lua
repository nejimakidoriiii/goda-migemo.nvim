local data = vim.fn.stdpath("data")
local install = data .. "/goda-migemo"

-- ユーザー設定を読み込まず、インストール済みのプラグインと辞書を使う。
vim.opt.runtimepath:prepend(data .. "/lazy/goda.vim")
vim.opt.runtimepath:prepend(data .. "/lazy/goda-migemo.vim")
vim.g.goda_migemo_bin = install .. "/goda-migemo"
vim.env.GODA_MIGEMO_DICT = install .. "/migemo.compact"

vim.opt.swapfile = false
vim.opt.number = true
vim.opt.hlsearch = true
vim.opt.shortmess:append("I")
