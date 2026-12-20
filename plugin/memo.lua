if vim.g.loaded_memo_nvim then
  return
end
vim.g.loaded_memo_nvim = true

local function memo()
  return require("memo")
end

vim.api.nvim_create_user_command("Memo", function()
  memo().menu()
end, {
  desc = "Open memo.nvim main menu",
})

vim.api.nvim_create_user_command("MemoNew", function(opts)
  memo().new(opts.args)
end, {
  nargs = "*",
  desc = "Create a new memo (supports: -t <template> [YYYY-MM-DD_]<title>)",
})

vim.api.nvim_create_user_command("MemoEdit", function()
  memo().edit()
end, {
  desc = "Select and edit a memo",
})

vim.api.nvim_create_user_command("MemoList", function()
  memo().list()
end, {
  desc = "List memos with preview, split, rename, and delete actions",
})

vim.api.nvim_create_user_command("MemoGrep", function(opts)
  memo().grep(opts.args)
end, {
  nargs = "*",
  desc = "Search memo contents using ripgrep and fzf-lua",
})

vim.api.nvim_create_user_command("MemoRename", function()
  memo().rename()
end, {
  desc = "Select and rename a memo",
})

vim.api.nvim_create_user_command("MemoDelete", function()
  memo().delete()
end, {
  desc = "Select and delete a memo with confirmation",
})

vim.api.nvim_create_user_command("MemoConfig", function()
  memo().config()
end, {
  desc = "View current memo.nvim configuration and edit config file",
})
