local config = require("memo.config")
local note = require("memo.note")
local picker = require("memo.picker")
local search = require("memo.search")

local M = {}

--- Setup memo.nvim with user options.
---@param opts table|nil
function M.setup(opts)
  config.setup(opts)
end

--- Open main action selection menu (:Memo).
function M.menu()
  picker.open_menu()
end

--- Create a new memo or open existing one (:MemoNew [args]).
---@param args string|nil
function M.new(args)
  note.create_new(args)
end

--- Select and edit a memo (:MemoEdit).
function M.edit()
  picker.open_list("edit")
end

--- List memos with preview, split, and delete actions (:MemoList).
function M.list()
  picker.open_list("list")
end

--- Search memos with ripgrep and fzf-lua (:MemoGrep [query]).
---@param query string|nil
function M.grep(query)
  search.grep(query)
end

--- Select and rename a memo (:MemoRename).
function M.rename()
  picker.open_list("rename")
end

--- Select and delete a memo with confirmation (:MemoDelete).
function M.delete()
  picker.open_list("delete")
end

--- View current configuration in a floating window and open config file for editing (:MemoConfig).
function M.config()
  local opts = config.get()
  local config_file = config.resolve_config_file()

  local lines = {
    "memo.nvim 現在の設定",
    "--------------------------------------------------",
    "設定ファイル: " .. config_file,
    "",
  }

  for line in vim.inspect(opts):gmatch("[^\r\n]+") do
    table.insert(lines, line)
  end

  table.insert(lines, "")
  table.insert(lines, "--------------------------------------------------")
  table.insert(lines, "[e] 設定ファイルを編集   [q / Esc] 閉じる")

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "lua"

  local width = math.min(math.max(64, math.floor(vim.o.columns * 0.65)), vim.o.columns - 4)
  local height = math.min(#lines + 2, math.max(10, vim.o.lines - 6))
  local row = math.floor((vim.o.lines - height) / 2)
  local col = math.floor((vim.o.columns - width) / 2)

  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = col,
    style = "minimal",
    border = "rounded",
    title = " MemoConfig ",
    title_pos = "center",
  })

  local function close_win()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end

  vim.keymap.set("n", "q", close_win, { buffer = buf, silent = true })
  vim.keymap.set("n", "<Esc>", close_win, { buffer = buf, silent = true })
  vim.keymap.set("n", "e", function()
    close_win()
    vim.cmd("edit " .. vim.fn.fnameescape(config_file))
  end, { buffer = buf, silent = true })
end

return M
