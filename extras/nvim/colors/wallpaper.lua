-- Theme switcher colours, built on tokyonight so every plugin stays covered.
local f = io.open(vim.fn.expand("~/.config/theme/current.json"))
if not f then
  return require("tokyonight").load({ style = "night" })
end
local c = vim.json.decode(f:read("*a")).colors
f:close()

local styles = require("tokyonight.colors").styles
styles.wallpaper = function()
  return vim.tbl_extend("force", vim.deepcopy(styles.night), {
    bg = c.bg, bg_dark = c.bg, bg_dark1 = c.bg, bg_highlight = c.raised,
    fg = c.text, fg_dark = c.text, fg_gutter = c.line, comment = c.muted,
    dark3 = c.muted, dark5 = c.muted, terminal_black = c.muted,
    blue = c.accent, blue0 = c.line, blue1 = c.cyan, blue2 = c.cyan, blue5 = c.cyan, blue6 = c.cyan,
    cyan = c.cyan, teal = c.cyan, green = c.green, green1 = c.cyan, green2 = c.green,
    magenta = c.accent2, magenta2 = c.magenta, purple = c.magenta,
    orange = c.yellow, yellow = c.yellow, red = c.red, red1 = c.red,
  })
end
require("tokyonight").load({ style = "wallpaper", cache = false })
vim.g.colors_name = "wallpaper"
