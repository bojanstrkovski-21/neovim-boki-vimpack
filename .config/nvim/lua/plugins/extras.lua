-- File operations and icons for Neovim 0.13's built-in directory browser.

local M = {}

-- ── helpers ───────────────────────────────────────────────────────────────

-- Directory shown in the buffer (the buffer name is the directory path)
local function cur_dir(buf)
  return vim.fs.normalize(vim.api.nvim_buf_get_name(buf or 0))
end

-- Full path of the entry under the cursor, and whether that entry is a directory.
-- Each line is one entry; directories end with "/".
local function entry_under_cursor()
  local line = vim.api.nvim_get_current_line()
  if line == "" then return nil end
  local is_dir = line:sub(-1) == "/"
  local name = is_dir and line:sub(1, -2) or line
  return vim.fs.joinpath(cur_dir(), vim.fs.basename(name)), is_dir
end

-- Oil's filesystem helpers. Oil itself stays off, so it does not take over directory buffers.
local function oil()
  vim.cmd.packadd("oil.nvim")
  return {
    fs = require("oil.fs"),
    trash = require("oil.adapters.trash"),
  }
end

local function refresh(buf)
  if vim.api.nvim_buf_is_valid(buf) then
    require("nvim.dir")._reload(buf)
  end
end

local function finish(buf, err)
  if err then
    vim.notify(err, vim.log.levels.ERROR)
    return
  end
  vim.schedule(function()
    refresh(buf)
  end)
end

-- ── file operations ───────────────────────────────────────────────────────

-- Create: name ending in "/" makes a directory, otherwise a file. Nested paths ok.
function M.create()
  local buf = vim.api.nvim_get_current_buf()
  local dir = cur_dir(buf)
  vim.ui.input({ prompt = "New (end with / for dir): " }, function(input)
    if not input or input == "" then return end
    local is_dir = input:sub(-1) == "/"
    local path = vim.fs.joinpath(dir, is_dir and input:sub(1, -2) or input)
    if vim.uv.fs_stat(path) then
      return vim.notify("Already exists: " .. path, vim.log.levels.WARN)
    end
    local fs = oil().fs
    if is_dir then
      fs.mkdirp(path)
      finish(buf)
    else
      fs.mkdirp(vim.fs.dirname(path))
      fs.touch(path, function(err)
        finish(buf, err)
      end)
    end
  end)
end

function M.rename()
  local buf = vim.api.nvim_get_current_buf()
  local src, is_dir = entry_under_cursor()
  if not src then return end
  vim.ui.input({ prompt = "Rename to: ", default = vim.fs.basename(src) }, function(input)
    if not input or input == "" then return end
    local dst = vim.fs.joinpath(vim.fs.dirname(src), input)
    oil().fs.recursive_move(is_dir and "directory" or "file", src, dst, function(err)
      finish(buf, err)
    end)
  end)
end

function M.delete()
  local buf = vim.api.nvim_get_current_buf()
  local path, is_dir = entry_under_cursor()
  if not path then return end
  local choice = vim.fn.confirm("Trash " .. path .. "?", "&Yes\n&No", 2)
  if choice ~= 1 then return end
  local lib = oil()
  lib.trash.delete_to_trash(path, function(err)
    if err then
      lib.fs.recursive_delete(is_dir and "directory" or "file", path, function(err2)
        finish(buf, err2)
      end)
      return
    end
    finish(buf)
  end)
end

-- ── icons ─────────────────────────────────────────────────────────────────
-- Uses mini.icons if installed, else nvim-web-devicons, else nothing.
-- Icons are drawn as virtual text, so the buffer text (file names) stays
-- untouched and the browser's own <CR> / - keep working.

local icons_ok, icons = pcall(require, "mini.icons")

local ns = vim.api.nvim_create_namespace("dir_extras_icons")

-- Ephemeral inline virtual text is not drawn, so the icons are real extmarks
-- placed after each listing. The line text stays the file name.
local function apply_icons(buf)
  if not icons_ok or not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].filetype ~= "directory" then
    return
  end
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  for i, line in ipairs(lines) do
    if line ~= "" then
      local is_dir = line:sub(-1) == "/"
      local name = is_dir and line:sub(1, -2) or line
      local icon, hl = icons.get(is_dir and "directory" or "file", name)
      if icon and icon ~= "" then
        vim.api.nvim_buf_set_extmark(buf, ns, i - 1, 0, {
          virt_text = { { icon .. " ", hl } },
          virt_text_pos = "inline",
          hl_mode = "combine",
        })
      end
    end
  end
end

vim.api.nvim_create_autocmd("User", {
  pattern = "DirReadPost",
  callback = function(args)
    apply_icons(args.buf)
  end,
})

local sidebar_flag = "dir_extras_sidebar"
local sidebar_width = 24

local function sidebar_win()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_is_valid(win) and vim.w[win][sidebar_flag] then
      return win
    end
  end
end

local map_sidebar_keys

local function toggle_sidebar()
  local open = sidebar_win()
  if open then
    if #vim.api.nvim_list_wins() > 1 then
      local current = vim.api.nvim_get_current_win()
      vim.api.nvim_win_close(open, false)
      if current ~= open and vim.api.nvim_win_is_valid(current) then
        vim.api.nvim_set_current_win(current)
      end
    end
    return
  end

  local current_name = vim.api.nvim_buf_get_name(0)
  local dir = vim.fn.getcwd()
  local reveal
  if current_name ~= "" and vim.fn.isdirectory(current_name) == 0 then
    dir = vim.fs.dirname(current_name)
    reveal = vim.fs.basename(current_name)
  end

  vim.cmd("topleft vsplit")
  local win = vim.api.nvim_get_current_win()
  vim.w[win][sidebar_flag] = true
  vim.wo.winfixwidth = true
  vim.api.nvim_win_set_width(win, sidebar_width)
  vim.cmd.edit({ args = { dir }, magic = { file = false, bar = false } })
  vim.api.nvim_win_set_width(win, sidebar_width)
  if reveal then
    vim.fn.search("\\V\\^" .. vim.fn.escape(reveal, "\\") .. "\\$", "cw")
  end
  map_sidebar_keys(win)
