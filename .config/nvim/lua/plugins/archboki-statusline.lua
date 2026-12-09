local M = {}

local branch = ""
local enabled = false
local arrow_r, arrow_l = vim.fn.nr2char(0xe0b0), vim.fn.nr2char(0xe0b2)
local thin_r, thin_l = vim.fn.nr2char(0xe0b1), vim.fn.nr2char(0xe0b3)
local group = vim.api.nvim_create_augroup("ArchbokiStatusline", { clear = true })

-- active style: keep exactly one line uncommented, or run :StatuslineStyle <name> to rewrite this block
local style
style = "archboki"
-- style = "flat"
-- style = "powerline"
local styles = { "flat", "powerline", "archboki" }

local modes = {
  n = { "NORMAL", "normal" }, no = { "O-PENDING", "normal" },
  i = { "INSERT", "insert" }, ic = { "INSERT", "insert" },
  v = { "VISUAL", "visual" }, V = { "V-LINE", "visual" }, ["\22"] = { "V-BLOCK", "visual" },
  s = { "SELECT", "visual" }, S = { "S-LINE", "visual" }, ["\19"] = { "S-BLOCK", "visual" },
  R = { "REPLACE", "replace" }, Rv = { "V-REPLACE", "replace" },
  c = { "COMMAND", "command" }, cv = { "EX", "command" }, ce = { "EX", "command" },
  r = { "PROMPT", "command" }, rm = { "MORE", "command" }, ["r?"] = { "CONFIRM", "command" },
  ["!"] = { "SHELL", "command" }, t = { "TERMINAL", "command" },
}

local function hl_color(attr, names, fallback)
  for _, name in ipairs(names) do
    local c = vim.api.nvim_get_hl(0, { name = name, link = false })[attr]
    if c then return c end
  end
  return fallback
end

-- contrast logic adapted from lualine.nvim's auto theme (MIT, (c) 2020-2021 shadmansaleh)
local contrast_threshold = 0.3
local brightness_step = 10

local function split(c) return math.floor(c / 65536) % 256, math.floor(c / 256) % 256, c % 256 end
local function join_rgb(r, g, b) return r * 65536 + g * 256 + b end
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

local function brightness(c)
  local r, g, b = split(c)
  return (r * 2 + g * 3 + b) / 6 / 256
end

local function average(c)
  local r, g, b = split(c)
  return (r + g + b) / 3 / 256
end

local function scale(c, percent)
  local r, g, b = split(c)
  local function f(v) return math.floor(clamp(v + v * percent / 100, 0, 255)) end
  return join_rgb(f(r), f(g), f(b))
end

local function shift(c, amount)
  local r, g, b = split(c)
  return join_rgb(clamp(r + amount, 0, 255), clamp(g + amount, 0, 255), clamp(b + amount, 0, 255))
end

local function with_contrast(fg, bg)
  local bg_avg = average(bg)
  local step = bg_avg > 0.5 and -5 or 5
  local i = 1
  while math.abs(average(fg) - bg_avg) < contrast_threshold and i < 25 do
    fg = shift(fg, step)
    i = i + 1
  end
  return fg
end

-- schemes with a bright StatusLine bg: draw the middle bar text in the Normal bg color
local dark_bar_text = { desert = true, evening = true }

