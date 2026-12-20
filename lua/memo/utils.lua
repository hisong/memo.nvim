local M = {}

local uv = vim.uv or vim.loop

--- Notify user with consistent prefix.
---@param msg string
---@param level integer|nil
function M.notify(msg, level)
  vim.notify("[memo.nvim] " .. msg, level or vim.log.levels.INFO)
end

--- Expand ~ and environment variables, then normalize path.
---@param path string
---@return string
function M.expand_path(path)
  return vim.fs.normalize(vim.fn.expand(path))
end

--- Check if a directory exists and is writable.
---@param dir string
---@return boolean
function M.is_writable_dir(dir)
  return vim.fn.isdirectory(dir) == 1 and vim.fn.filewritable(dir) == 2
end

--- Ensure directory exists and is writable.
---@param dir string
---@return boolean, string|nil
function M.ensure_dir(dir)
  local expanded = M.expand_path(dir)
  if vim.fn.isdirectory(expanded) == 0 then
    local ok, res = pcall(vim.fn.mkdir, expanded, "p")
    if not ok or res == 0 then
      return false, "保存先ディレクトリを作成できませんでした: " .. expanded
    end
  end

  if not M.is_writable_dir(expanded) then
    return false, "保存先ディレクトリに書き込み権限がありません: " .. expanded
  end

  return true, nil
end

--- Determine whether a year is a Gregorian leap year.
---@param year integer
---@return boolean
function M.is_leap_year(year)
  return (year % 4 == 0 and year % 100 ~= 0) or (year % 400 == 0)
end

--- Strictly validate a real calendar date (YYYY-MM-DD).
---@param year integer
---@param month integer
---@param day integer
---@return boolean
function M.is_valid_date(year, month, day)
  if not year or not month or not day then
    return false
  end
  if year < 1 or month < 1 or month > 12 or day < 1 then
    return false
  end

  local days_in_month = {
    31,
    M.is_leap_year(year) and 29 or 28,
    31,
    30,
    31,
    30,
    31,
    31,
    30,
    31,
    30,
    31,
  }

  return day <= days_in_month[month]
end

--- Trim leading and trailing whitespace.
---@param str string|nil
---@return string
function M.trim(str)
  if not str then
    return ""
  end
  return (str:gsub("^%s+", ""):gsub("%s+$", ""))
end

--- Sanitize title for safe UTF-8 filename usage across filesystems.
--- Replaces forbidden path/OS characters and control chars with '_'.
---@param title string|nil
---@return string|nil
function M.sanitize_title(title)
  local trimmed = M.trim(title)
  if trimmed == "" then
    return nil
  end

  -- Replace OS-forbidden characters (/ \ : * ? " < > |) and control characters
  local safe = trimmed:gsub('[%c/\\%:%*%?"<>|]', "_")
  -- Collapse whitespace runs into a single underscore
  safe = safe:gsub("%s+", "_")
  -- Collapse multiple underscores
  safe = safe:gsub("_+", "_")
  -- Remove leading dots (prevent hidden files) and leading/trailing underscores
  safe = safe:gsub("^[%._]+", ""):gsub("_+$", "")

  if safe == "" then
    return nil
  end
  return safe
end

--- Parse :MemoNew arguments to extract optional template flag (-t / --template) and title.
--- Example: "-t meeting 定例会議" -> template="meeting", title="定例会議"
---@param raw_args string|nil
---@return string|nil template_name
---@return string title_input
function M.parse_new_args(raw_args)
  local input = M.trim(raw_args)
  if input == "" then
    return nil, ""
  end

  local tpl, rest = input:match("^%-t%s+(%S+)%s*(.*)$")
  if tpl then
    return tpl, M.trim(rest)
  end

  tpl, rest = input:match("^%-%-template%s+(%S+)%s*(.*)$")
  if tpl then
    return tpl, M.trim(rest)
  end

  tpl, rest = input:match("^%-%-template=(%S+)%s*(.*)$")
  if tpl then
    return tpl, M.trim(rest)
  end

  return nil, input
end

--- Extract date and title from user input.
--- If input starts with YYYY-MM-DD, strictly validate it as a real date.
--- Otherwise, assign today's date.
---@param input string|nil
---@param today_str string|nil Optional YYYY-MM-DD override for testing
---@return string|nil date_str
---@return string|nil title
---@return string|nil err
function M.extract_date_and_title(input, today_str)
  local trimmed = M.trim(input)
  if trimmed == "" then
    return nil, nil, "タイトルが空のため作成を中止しました。"
  end

  local y, m, d, rest = trimmed:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)(.*)$")
  if y then
    -- Ensure the date prefix is followed by a separator (_, space, -) or end of string
    if rest == "" or rest:match("^[%s_%-]") then
      local yn, mn, dn = tonumber(y), tonumber(m), tonumber(d)
      if not M.is_valid_date(yn, mn, dn) then
        return nil, nil, string.format("不正な日付が指定されました: %s-%s-%s", y, m, d)
      end

      local title = M.trim(rest:gsub("^[%s_%-]+", ""))
      if title == "" then
        return nil, nil, "日付の後にタイトルを指定してください。"
      end

      return string.format("%04d-%02d-%02d", yn, mn, dn), title, nil
    end
  end

  local date_str = today_str or os.date("%Y-%m-%d")
  return date_str, trimmed, nil