end

local function right_win(sidebar)
  local best, best_col
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if win ~= sidebar and vim.api.nvim_win_is_valid(win) and not vim.w[win][sidebar_flag] then
      local col = vim.fn.win_screenpos(win)[2]
      if not best_col or col > best_col then
        best, best_col = win, col
      end
    end
  end
  return best
end

-- Ctrl-w opens Wezterm. Kitty used to consume Ctrl+Shift+, and Ctrl+Shift+.
-- for moving tabs. With Neovim's keyboard protocol those chords arrive as < and >.
local function resize_sidebar(delta)
  local win = vim.api.nvim_get_current_win()
  if not vim.w[win][sidebar_flag] then
    return
  end
  vim.api.nvim_win_set_width(win, math.max(16, vim.api.nvim_win_get_width(win) + delta))
end

-- Same idea as Neo-tree's "e" (toggle_auto_expand_width): 24, or wide enough for the names.
local function toggle_expand_width()
  local win = vim.api.nvim_get_current_win()
  if not vim.w[win][sidebar_flag] then
    return
  end
  if vim.api.nvim_win_get_width(win) ~= sidebar_width then
    vim.api.nvim_win_set_width(win, sidebar_width)
    return
  end
  local width = sidebar_width
  for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
    width = math.max(width, vim.fn.strdisplaywidth(line) + 4)
  end
  vim.api.nvim_win_set_width(win, math.min(width, math.floor(vim.o.columns * 0.4)))
end

map_sidebar_keys = function(win)
  local buf = vim.api.nvim_win_get_buf(win)
  local function open_entry()
    local line = vim.api.nvim_get_current_line()
    if line == "" then
      return
    end
    local is_dir = line:sub(-1) == "/"
    local name = is_dir and line:sub(1, -2) or line
    local base = vim.api.nvim_buf_get_name(0):gsub("/+$", "")
    local path = vim.fs.joinpath(base, name)
    if is_dir then
      vim.cmd.edit({ args = { path }, magic = { file = false, bar = false } })
      return
    end
    local sidebar = vim.api.nvim_get_current_win()
    local target = right_win(sidebar)
    if not target then
      vim.cmd("rightbelow vsplit")
      target = vim.api.nvim_get_current_win()
    else
      vim.api.nvim_set_current_win(target)
    end
    vim.cmd.edit({ args = { path }, magic = { file = false, bar = false } })
    if vim.api.nvim_win_is_valid(sidebar) then
      vim.api.nvim_set_current_win(sidebar)
    end
  end
  local open_opts = { buffer = buf, nowait = true, desc = "Open in the window on the right" }
  vim.keymap.set("n", "<CR>", open_entry, open_opts)
  vim.keymap.set("n", "o", open_entry, open_opts)
  vim.keymap.set("n", "<2-LeftMouse>", open_entry, open_opts)
  vim.keymap.set("n", "e", toggle_expand_width, { buffer = buf, nowait = true, desc = "Toggle directory width" })
  local function bind_resize(lhs, delta, desc)
    vim.keymap.set("n", lhs, function()
      resize_sidebar(delta)
    end, { buffer = buf, nowait = true, desc = desc })
  end
  bind_resize("<", -4, "Narrow directory")
  bind_resize("<lt>", -4, "Narrow directory")
  bind_resize(">", 4, "Widen directory")
  bind_resize("<C-S-,>", -4, "Narrow directory")
  bind_resize("<C-S-lt>", -4, "Narrow directory")
  bind_resize("<C-S-.>", 4, "Widen directory")
  bind_resize("<C-S->>", 4, "Widen directory")
  vim.keymap.set("n", "q", function()
    local current = vim.api.nvim_get_current_win()
    if vim.w[current][sidebar_flag] and #vim.api.nvim_list_wins() > 1 then
      vim.api.nvim_win_close(current, false)
    end
  end, { buffer = buf, nowait = true, desc = "Close directory" })
end

-- The browser installs <CR> after FileType, so remap once that has finished.
vim.api.nvim_create_autocmd("BufEnter", {
  callback = function(args)
    local win = vim.api.nvim_get_current_win()
    if vim.bo[args.buf].filetype ~= "directory" or not vim.w[win][sidebar_flag] then
      return
    end
    vim.schedule(function()
      if vim.api.nvim_win_is_valid(win) and vim.w[win][sidebar_flag] and vim.api.nvim_win_get_buf(win) == args.buf then
        map_sidebar_keys(win)
      end
    end)
  end,
})

vim.keymap.set("n", "-", "<Plug>(nvim-dir-up)", { desc = "Open parent directory" })
vim.keymap.set("n", "<leader>-", toggle_sidebar, { desc = "Toggle directory on the left" })

-- ── keymaps (buffer-local, only in directory buffers) ─────────────────────

vim.api.nvim_create_autocmd("FileType", {
  pattern = "directory",
  callback = function(ev)
    local map = function(lhs, fn, desc)
      vim.keymap.set("n", lhs, fn, { buffer = ev.buf, desc = desc, nowait = true })
    end
    map("a", M.create, "Create file/dir")
    map("r", M.rename, "Rename entry")
    map("d", M.delete, "Delete entry")
    map("R", refresh, "Refresh")
  end,
})

return M
