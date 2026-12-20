local M = {}

M.defaults = {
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
  config_file = nil,
}

local current_opts = nil

--- Setup configuration by merging user options with defaults.
--- Safety-critical options (date_validation, delete.confirm) are enforced.
---@param opts table|nil
---@return table
function M.setup(opts)
  local merged = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})

  -- Safety enforcement per specification
  if merged.delete and merged.delete.confirm == false then
    vim.notify(
      "[memo.nvim] 削除確認 (delete.confirm) は安全上の基本仕様のため無効化できません。true として動作します。",
      vim.log.levels.WARN
    )
    merged.delete.confirm = true
  end

  if merged.filename and merged.filename.date_validation == false then
    vim.notify(
      "[memo.nvim] 日付の厳密検証 (filename.date_validation) は安全上の基本仕様のため無効化できません。true として動作します。",
      vim.log.levels.WARN
    )
    merged.filename.date_validation = true
  end

  if merged.picker and merged.picker.provider ~= "fzf-lua" then
    vim.notify(
      "[memo.nvim] 現在は picker.provider = 'fzf-lua' のみ対応しています。",
      vim.log.levels.WARN
    )
    merged.picker.provider = "fzf-lua"
  end

  current_opts = merged
  return current_opts
end

--- Get active configuration (initializes with defaults if setup has not been called).
---@return table
function M.get()
  if not current_opts then
    M.setup({})
  end
  return current_opts
end

--- Reset configuration (primarily for testing).
function M.reset()
  current_opts = nil
end

--- Resolve target config file path for :MemoConfig editing.
---@return string
function M.resolve_config_file()
  local opts = M.get()
  if opts.config_file and opts.config_file ~= "" then
    return vim.fs.normalize(vim.fn.expand(opts.config_file))
  end

  local config_dir = vim.fn.stdpath("config")
  local candidates = {
    config_dir .. "/lua/plugins/memo.lua",
    config_dir .. "/lua/plugins/memo_nvim.lua",
    config_dir .. "/init.lua",
  }

  local uv = vim.uv or vim.loop
  for _, path in ipairs(candidates) do
    local normalized = vim.fs.normalize(path)
    if uv.fs_stat(normalized) then
      return normalized
    end
  end

  return vim.fs.normalize(config_dir .. "/init.lua")
end

return M
