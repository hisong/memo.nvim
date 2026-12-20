local config = require("memo.config")
local utils = require("memo.utils")

local M = {}

local FALLBACK_DEFAULT_TEMPLATE = [[---
title: {{title}}
date: {{date}}
tags: []
---

# {{title}}

]]

--- Resolve the root directory of memo.nvim plugin.
---@return string
function M.plugin_root()
  local source = debug.getinfo(1, "S").source
  if source:sub(1, 1) == "@" then
    source = source:sub(2)
  end
  -- .../memo.nvim/lua/memo/template.lua -> .../memo.nvim
  local normalized = vim.fs.normalize(source)
  return vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(normalized)))
end

--- Load raw template content by name.
--- Search order:
---   1. Custom template directory (<template.directory>/<name>.md)
---   2. Built-in plugin templates (templates/<name>.md)
---   3. Fallback to default template (custom -> built-in -> embedded string)
---@param name string|nil
---@return string content
---@return string resolved_name
---@return boolean used_fallback
function M.load(name)
  local opts = config.get()
  local target = (name and name ~= "") and name or (opts.template.default or "default")
  local custom_dir = utils.expand_path(opts.template.directory)
  local builtin_dir = vim.fs.normalize(M.plugin_root() .. "/templates")

  local function try_read(tpl_name)
    local custom_path = vim.fs.normalize(custom_dir .. "/" .. tpl_name .. ".md")
    local content = utils.read_file(custom_path)
    if content then
      return content
    end
    local builtin_path = vim.fs.normalize(builtin_dir .. "/" .. tpl_name .. ".md")
    content = utils.read_file(builtin_path)
    if content then
      return content
    end
    return nil
  end

  local content = try_read(target)
  if content then
    return content, target, false
  end

  utils.notify(
    string.format("テンプレート '%s' が見つからないため、標準テンプレート (default) にフォールバックします。", target),
    vim.log.levels.WARN
  )

  local default_content = try_read("default")
  if default_content then
    return default_content, "default", true
  end

  return FALLBACK_DEFAULT_TEMPLATE, "default", true
end

--- Replace template variables safely.
--- Inside YAML Front Matter (--- ... ---), {{title}} and {{filename}} are YAML-escaped.
--- In the Markdown body, variables are inserted as plain text.
---@param raw string
---@param vars { title: string, date: string, filename: string }
---@return string
function M.render_string(raw, vars)
  local function replace_vars(text, is_front_matter)
    local title_val = is_front_matter and utils.yaml_escape(vars.title) or tostring(vars.title or "")
    local date_val = tostring(vars.date or "")
    local filename_val = is_front_matter and utils.yaml_escape(vars.filename) or tostring(vars.filename or "")

    local out = text
    out = out:gsub("{{title}}", function()
      return title_val
    end)
    out = out:gsub("{{date}}", function()
      return date_val
    end)
    out = out:gsub("{{filename}}", function()
      return filename_val
    end)
    return out
  end

  -- Detect leading YAML Front Matter block delimited by ---
  local fm_start, fm_body, fm_end, rest = raw:match("^(%-%-%-\r?\n)(.-)(\r?\n%-%-%-\r?\n?)(.*)$")
  if fm_start then
    return fm_start .. replace_vars(fm_body, true) .. fm_end .. replace_vars(rest, false)
  end

  return replace_vars(raw, false)
end

--- Load and render a template with the given variables.
---@param template_name string|nil
---@param vars { title: string, date: string, filename: string }
---@return string rendered
---@return string resolved_name
function M.render(template_name, vars)
  local raw, resolved = M.load(template_name)
  return M.render_string(raw, vars), resolved
end

return M