local function define_highlights()
  local colors = {
    normal = hl_color("bg", { "PmenuSel", "PmenuThumb", "TabLineSel" }, 0x888888),
    insert = hl_color("fg", { "String", "MoreMsg" }, 0x888888),
    replace = hl_color("fg", { "Number", "Type" }, 0x888888),
    visual = hl_color("fg", { "Special", "Boolean", "Constant" }, 0x888888),
    command = hl_color("fg", { "Identifier" }, 0x888888),
    back1 = hl_color("bg", { "Normal", "StatusLineNC" }, 0x000000),
    fore = hl_color("fg", { "Normal", "StatusLine" }, 0xffffff),
    back2 = hl_color("bg", { "StatusLine" }, 0x000000),
  }
  local normal_bg = hl_color("bg", { "Normal" }, nil)
  if normal_bg then
    local percent = brightness(normal_bg) > 0.5 and -brightness_step or brightness_step
    for name, c in pairs(colors) do colors[name] = scale(c, percent) end
  end
  local back1, back2 = colors.back1, colors.back2
  for _, mode in ipairs({ "normal", "insert", "replace", "visual", "command" }) do
    local color = colors[mode]
    vim.api.nvim_set_hl(0, "StlA_" .. mode, { bg = color, fg = with_contrast(back1, color), bold = true })
    vim.api.nvim_set_hl(0, "StlB_" .. mode, { bg = back1, fg = with_contrast(color, back1) })
    vim.api.nvim_set_hl(0, "StlCapA_" .. mode, { fg = color, bg = back2 })
    vim.api.nvim_set_hl(0, "StlCapB_" .. mode, { fg = back1, bg = back2 })
    vim.api.nvim_set_hl(0, "StlSepAB_" .. mode, { fg = color, bg = back1 })
    vim.api.nvim_set_hl(0, "StlSepBA_" .. mode, { fg = back1, bg = color })
  end
  local bar_fg = with_contrast(colors.fore, back2)
  if dark_bar_text[vim.g.colors_name] and normal_bg then bar_fg = normal_bg end
  vim.api.nvim_set_hl(0, "StlC", { bg = back2, fg = bar_fg })
  vim.api.nvim_set_hl(0, "StlSepCB", { fg = back2, bg = back1 })
end

local function refresh_branch()
  local dir = vim.fn.expand("%:p:h")
  if dir == "" or vim.fn.isdirectory(dir) == 0 then dir = vim.fn.getcwd() end
  vim.system({ "git", "-C", dir, "branch", "--show-current" }, { text = true }, function(r)
    vim.schedule(function()
      branch = r.code == 0 and vim.trim(r.stdout) or ""
      vim.cmd.redrawstatus()
    end)
  end)
end

