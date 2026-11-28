-- Опції (завантажуються до плагінів). Стандартні: https://www.lazyvim.org/configuration/general

-- Python: basedpyright ставиться через pip (не потрібен Node.js) + ruff
vim.g.lazyvim_python_lsp = "basedpyright"
vim.g.lazyvim_python_ruff = "ruff"

local o = vim.opt
o.relativenumber = true
o.scrolloff = 8
o.wrap = false
o.colorcolumn = "100"
o.spelllang = { "en", "uk" }

-- Команди працюють і на українській розкладці (й→q, ц→w, …)
o.langmap = "ФИСВУАПРШОЛДЬТЩЗЙКІЕГМЦЧНЯ;ABCDEFGHIJKLMNOPQRSTUVWXYZ,"
  .. "фисвуапршолдьтщзйкіегмцчня;abcdefghijklmnopqrstuvwxyz"
