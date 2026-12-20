local config = require("memo.config")
local template = require("memo.template")
local utils = require("memo.utils")

local M = {}

local uv = vim.uv or vim.loop

--- List all .md memos directly under the configured memo directory.
--- Subdirectories are ignored per specification.
--- Sorted by last modified time (mtime) descending.
---@return table[] notes
---@return string|nil err
function M.list_notes()
  local opts = config.get()
  local dir = utils.expand_path(opts.directory)

  if vim.fn.isdirectory(dir) == 0 then
    return {}, nil
  end

  local handle, scan_err = uv.fs_scandir(dir)
  if not handle then
    return {}, "保存先ディレクトリを読み込めませんでした: " .. tostring(scan_err)
  end

  local notes = {}
  while true do
    local name, ftype = uv.fs_scandir_next(handle)
    if not name then
      break
    end

    if name:sub(-3) == ".md" then
      local fullpath = vim.fs.normalize(dir .. "/" .. name)
      local stat = uv.fs_stat(fullpath)
      local is_file = (ftype == "file") or (stat and stat.type == "file")

      if is_file and stat then
        local file_date, fallback_title = utils.parse_filename_meta(name)
        local fm_title = utils.extract_front_matter_title(fullpath)
        local mtime_sec = (stat.mtime and stat.mtime.sec) or 0

        table.insert(notes, {
          filename = name,
          path = fullpath,
          date = file_date,
          title = fm_title or fallback_title,
          mtime = mtime_sec,
          mtime_str = utils.format_mtime(mtime_sec),
        })
      end
    end
  end

  table.sort(notes, function(a, b)
    if a.mtime ~= b.mtime then
      return a.mtime > b.mtime
    end
    return a.filename > b.filename
  end)

  return notes, nil
end

--- Open a memo in the current Neovim session.
---@param filepath string
---@param mode "edit"|"vsplit"|"split"|nil
function M.open_note(filepath, mode)
  local escaped = vim.fn.fnameescape(filepath)
  if mode == "vsplit" then
    vim.cmd("vsplit " .. escaped)
  elseif mode == "split" then
    vim.cmd("split " .. escaped)
  else
    vim.cmd("edit " .. escaped)
  end
end

--- Build filename from date_str (YYYY-MM-DD) and sanitized title.
---@param date_str string
---@param safe_title string
---@return string
function M.build_filename(date_str, safe_title)
  return string.format("%s_%s.md", date_str, safe_title)
end

--- Core logic to create a new memo or open an existing one without overwriting.
---@param title_input string
---@param template_name string|nil
---@param opts { today?: string, open?: boolean }|nil
---@return table|nil result { path, filename, date, title, created, existed }
---@return string|nil err
function M.create_or_open_sync(title_input, template_name, opts)
  opts = opts or {}
  local should_open = opts.open ~= false

  local date_str, raw_title, date_err = utils.extract_date_and_title(title_input, opts.today)
  if date_err then
    utils.notify(date_err, vim.log.levels.ERROR)
    return nil, date_err
  end

  local safe_title = utils.sanitize_title(raw_title)
  if not safe_title then
    local err = "有効なファイル名を生成できないタイトルのため中止しました。"
    utils.notify(err, vim.log.levels.ERROR)
    return nil, err
  end

  local cfg = config.get()
  local dir = utils.expand_path(cfg.directory)
  local ok_dir, dir_err = utils.ensure_dir(dir)
  if not ok_dir then
    utils.notify(dir_err, vim.log.levels.ERROR)
    return nil, dir_err
  end

  local filename = M.build_filename(date_str, safe_title)
  local filepath = vim.fs.normalize(dir .. "/" .. filename)

  -- Never overwrite existing file and never re-apply template
  if utils.file_exists(filepath) then
    utils.notify("既存メモを開きます（上書きしません）: " .. filename, vim.log.levels.INFO)
    if should_open then
      M.open_note(filepath, "edit")
    end
    return {
      path = filepath,
      filename = filename,
      date = date_str,
      title = raw_title,
      created = false,
      existed = true,
    }, nil
  end

  local content = template.render(template_name, {
    title = raw_title,
    date = date_str,
    filename = filename,
  })

  local f, open_err = io.open(filepath, "w")
  if not f then
    local err = "メモファイルを作成できませんでした: " .. tostring(open_err)
    utils.notify(err, vim.log.levels.ERROR)
    return nil, err
  end
  f:write(content)
  f:close()

  if should_open then
    M.open_note(filepath, "edit")
  end

  return {
    path = filepath,
    filename = filename,
    date = date_str,
    title = raw_title,
    created = true,
    existed = false,
  }, nil
