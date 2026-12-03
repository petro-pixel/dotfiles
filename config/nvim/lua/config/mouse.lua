-- Мишка + «звичні» IDE-комбінації
local map = vim.keymap.set
local o = vim.opt

o.mouse = "a"
o.mousemodel = "popup_setpos" -- права кнопка: ставить курсор і відкриває меню
o.mousescroll = "ver:3,hor:6"
o.smoothscroll = true
o.clipboard = "unnamedplus"

-- Подвійний клік — слово, потрійний — рядок (рідні). Ctrl+клік — перейти до визначення
map("n", "<C-LeftMouse>", "<LeftMouse><cmd>lua vim.lsp.buf.definition()<cr>", { desc = "До визначення" })
-- Alt+клік — показати документацію
map("n", "<A-LeftMouse>", "<LeftMouse><cmd>lua vim.lsp.buf.hover()<cr>", { desc = "Документація" })
-- Назад / вперед бічними кнопками миші
map("n", "<X1Mouse>", "<C-o>", { desc = "Назад" })
map("n", "<X2Mouse>", "<C-i>", { desc = "Вперед" })

-- Буфер обміну як у звичайних редакторах
map("v", "<C-c>", '"+y', { desc = "Копіювати" })
map("v", "<C-x>", '"+d', { desc = "Вирізати" })
map({ "i", "c" }, "<C-v>", "<C-r>+", { desc = "Вставити" })
map("n", "<C-z>", "u", { desc = "Скасувати" })
map("i", "<C-z>", "<C-o>u", { desc = "Скасувати" })
map({ "n", "i" }, "<C-S-z>", "<cmd>redo<cr>", { desc = "Повернути" })

-- Пошук, коментар, швидкі дії
map({ "n", "i" }, "<C-p>", function() Snacks.picker.files() end, { desc = "Знайти файл" })
map({ "n", "i" }, "<C-e>", function() Snacks.explorer() end, { desc = "Файловий провідник" })
map({ "n", "i" }, "<C-`>", function() Snacks.terminal() end, { desc = "Термінал" })
map("n", "<C-_>", "gcc", { remap = true, desc = "Коментар (Ctrl+/)" })
map("v", "<C-_>", "gc", { remap = true, desc = "Коментар (Ctrl+/)" })
map("i", "<C-_>", "<esc>gcca", { remap = true, desc = "Коментар (Ctrl+/)" })
map({ "n", "i" }, "<F2>", vim.lsp.buf.rename, { desc = "Перейменувати" })
map({ "n", "i" }, "<F12>", vim.lsp.buf.definition, { desc = "До визначення" })
map({ "n", "i" }, "<S-F12>", vim.lsp.buf.references, { desc = "Усі використання" })
map({ "n", "i" }, "<F6>", "<cmd>wa<cr>", { desc = "Зберегти все" })

-- Контекстне меню правої кнопки
vim.cmd([[
  aunmenu PopUp
  anoremenu PopUp.Перейти\ до\ визначення  <cmd>lua vim.lsp.buf.definition()<cr>
  anoremenu PopUp.Усі\ використання        <cmd>lua Snacks.picker.lsp_references()<cr>
  anoremenu PopUp.Документація             <cmd>lua vim.lsp.buf.hover()<cr>
  anoremenu PopUp.Перейменувати            <cmd>lua vim.lsp.buf.rename()<cr>
  anoremenu PopUp.Дії\ коду\ (fix)         <cmd>lua vim.lsp.buf.code_action()<cr>
  anoremenu PopUp.Форматувати              <cmd>lua LazyVim.format({ force = true })<cr>
  anoremenu PopUp.-1-                      <Nop>
  vnoremenu PopUp.Копіювати                "+y
  vnoremenu PopUp.Вирізати                 "+d
  anoremenu PopUp.Вставити                 "+p
  vnoremenu PopUp.Коментувати              gc
  anoremenu PopUp.-2-                      <Nop>
  anoremenu PopUp.Git.Blame\ рядка         <cmd>lua Snacks.git.blame_line()<cr>
  anoremenu PopUp.Git.Hunk\ diff           <cmd>lua require("gitsigns").preview_hunk()<cr>
  anoremenu PopUp.Git.Скасувати\ hunk      <cmd>lua require("gitsigns").reset_hunk()<cr>
  anoremenu PopUp.Git.lazygit              <cmd>lua Snacks.lazygit()<cr>
  anoremenu PopUp.-3-                      <Nop>
  anoremenu PopUp.▶\ Запустити             <F5>
  anoremenu PopUp.Спитати\ Claude          <cmd>ClaudeCodeAdd %<cr>
]])
