-- 空格作为下方 <leader> 快捷键的前缀。
vim.g.mapleader = " "

-- 编辑选项，包括行号、搜索、分屏、跨会话撤销和系统剪贴板。
vim.o.number = true
vim.o.relativenumber = true
vim.o.ignorecase = true
vim.o.smartcase = true
vim.o.splitbelow = true
vim.o.splitright = true
vim.o.undofile = true
vim.o.clipboard = "unnamedplus"
vim.o.spelllang = { "en", "cjk" }

-- 使用 Neovim 随附的 Catppuccin 主题。
vim.cmd.colorscheme("catppuccin")

-- 插入模式下连按 jj 返回普通模式。
vim.keymap.set("i", "jj", "<Esc>", { silent = true })

-- 普通模式下的 SPC 快捷键。用 fzf 筛选命令、缓冲区和文件。
vim.keymap.set("n", "<leader><Space>", "<Cmd>FzfLua commands<CR>", { desc = "搜索命令" })
vim.keymap.set("n", "<leader>bb", "<Cmd>FzfLua buffers<CR>", { desc = "切换缓冲区" })
vim.keymap.set("n", "<leader>bd", "<Cmd>bdelete<CR>", { desc = "关闭当前缓冲区" })
vim.keymap.set("n", "<leader>ff", "<Cmd>FzfLua files<CR>", { desc = "查找文件" })
vim.keymap.set("n", "<leader>fs", "<Cmd>write<CR>", { desc = "保存文件" })
vim.keymap.set("n", "<leader>fr", "<Cmd>FzfLua oldfiles<CR>", { desc = "最近文件" })
vim.keymap.set("n", "<leader>wv", "<C-w>v", { desc = "左右分屏" })
vim.keymap.set("n", "<leader>ws", "<C-w>s", { desc = "上下分屏" })
vim.keymap.set("n", "<leader>wd", "<Cmd>close<CR>", { desc = "关闭窗口" })
vim.keymap.set("n", "<leader>qq", "<Cmd>confirm qall<CR>", { desc = "退出 Neovim" })
vim.keymap.set("n", "<leader>zz", "<Cmd>suspend<CR>", { desc = "挂起 Neovim" })

-- 底部终端复用同一个 shell，隐藏时保留进程和输出。
local terminal_buffer
local function toggle_terminal()
  local window = terminal_buffer and vim.fn.bufwinid(terminal_buffer) or -1
  if window == vim.api.nvim_get_current_win() then
    if vim.fn.winnr("$") == 1 then
      vim.cmd.enew()
    else
      vim.api.nvim_win_hide(window)
    end
    return
  end

  local running = terminal_buffer and vim.api.nvim_buf_is_loaded(terminal_buffer)
    and vim.fn.jobwait({ vim.bo[terminal_buffer].channel }, 0)[1] == -1

  if running then
    if window == -1 then
      vim.api.nvim_open_win(terminal_buffer, true, { win = -1, split = "below", height = 12 })
    else
      vim.api.nvim_set_current_win(window)
    end
  else
    if vim.api.nvim_win_is_valid(window) then
      vim.api.nvim_set_current_win(window)
      vim.cmd.enew()
    else
      vim.cmd("botright 12new")
    end
    vim.cmd.terminal()
    terminal_buffer = vim.api.nvim_get_current_buf()
    vim.bo[terminal_buffer].buflisted = false
  end

  vim.cmd.startinsert()
end

vim.keymap.set({ "n", "t" }, { "<C-`>", "<F12>" }, toggle_terminal, { desc = "切换终端" })
vim.keymap.set("n", "<leader>tt", toggle_terminal, { desc = "切换终端" })

-- 将 Quarto 的 .qmd 文件识别为 Markdown，以便使用同一套渲染。
vim.filetype.add({ extension = { qmd = "markdown" } })

-- 通过 vim.pack 管理插件。需要新插件时，在列表里填入它的 Git 仓库地址。
vim.pack.add({
  "https://github.com/MeanderingProgrammer/render-markdown.nvim",
  "https://github.com/folke/which-key.nvim",
  "https://github.com/ibhagwan/fzf-lua",
  "https://github.com/kylechui/nvim-surround",
  "https://github.com/neovim/nvim-lspconfig",
  "https://github.com/nvim-treesitter/nvim-treesitter",
})

-- 按下 SPC 后显示快捷键，分组使用下方的名称。
require("which-key").setup({
  spec = {
    { "<leader>b", group = "缓冲区" },
    { "<leader>f", group = "文件" },
    { "<leader>t", group = "终端" },
    { "<leader>w", group = "窗口" },
    { "<leader>q", group = "退出" },
  },
})

-- 有解析器和高亮规则时启用 Tree-sitter，否则使用普通语法高亮。
-- 用 :TSInstall <语言> 按需安装解析器。
vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("TreesitterHighlight", { clear = true }),
  desc = "为已有解析器和高亮查询的文件启用 Tree-sitter",
  callback = function(event)
    local lang = vim.treesitter.language.get_lang(event.match)
    if lang and vim.npcall(vim.treesitter.query.get, lang, "highlights") then
      vim.treesitter.start(event.buf, lang)
    else
      vim.treesitter.stop(event.buf)
    end
  end,
})

-- 语言服务器连接后，启用 Neovim 内置的 LSP 自动补全。
vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("LocalLsp", { clear = true }),
  callback = function(event)
    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if client and client:supports_method("textDocument/completion", event.buf) then
      vim.lsp.completion.enable(true, client.id, event.buf)
      vim.bo[event.buf].complete = "o"
      vim.bo[event.buf].completeopt = "menu,menuone,noselect"
      vim.bo[event.buf].autocomplete = true
    end
  end,
})

-- 启动时按顺序选择 PATH 中第一个可用的服务器。ts_ls 的 cmd 是函数，直接检查命令名。
for _, candidates in ipairs({
  { "clangd" },
  { "ts_ls", "vtsls" },
  { "lua_ls" },
  { "basedpyright", "pyright", "ty", "pylsp", "jedi_language_server" },
  { "rust_analyzer" },
  { "zls" },
}) do
  for _, name in ipairs(candidates) do
    local config = vim.lsp.config[name]
    if config then
      local command = name == "ts_ls" and "typescript-language-server"
        or (type(config.cmd) == "table" and config.cmd[1])
      if command and vim.fn.executable(command) == 1 then
        vim.lsp.enable(name)
        break
      end
    end
  end
end
