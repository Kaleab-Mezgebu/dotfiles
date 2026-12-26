-- Theme switcher: use the wallpaper colours, and follow them while Neovim is open.
return {
  {
    "LazyVim/LazyVim",
    opts = {
      colorscheme = function()
        vim.cmd.colorscheme("wallpaper")
        local watcher = vim.uv.new_fs_event()
        if watcher then
          watcher:start(vim.fn.expand("~/.config/theme"), {}, function(_, file)
            if file == "current.json" then
              vim.schedule(function()
                pcall(vim.cmd.colorscheme, "wallpaper")
              end)
            end
          end)
        end
      end,
    },
  },
}