end

--- Interactive entry point for :MemoNew [args].
--- Prompts for title when omitted; cancels safely on empty input.
---@param raw_args string|nil
function M.create_new(raw_args)
  local template_name, title_input = utils.parse_new_args(raw_args)

  if title_input == "" then
    vim.ui.input({ prompt = "Memo title: " }, function(input)
      if not input or utils.trim(input) == "" then
        utils.notify("タイトル入力がキャンセルされたため中止しました。", vim.log.levels.INFO)
        return
      end
      M.create_or_open_sync(input, template_name, { open = true })
    end)
    return
  end

  M.create_or_open_sync(title_input, template_name, { open = true })
end

--- Delete a memo file after mandatory user confirmation.
---@param filepath string
---@param on_done fun(deleted: boolean)|nil
function M.delete_note(filepath, on_done)
  if not filepath or not utils.file_exists(filepath) then
    utils.notify("削除対象のファイルが見つかりません。", vim.log.levels.WARN)
    if on_done then
      on_done(false)
    end
    return
  end

  local filename = vim.fs.basename(filepath)
  local choice = vim.fn.confirm(
    "以下のメモを削除しますか？\n" .. filename,
    "&No\n&Yes",
    1,
    "Warning"
  )

  if choice ~= 2 then
    utils.notify("削除をキャンセルしました。", vim.log.levels.INFO)
    if on_done then
      on_done(false)
    end
    return
  end

  local ok, rm_err = os.remove(filepath)
  if not ok then
    utils.notify("メモを削除できませんでした: " .. tostring(rm_err), vim.log.levels.ERROR)
    if on_done then
      on_done(false)
    end
    return
  end

  utils.notify("メモを削除しました: " .. filename, vim.log.levels.INFO)
  if on_done then
    on_done(true)
  end
end

--- Check if a file is currently open in a Neovim buffer with unsaved changes.
---@param filepath string
---@return boolean is_modified
---@return integer bufnr
local function check_modified_buffer(filepath)
  local normalized = vim.fs.normalize(filepath)
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) then
      local name = vim.api.nvim_buf_get_name(bufnr)
      if name ~= "" and vim.fs.normalize(name) == normalized then
        return vim.bo[bufnr].modified == true, bufnr
      end
    end
  end
  return false, -1
end

