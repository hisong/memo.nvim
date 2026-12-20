local config = require("memo.config")
local utils = require("memo.utils")

local M = {}

--- Run full-text search across top-level .md memos using ripgrep and fzf-lua.
---@param query string|nil
function M.grep(query)
  local fzf_lua = utils.require_fzf_lua()
  if not fzf_lua then
    return
  end

  if not utils.check_rg() then
    return
  end

  local opts = config.get()
  local dir = utils.expand_path(opts.directory)
  if vim.fn.isdirectory(dir) == 0 then
    utils.notify("保存先ディレクトリが存在しません: " .. dir, vim.log.levels.WARN)
    return
  end

  local trimmed = utils.trim(query)
  local fzf_opts = {
    prompt = "MemoGrep> ",
    cwd = dir,
    rg_opts = "--column --line-number --no-heading --color=always --smart-case --max-depth 1 --glob '*.md'",
    keymap = {
      fzf = {
        ["ctrl-n"] = "down",
        ["ctrl-p"] = "up",
        ["esc"] = "abort",
      },
    },
    winopts = {
      preview = {
        hidden = opts.picker.preview and "nohidden" or "hidden",
      },
    },
  }

  if trimmed ~= "" then
    fzf_opts.search = trimmed
    fzf_lua.grep(fzf_opts)
  else
    fzf_lua.live_grep(fzf_opts)
  end
end

return M
