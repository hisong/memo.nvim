local config = require("memo.config")
local note = require("memo.note")
local utils = require("memo.utils")

local M = {}

--- Schedule next action after the current fzf-lua picker closes.
---@param fn function
local function close_and_run(fn)
  vim.schedule(function()
    fn()
  end)
end

--- Common fzf keybindings matching specification.
---@return table
local function base_keymap()
  return {
    fzf = {
      ["ctrl-n"] = "down",
      ["ctrl-p"] = "up",
      ["esc"] = "abort",
    },
  }
end

--- Create a builtin fzf-lua previewer that resolves entry strings via lookup map.
---@param entry_to_path table<string, string>
---@return table|nil
local function create_note_previewer(entry_to_path)
  local ok, builtin = pcall(require, "fzf-lua.previewers.builtin")
  if not ok or not builtin or not builtin.buffer_or_file then
    return nil
  end

  local MemoPreviewer = builtin.buffer_or_file:extend()

  function MemoPreviewer:new(o, opts, fzf_win)
    MemoPreviewer.super.new(self, o, opts, fzf_win)
    setmetatable(self, MemoPreviewer)
    return self
  end

  function MemoPreviewer:parse_entry(entry_str)
    local path = entry_to_path[entry_str]
    if not path then
      return {}
    end
    return { path = path }
  end

  return MemoPreviewer
end

--- Open the main :Memo action selection menu.
function M.open_menu()
  local fzf_lua = utils.require_fzf_lua()
  if not fzf_lua then
    return
  end

  local memo = require("memo")
  local items = {
    "New    | 新規メモを作成",
    "Edit   | メモを選択して編集",
    "List   | メモ一覧・プレビュー・分割・削除",
    "Grep   | 本文を全文検索 (ripgrep)",
    "Rename | メモを選択してリネーム",
    "Delete | メモを選択して削除",
    "Config | 設定の確認・編集",
  }

  local dispatch = {
    New = function()
      memo.new("")
    end,
    Edit = function()
      memo.edit()
    end,
    List = function()
      memo.list()
    end,
    Grep = function()
      memo.grep("")
    end,
    Rename = function()
      memo.rename()
    end,
    Delete = function()
      memo.delete()
    end,
    Config = function()
      memo.config()
    end,
  }

  fzf_lua.fzf_exec(items, {
    prompt = "Memo> ",
    keymap = base_keymap(),
    winopts = {
      height = 0.35,
      width = 0.55,
      preview = { hidden = "hidden" },
    },
    actions = {
      ["default"] = function(selected)
        if not selected or not selected[1] then
          return
        end
        local key = selected[1]:match("^(%S+)")
        local fn = key and dispatch[key]
        if fn then
          close_and_run(fn)
        end
      end,
    },
  })
end

--- Open memo list picker for :MemoList, :MemoEdit, or :MemoDelete.
---@param mode "list"|"edit"|"rename"|"delete"
function M.open_list(mode)
  local fzf_lua = utils.require_fzf_lua()
  if not fzf_lua then
    return
  end

  local notes, err = note.list_notes()
  if err then
    utils.notify(err, vim.log.levels.ERROR)
    return
  end

  if #notes == 0 then
    utils.notify("メモが見つかりませんでした。", vim.log.levels.INFO)
    return
  end

  local entries = {}
  local entry_to_path = {}
  for _, n in ipairs(notes) do
    local line = string.format("%s | %s | %s | %s", n.date, n.mtime_str, n.title, n.filename)
    table.insert(entries, line)
    entry_to_path[line] = n.path
  end

  local function resolve_selected(selected)
    if not selected or not selected[1] then
      return nil
    end
    return entry_to_path[selected[1]]
  end

  local actions = {}
  local prompt = "MemoList> "
  local header = "Enter:開く  Ctrl-v:垂直分割  Ctrl-x:水平分割  Ctrl-r:リネーム  Ctrl-d:削除"

  if mode == "delete" then
    prompt = "MemoDelete> "
    header = "Enter:削除確認  Esc/Ctrl-[:キャンセル"
    actions["default"] = function(selected)
      local path = resolve_selected(selected)
      if path then
        close_and_run(function()
          note.delete_note(path)
        end)
      end
    end
  elseif mode == "rename" then
    prompt = "MemoRename> "
    header = "Enter:リネーム  Esc/Ctrl-[:キャンセル"
    actions["default"] = function(selected)
      local path = resolve_selected(selected)
      if path then
        close_and_run(function()
          note.rename_note(path)
        end)
      end
    end
  elseif mode == "edit" then
    prompt = "MemoEdit> "
    header = "Enter:編集  Ctrl-v:垂直分割  Ctrl-x:水平分割"
    actions["default"] = function(selected)
      local path = resolve_selected(selected)
      if path then
        close_and_run(function()
          note.open_note(path, "edit")
        end)
      end
    end
    actions["ctrl-v"] = function(selected)
      local path = resolve_selected(selected)
      if path then
        close_and_run(function()
          note.open_note(path, "vsplit")
        end)
      end
    end
    actions["ctrl-x"] = function(selected)
      local path = resolve_selected(selected)
      if path then
        close_and_run(function()
          note.open_note(path, "split")
        end)
      end
    end
  else
    actions["default"] = function(selected)
      local path = resolve_selected(selected)
      if path then
        close_and_run(function()
          note.open_note(path, "edit")
        end)
      end
    end
    actions["ctrl-v"] = function(selected)
      local path = resolve_selected(selected)
      if path then
        close_and_run(function()
          note.open_note(path, "vsplit")
        end)
      end
    end
    actions["ctrl-x"] = function(selected)
      local path = resolve_selected(selected)
      if path then
        close_and_run(function()
          note.open_note(path, "split")
        end)
      end
    end
    actions["ctrl-r"] = function(selected)
      local path = resolve_selected(selected)
      if path then
        close_and_run(function()
          note.rename_note(path, function(renamed)
            if renamed then
              M.open_list("list")
            end
          end)
        end)
      end
    end
    actions["ctrl-d"] = function(selected)
      local path = resolve_selected(selected)
      if path then
        close_and_run(function()
          note.delete_note(path, function(deleted)
            if deleted then
              M.open_list("list")
            end
          end)
        end)
      end
    end
  end

  local cfg = config.get()
  local fzf_exec_opts = {
    prompt = prompt,
    fzf_opts = {
      ["--header"] = header,
      ["--no-sort"] = "",
    },
    keymap = base_keymap(),
    actions = actions,
  }

  if cfg.picker.preview then
    local previewer = create_note_previewer(entry_to_path)
    if previewer then
      fzf_exec_opts.previewer = previewer
    end
  else
    fzf_exec_opts.winopts = {
      preview = { hidden = "hidden" },
    }
  end

  fzf_lua.fzf_exec(entries, fzf_exec_opts)
end

return M