--- Core logic to rename a memo file without modifying its Markdown contents.
--- Keeps the original YYYY-MM-DD date prefix unless a new valid YYYY-MM-DD prefix is explicitly provided.
---@param filepath string
---@param new_input string
---@param opts { today?: string }|nil
---@return table|nil result { old_path, new_path, old_filename, new_filename, date, title, renamed }
---@return string|nil err
function M.rename_note_sync(filepath, new_input, opts)
  opts = opts or {}

  if not filepath or not utils.file_exists(filepath) then
    local err = "リネーム対象のファイルが見つかりません。"
    utils.notify(err, vim.log.levels.WARN)
    return nil, err
  end

  local is_modified, bufnr = check_modified_buffer(filepath)
  if is_modified then
    local err = "未保存の変更があるバッファはリネームできません。先に保存してから実行してください。"
    utils.notify(err, vim.log.levels.ERROR)
    return nil, err
  end

  local trimmed = utils.trim(new_input)
  if trimmed == "" then
    local err = "新しいタイトルが空のためリネームを中止しました。"
    utils.notify(err, vim.log.levels.INFO)
    return nil, err
  end

  local old_filename = vim.fs.basename(filepath)
  local orig_date = utils.parse_filename_meta(old_filename)
  local fallback_date = orig_date:match("^%d%d%d%d%-%d%d%-%d%d$") and orig_date or (opts.today or os.date("%Y-%m-%d"))

  local date_str, raw_title, date_err = utils.extract_date_and_title(trimmed, fallback_date)
  if date_err then
    utils.notify(date_err, vim.log.levels.ERROR)
    return nil, date_err
  end

  local safe_title = utils.sanitize_title(raw_title)
  if not safe_title then
    local err = "有効なファイル名を生成できないタイトルのためリネームを中止しました。"
    utils.notify(err, vim.log.levels.ERROR)
    return nil, err
  end

  local dir = vim.fs.dirname(filepath)
  local new_filename = M.build_filename(date_str, safe_title)
  local new_path = vim.fs.normalize(dir .. "/" .. new_filename)
  local old_path = vim.fs.normalize(filepath)

  if new_path == old_path then
    utils.notify("ファイル名に変更がないためリネームをスキップしました。", vim.log.levels.INFO)
    return {
      old_path = old_path,
      new_path = new_path,
      old_filename = old_filename,
      new_filename = new_filename,
      date = date_str,
      title = raw_title,
      renamed = false,
    }, nil
  end

  if utils.file_exists(new_path) then
    local err = "同名のファイルが既に存在するためリネームを中止しました（上書きしません）: " .. new_filename
    utils.notify(err, vim.log.levels.ERROR)
    return nil, err
  end

  local ok, rename_err = os.rename(old_path, new_path)
  if not ok then
    local err = "ファイルのリネームに失敗しました: " .. tostring(rename_err)
    utils.notify(err, vim.log.levels.ERROR)
    return nil, err
  end

  -- Update loaded unmodified buffer name to follow the renamed file
  if bufnr ~= -1 and vim.api.nvim_buf_is_valid(bufnr) then
    pcall(vim.api.nvim_buf_set_name, bufnr, new_path)
  end

  utils.notify(string.format("リネームしました: %s -> %s", old_filename, new_filename), vim.log.levels.INFO)
  return {
    old_path = old_path,
    new_path = new_path,
    old_filename = old_filename,
    new_filename = new_filename,
    date = date_str,
    title = raw_title,
    renamed = true,
  }, nil
end

--- Interactive entry point to rename a memo file.
---@param filepath string
---@param on_done fun(renamed: boolean)|nil
function M.rename_note(filepath, on_done)
  if not filepath or not utils.file_exists(filepath) then
    utils.notify("リネーム対象のファイルが見つかりません。", vim.log.levels.WARN)
    if on_done then
      on_done(false)
    end
    return
  end

  local is_modified = check_modified_buffer(filepath)
  if is_modified then
    utils.notify("未保存の変更があるバッファはリネームできません。先に保存してから実行してください。", vim.log.levels.ERROR)
    if on_done then
      on_done(false)
    end
    return
  end

  local old_filename = vim.fs.basename(filepath)
  local _, current_title = utils.parse_filename_meta(old_filename)

  vim.ui.input({
    prompt = "New title (or YYYY-MM-DD_title): ",
    default = current_title,
  }, function(input)
    if not input or utils.trim(input) == "" then
      utils.notify("リネームをキャンセルしました。", vim.log.levels.INFO)
      if on_done then
        on_done(false)
      end
      return
    end

    local res, err = M.rename_note_sync(filepath, input)
    if on_done then
      on_done(err == nil and res ~= nil and res.renamed == true)
    end
  end)
end

return M
