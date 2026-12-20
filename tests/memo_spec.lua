local M = {}

local passed = 0
local failed = 0
local failures = {}

local function assert_eq(actual, expected, msg)
  if actual ~= expected then
    error(string.format("%s\n  expected: %s\n  actual:   %s", msg or "assertion failed", vim.inspect(expected), vim.inspect(actual)), 2)
  end
end

local function assert_true(val, msg)
  if not val then
    error(msg or "expected true, got false/nil", 2)
  end
end

local function assert_false(val, msg)
  if val then
    error(msg or "expected false/nil, got truthy value", 2)
  end
end

local function assert_match(str, pattern, msg)
  if type(str) ~= "string" or not str:find(pattern) then
    error(string.format("%s\n  pattern: %s\n  string:  %s", msg or "pattern did not match", tostring(pattern), tostring(str)), 2)
  end
end

local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
    print("  [PASS] " .. name)
  else
    failed = failed + 1
    table.insert(failures, { name = name, err = tostring(err) })
    print("  [FAIL] " .. name .. "\n    " .. tostring(err))
  end
end

local function make_temp_dir()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  return dir
end

function M.run()
  local config = require("memo.config")
  local utils = require("memo.utils")
  local template = require("memo.template")
  local note = require("memo.note")

  print("Running memo.nvim test suite...")

  -- 1. Date validation & leap year
  test("日付検証: 正常日付・うるう年・不正日付の厳密判定", function()
    assert_true(utils.is_valid_date(2026, 12, 16), "2026-12-16 should be valid")
    assert_true(utils.is_valid_date(2024, 2, 29), "2024-02-29 (leap year) should be valid")
    assert_true(utils.is_valid_date(2000, 2, 29), "2000-02-29 (400-year leap) should be valid")
    assert_false(utils.is_valid_date(1900, 2, 29), "1900-02-29 (non-leap century) should be invalid")
    assert_false(utils.is_valid_date(2026, 2, 29), "2026-02-29 (non-leap) should be invalid")
    assert_false(utils.is_valid_date(2026, 2, 30), "2026-02-30 should be invalid")
    assert_false(utils.is_valid_date(2026, 4, 31), "2026-04-31 should be invalid")
    assert_false(utils.is_valid_date(2026, 13, 1), "2026-13-01 should be invalid")
    assert_false(utils.is_valid_date(2026, 0, 10), "2026-00-10 should be invalid")
  end)

  -- 2. Date extraction (omitted / explicit / invalid)
  test("日付省略・明示・不正日付の抽出", function()
    local d1, t1, e1 = utils.extract_date_and_title("Goの学習", "2026-12-16")
    assert_eq(e1, nil)
    assert_eq(d1, "2026-12-16")
    assert_eq(t1, "Goの学習")

    local d2, t2, e2 = utils.extract_date_and_title("2026-12-01_Goの学習", "2026-12-16")
    assert_eq(e2, nil)
    assert_eq(d2, "2026-12-01")
    assert_eq(t2, "Goの学習")

    local d3, t3, e3 = utils.extract_date_and_title("2024-02-29_うるう年メモ", "2026-12-16")
    assert_eq(e3, nil)
    assert_eq(d3, "2024-02-29")
    assert_eq(t3, "うるう年メモ")

    local d4, _, e4 = utils.extract_date_and_title("2026-02-30_不正日付", "2026-12-16")
    assert_eq(d4, nil)
    assert_true(e4 ~= nil, "invalid date must return error")
  end)

  -- 3. Argument parsing & sanitization
  test("引数パース (-t オプション) とファイル名サニタイズ", function()
    local tpl, title = utils.parse_new_args("-t meeting 定例会議")
    assert_eq(tpl, "meeting")
    assert_eq(title, "定例会議")

    local tpl2, title2 = utils.parse_new_args("Goの学習")
    assert_eq(tpl2, nil)
    assert_eq(title2, "Goの学習")

    assert_eq(utils.sanitize_title("Go/学習:メモ*テスト?"), "Go_学習_メモ_テスト")
    assert_eq(utils.sanitize_title("  ...隠しファイル対策  "), "隠しファイル対策")
    assert_eq(utils.sanitize_title("   "), nil)
  end)

  -- 4. Template rendering & YAML escaping & fallback
  test("Front Matter とテンプレート変数展開・YAML安全エスケープ・フォールバック", function()
    local tmp_tpl_dir = make_temp_dir()
    config.setup({ template = { directory = tmp_tpl_dir, default = "default" } })

    local rendered, resolved = template.render("default", {
      title = 'Go: "学習" #1',
      date = "2026-12-16",
      filename = "2026-12-16_Go_学習_#1.md",
    })
    assert_eq(resolved, "default")
    assert_match(rendered, 'title: "Go: \\"学習\\" #1"')
    assert_match(rendered, "date: 2026%-12%-16")
    assert_match(rendered, '# Go: "学習" #1')

    local meeting_rendered, meeting_resolved = template.render("meeting", {
      title = "定例会議",
      date = "2026-12-16",
      filename = "2026-12-16_定例会議.md",
    })
    assert_eq(meeting_resolved, "meeting")
    assert_match(meeting_rendered, "tags: %[meeting%]")
    assert_match(meeting_rendered, "## 議題")

    local fb_rendered, fb_resolved = template.render("nonexistent_template", {
      title = "フォールバック確認",
      date = "2026-12-16",
      filename = "2026-12-16_フォールバック確認.md",
    })
    assert_eq(fb_resolved, "default")
    assert_match(fb_rendered, "# フォールバック確認")

    vim.fn.delete(tmp_tpl_dir, "rf")
  end)

  -- 5. Create note, do not overwrite existing file, preserve contents
  test("新規作成と同名ファイルの非上書き・既存内容保持", function()
    local tmp_dir = make_temp_dir()
    config.setup({ directory = tmp_dir })

    local res1, err1 = note.create_or_open_sync("Goの学習", "default", { today = "2026-12-16", open = false })
    assert_eq(err1, nil)
    assert_true(res1.created)
    assert_eq(res1.filename, "2026-12-16_Goの学習.md")

    -- Append custom body to verify it is preserved
    local f = io.open(res1.path, "a")
    f:write("既存の大切な内容\n")
    f:close()

    -- Re-run with same title and different template
    local res2, err2 = note.create_or_open_sync("Goの学習", "meeting", { today = "2026-12-16", open = false })
    assert_eq(err2, nil)
    assert_false(res2.created)
    assert_true(res2.existed)

    local content = utils.read_file(res1.path)
    assert_match(content, "既存の大切な内容")
    assert_false(content:find("## 議題"), "template must not be re-applied to existing file")

    -- Invalid date must not create any file
    local res3, err3 = note.create_or_open_sync("2026-02-30_不正", "default", { today = "2026-12-16", open = false })
    assert_eq(res3, nil)
    assert_true(err3 ~= nil)
    assert_false(utils.file_exists(tmp_dir .. "/2026-02-30_不正.md"))

    vim.fn.delete(tmp_dir, "rf")
  end)

  -- 6. List notes: top-level .md only & mtime descending order
  test("メモ一覧: 直下 .md のみ対象・サブディレクトリ除外・最終更新日時降順", function()
    local tmp_dir = make_temp_dir()
    vim.fn.mkdir(tmp_dir .. "/subdir", "p")
    config.setup({ directory = tmp_dir })

    local f1 = tmp_dir .. "/2026-12-01_古いメモ.md"
    local f2 = tmp_dir .. "/2026-12-16_新しいメモ.md"
    local sub = tmp_dir .. "/subdir/2026-12-16_サブ.md"
    local txt = tmp_dir .. "/ignore.txt"

    for path, body in pairs({
      [f1] = "---\ntitle: 古いメモ\ndate: 2026-12-01\n---\n",
      [f2] = "---\ntitle: 新しいメモ\ndate: 2026-12-16\n---\n",
      [sub] = "---\ntitle: サブ\n---\n",
      [txt] = "not markdown",
    }) do
      local fh = io.open(path, "w")
      fh:write(body)
      fh:close()
    end

    -- Adjust mtimes explicitly via vim.uv.fs_utime
    local uv = vim.uv or vim.loop
    uv.fs_utime(f1, 1700000000, 1700000000)
    uv.fs_utime(f2, 1765800000, 1765800000)

    local list, err = note.list_notes()
    assert_eq(err, nil)
    assert_eq(#list, 2, "only top-level .md files should be listed")
    assert_eq(list[1].filename, "2026-12-16_新しいメモ.md")
    assert_eq(list[1].title, "新しいメモ")
    assert_eq(list[2].filename, "2026-12-01_古いメモ.md")

    vim.fn.delete(tmp_dir, "rf")
  end)

  -- 7. Empty directory & config safety enforcement
  test("空一覧の安全終了と設定反映・安全仕様の強制", function()
    local tmp_dir = make_temp_dir()
    config.reset()
    local opts = config.setup({
      directory = tmp_dir,
      picker = { preview = false },
      delete = { confirm = false },
      filename = { date_validation = false },
    })

    assert_eq(opts.directory, tmp_dir)
    assert_eq(opts.picker.preview, false)
    assert_eq(opts.delete.confirm, true, "delete.confirm must stay true for safety")
    assert_eq(opts.filename.date_validation, true, "date_validation must stay true for safety")

    local list, err = note.list_notes()
    assert_eq(err, nil)
    assert_eq(#list, 0)

    vim.fn.delete(tmp_dir, "rf")
  end)

  -- 8. Rename note (keep date, change date, invalid date, collision protection, preserve content)
  test("リネーム: 元日付維持・日付変更・不正日付拒否・同名上書き防止・本文非改変", function()
    local tmp_dir = make_temp_dir()
    config.setup({ directory = tmp_dir })

    local created, err = note.create_or_open_sync("2026-12-01_旧タイトル", "default", { open = false })
    assert_eq(err, nil)

    local orig_content = utils.read_file(created.path) .. "本文は改変されないこと\n"
    local fh = io.open(created.path, "w")
    fh:write(orig_content)
    fh:close()

    -- Keep original date when only title is given
    local r1, e1 = note.rename_note_sync(created.path, "新タイトル")
    assert_eq(e1, nil)
    assert_true(r1.renamed)
    assert_eq(r1.new_filename, "2026-12-01_新タイトル.md")
    assert_false(utils.file_exists(created.path))
    assert_eq(utils.read_file(r1.new_path), orig_content, "content must remain untouched")

    -- Change date with valid leap date
    local r2, e2 = note.rename_note_sync(r1.new_path, "2024-02-29_うるう年タイトル")
    assert_eq(e2, nil)
    assert_true(r2.renamed)
    assert_eq(r2.new_filename, "2024-02-29_うるう年タイトル.md")

    -- Reject invalid date
    local r3, e3 = note.rename_note_sync(r2.new_path, "2026-02-30_不正日付")
    assert_eq(r3, nil)
    assert_true(e3 ~= nil)
    assert_true(utils.file_exists(r2.new_path))

    -- Reject overwrite when target already exists
    local other, err_other = note.create_or_open_sync("2024-02-29_既存ファイル", "default", { open = false })
    assert_eq(err_other, nil)
    local r4, e4 = note.rename_note_sync(r2.new_path, "既存ファイル")
    assert_eq(r4, nil)
    assert_true(e4 ~= nil)
    assert_true(utils.file_exists(r2.new_path))
    assert_true(utils.file_exists(other.path))

    vim.fn.delete(tmp_dir, "rf")
  end)

  print(string.format("\nTest summary: %d passed, %d failed", passed, failed))
  if failed > 0 then
    vim.cmd("cq 1")
  else
    vim.cmd("qall!")
  end
end

return M