local function diagnostics()
  local count = vim.diagnostic.count(0)
  local out = {}
  for _, s in ipairs({ { vim.diagnostic.severity.ERROR, "E" }, { vim.diagnostic.severity.WARN, "W" },
    { vim.diagnostic.severity.INFO, "I" }, { vim.diagnostic.severity.HINT, "H" } }) do
    if count[s[1]] then out[#out + 1] = s[2] .. count[s[1]] end
  end
  return table.concat(out, " ")
end

local function filename()
  local name = vim.fn.expand("%:t")
  if name == "" then name = "[No Name]" end
  if vim.bo.modified then name = name .. " [+]" end
  if not vim.bo.modifiable or vim.bo.readonly then name = name .. " [-]" end
  return name:gsub("%%", "%%%%")
end

local function fileformat()
  local icons = { unix = vim.fn.nr2char(0xe712), dos = vim.fn.nr2char(0xe70f), mac = vim.fn.nr2char(0xe711) }
  return icons[vim.bo.fileformat] or vim.bo.fileformat
end

local function filetype()
  local ft = vim.bo.filetype
  if ft == "" then return "" end
  local ok, icons = pcall(require, "mini.icons")
  local icon = ok and icons.get("filetype", ft) or ""
  return (icon ~= "" and icon .. " " or "") .. ft
end

local function progress()
  local line, total = vim.fn.line("."), vim.fn.line("$")
  if line == 1 then return "Top" end
  if line == total then return "Bot" end
  return math.floor(line / total * 100) .. "%%"
end

local function join(parts, sep)
  local out = {}
  for _, p in ipairs(parts) do
    if p ~= "" then out[#out + 1] = p end
  end
  return table.concat(out, sep or " ")
end

local function hl(g) return "%#" .. g .. "#" end

local renderers = {}

function renderers.flat(m, mode, left_b, right)
  local a, b = "StlA_" .. m, "StlB_" .. m
  return table.concat({
    hl(a), " ", mode, " ",
    hl(b), " ", left_b, " ",
    hl("StlC"), " ", filename(), "%=",
    right, " ",
    hl(b), " ", progress(), " ",
    hl(a), " %l:%c ",
  })
end

function renderers.powerline(m, mode, _, right)
  local a, b = "StlA_" .. m, "StlB_" .. m
  local left_b = join({ branch, diagnostics() }, " " .. thin_r .. " ")
  local out = { hl(a), " ", mode, " " }
  if left_b ~= "" then
    vim.list_extend(out, { hl("StlSepAB_" .. m), arrow_r, hl(b), " ", left_b, " ", hl("StlCapB_" .. m), arrow_r })
  else
    vim.list_extend(out, { hl("StlCapA_" .. m), arrow_r })
  end
  vim.list_extend(out, { hl("StlC"), " ", filename(), "%=", right, " " })
  vim.list_extend(out, { hl("StlCapB_" .. m), arrow_l, hl(b), " ", progress(), " ",
    hl("StlSepAB_" .. m), arrow_l, hl(a), " %l:%c " })
  return table.concat(out)
end

function renderers.archboki(m, mode, left_b, right)
  local a, b = "StlA_" .. m, "StlB_" .. m
  local out = { hl(a), " ", mode, " " }
  if left_b ~= "" then
    vim.list_extend(out, { hl("StlSepAB_" .. m), arrow_r, hl(b), " ", left_b, " ", hl("StlCapB_" .. m), arrow_r })
  else
    vim.list_extend(out, { hl("StlCapA_" .. m), arrow_r })
  end
  vim.list_extend(out, { hl("StlC"), " ", filename(), "%=", right, " " })
  vim.list_extend(out, { hl("StlSepCB"), arrow_r, hl(b), " ", progress(), " ",
    hl("StlSepBA_" .. m), arrow_r, hl(a), " %l:%c " })
  return table.concat(out)
end

function M.render()
  local drawn = tonumber(vim.g.actual_curwin)
  if drawn and drawn ~= vim.api.nvim_get_current_win() then
    return hl("StatusLineNC") .. " " .. filename() .. "%="
  end
  local mode = modes[vim.api.nvim_get_mode().mode] or { "NORMAL", "normal" }
  local enc = vim.bo.fileencoding ~= "" and vim.bo.fileencoding or vim.o.encoding
  local left_b = join({ branch, diagnostics() })
  local sep = style == "powerline" and " " .. thin_l .. " " or " "
  local right = join({ enc ~= "utf-8" and enc or "", fileformat(), filetype() }, sep)
  return (renderers[style] or renderers.archboki)(mode[2], mode[1], left_b, right)
end

function M.enable()
  if enabled then return end
  enabled = true
  define_highlights()
  vim.o.statusline = "%{%v:lua.require'plugins.archboki-statusline'.render()%}"
  vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = define_highlights })
  vim.api.nvim_create_autocmd({ "BufEnter", "DirChanged", "FocusGained" }, { group = group, callback = refresh_branch })
  vim.api.nvim_create_autocmd("DiagnosticChanged", { group = group, command = "redrawstatus" })
  refresh_branch()
end

function M.disable()
  if not enabled then return end
  enabled = false
  vim.api.nvim_clear_autocmds({ group = group })
  vim.o.statusline = ""
end

local function persist(name)
  local path = debug.getinfo(1, "S").source:sub(2)
  local lines = vim.fn.readfile(path)
  for i, l in ipairs(lines) do
    local n = l:match('^%s*%-*%s*style = "(%w+)"%s*$')
    if n then lines[i] = (n == name and "" or "-- ") .. 'style = "' .. n .. '"' end
  end
  vim.fn.writefile(lines, path)
end

function M.set_style(name)
  if not vim.tbl_contains(styles, name) then
    vim.notify("statusline: unknown style '" .. tostring(name) .. "' (" .. table.concat(styles, ", ") .. ")", vim.log.levels.ERROR)
    return
  end
  style = name
  persist(name)
  M.enable()
  vim.cmd.redrawstatus()
end

function M.toggle()
  if enabled then M.disable() else M.enable() end
end

vim.api.nvim_create_user_command("StatuslineToggle", M.toggle, {})
vim.api.nvim_create_user_command("StatuslineStyle", function(o) M.set_style(o.args) end, {
  nargs = 1,
  complete = function() return styles end,
})

M.enable()

return M