end

--- Safely escape a string as a double-quoted YAML scalar.
---@param str string
---@return string
function M.yaml_escape(str)
  local s = tostring(str or "")
  s = s:gsub("\\", "\\\\")
  s = s:gsub('"', '\\"')
  s = s:gsub("\r", "\\r")
  s = s:gsub("\n", "\\n")
  s = s:gsub("\t", "\\t")
  return '"' .. s .. '"'
end

--- Unescape a YAML scalar value (single- or double-quoted, or plain).
---@param val string
---@return string
function M.yaml_unescape(val)
  local trimmed = M.trim(val)
  if trimmed:sub(1, 1) == '"' and trimmed:sub(-1) == '"' and #trimmed >= 2 then
    local inner = trimmed:sub(2, -2)
    inner = inner:gsub('\\"', '"')
    inner = inner:gsub("\\n", "\n")
    inner = inner:gsub("\\r", "\r")
    inner = inner:gsub("\\t", "\t")
    inner = inner:gsub("\\\\", "\\")
    return inner
  elseif trimmed:sub(1, 1) == "'" and trimmed:sub(-1) == "'" and #trimmed >= 2 then
    local inner = trimmed:sub(2, -2)
    return (inner:gsub("''", "'"))
  end
  return trimmed
end

--- Parse date and fallback title from filename (e.g. 2026-12-16_Goの学習.md).
---@param filename string
---@return string date_str
---@return string fallback_title
function M.parse_filename_meta(filename)
  local stem = filename:gsub("%.md$", "")
  local date_str, rest = stem:match("^(%d%d%d%d%-%d%d%-%d%d)_(.+)$")
  if date_str then
    return date_str, rest
  end
  return "----------", stem
end

--- Extract title from YAML Front Matter if present; otherwise return nil.
---@param filepath string
---@return string|nil
function M.extract_front_matter_title(filepath)
  local f = io.open(filepath, "r")
  if not f then
    return nil
  end

  local first_line = f:read("*l")
  if not first_line or M.trim(first_line) ~= "---" then
    f:close()
    return nil
  end

  local title = nil
  for _ = 1, 40 do
    local line = f:read("*l")
    if not line then
      break
    end
    local t = M.trim(line)
    if t == "---" or t == "..." then
      break
    end
    local val = line:match("^title:%s*(.+)$")
    if val then
      title = M.yaml_unescape(val)
      break
    end
  end

  f:close()
  if title and title ~= "" then
    return title
  end
  return nil
end

--- Format UNIX timestamp (seconds) into YYYY-MM-DD HH:MM.
---@param sec integer|nil
---@return string
function M.format_mtime(sec)
  if not sec then
    return "----/--/-- --:--"
  end
  return os.date("%Y-%m-%d %H:%M", sec)
end

--- Ensure fzf-lua is available and return the module, or notify and return nil.
---@return table|nil
function M.require_fzf_lua()
  local ok, fzf_lua = pcall(require, "fzf-lua")
  if not ok then
    M.notify(
      "fzf-lua が見つかりません。ibhagwan/fzf-lua をインストールして有効化してください。",
      vim.log.levels.ERROR
    )
    return nil
  end
  return fzf_lua
end

--- Ensure ripgrep (rg) executable is available, or notify and return false.
---@return boolean
function M.check_rg()
  if vim.fn.executable("rg") ~= 1 then
    M.notify(
      "ripgrep (rg) が見つかりません。全文検索を利用するには rg をインストールして PATH に通してください。",
      vim.log.levels.ERROR
    )
    return false
  end
  return true
end

--- Read entire file contents safely.
---@param filepath string
---@return string|nil
function M.read_file(filepath)
  local f = io.open(filepath, "r")
  if not f then
    return nil
  end
  local content = f:read("*a")
  f:close()
  return content
end

--- Check whether a file exists.
---@param filepath string
---@return boolean
function M.file_exists(filepath)
  return uv.fs_stat(filepath) ~= nil
end

return M
