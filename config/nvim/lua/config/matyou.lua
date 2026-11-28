-- Тема з кольорів робочого столу (Material You, ~/.config/hypr/colors.json).
-- Змінюєш шпалери через Win+W — Neovim перефарбовується сам.
local M = {}
local path = vim.fn.expand("~/.config/hypr/colors.json")

local function read()
  local f = io.open(path, "r")
  if not f then return nil end
  local ok, c = pcall(vim.json.decode, f:read("*a"))
  f:close()
  return ok and c or nil
end

function M.apply()
  local c = read()
  local ok, base16 = pcall(require, "mini.base16")
  if not (c and ok) then
    vim.cmd.colorscheme("tokyonight")
    return
  end
  local h = function(k) return "#" .. c[k] end
  base16.setup({
    palette = {
      base00 = h("surface"),                base01 = h("surface_container"),
      base02 = h("surface_container_high"), base03 = h("outline"),
      base04 = h("on_surface_variant"),     base05 = h("on_surface"),
      base06 = h("on_primary_container"),   base07 = h("on_surface"),
      base08 = h("term_red"),               base09 = h("tertiary"),
      base0A = h("term_yellow"),            base0B = h("term_green"),
      base0C = h("term_cyan"),              base0D = h("primary"),
      base0E = h("term_magenta"),           base0F = h("error"),
    },
    use_cterm = true,
  })
  vim.g.colors_name = "matyou"
  -- прозоре тло, щоб було видно розмиття foot
  for _, g in ipairs({ "Normal", "NormalNC", "SignColumn", "LineNr", "FoldColumn", "EndOfBuffer" }) do
    vim.api.nvim_set_hl(0, g, { fg = vim.api.nvim_get_hl(0, { name = g }).fg, bg = "NONE" })
  end
  vim.api.nvim_set_hl(0, "CursorLine", { bg = h("surface_container") })
  vim.api.nvim_set_hl(0, "Visual", { bg = h("primary_container") })
  vim.api.nvim_set_hl(0, "FloatBorder", { fg = h("primary"), bg = h("surface_container") })
  vim.api.nvim_set_hl(0, "NormalFloat", { bg = h("surface_container") })
  vim.api.nvim_set_hl(0, "Comment", { fg = h("outline"), italic = true })
end

-- стежити за зміною теми
function M.watch()
  if M._w then return end
  M._w = vim.uv.new_fs_event()
  M._w:start(vim.fn.fnamemodify(path, ":h"), {}, vim.schedule_wrap(function(_, name)
    if name == "colors.json" then
      vim.defer_fn(function()
        M.apply()
        vim.cmd("doautocmd ColorScheme")
      end, 200)
    end
  end))
end

return M
