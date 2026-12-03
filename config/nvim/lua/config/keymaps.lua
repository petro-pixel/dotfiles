-- Свої клавіші (додатково до LazyVim). <leader> = Пробіл
local map = vim.keymap.set

-- Запуск / збірка поточного файлу чи проєкту в терміналі знизу
local function run(build_only)
  vim.cmd("silent! write")
  local file = vim.fn.expand("%:p")
  local name = vim.fn.expand("%:t:r")
  local ft = vim.bo.filetype
  local root = LazyVim.root()
  local has = function(f) return vim.uv.fs_stat(root .. "/" .. f) ~= nil end
  local q = vim.fn.shellescape
  local cmd
  if ft == "c" or ft == "cpp" then
    if has("CMakeLists.txt") then
      cmd = "cmake -S . -B build -DCMAKE_BUILD_TYPE=Debug -DCMAKE_EXPORT_COMPILE_COMMANDS=ON && cmake --build build"
    elseif has("Makefile") then
      cmd = build_only and "make" or "make && (make run 2>/dev/null || true)"
    else
      local cc = ft == "c" and "gcc -std=c17" or "g++ -std=c++20"
      local out = "/tmp/nvim-run-" .. name
      cmd = string.format("%s -g -O0 -Wall -Wextra %s -o %s -lm", cc, q(file), q(out))
      if not build_only then cmd = cmd .. " && " .. q(out) end
    end
  elseif ft == "python" then
    local py = has(".venv/bin/python") and (root .. "/.venv/bin/python") or "python3"
    cmd = q(py) .. " " .. q(file)
  elseif ft == "rust" then
    if has("Cargo.toml") then cmd = build_only and "cargo build" or "cargo run"
    else
      local out = "/tmp/nvim-run-" .. name
      cmd = string.format("rustc -g %s -o %s", q(file), q(out)) .. (build_only and "" or " && " .. q(out))
    end
  else
    vim.notify("Не знаю, як запустити тип файлу: " .. ft, vim.log.levels.WARN)
    return
  end
  Snacks.terminal(cmd .. "; echo; echo '[Enter — закрити]'; read _", { cwd = root, win = { position = "bottom", height = 0.35 } })
end
map("n", "<leader>rr", function() run(false) end, { desc = "Запустити файл/проєкт" })
map("n", "<leader>rb", function() run(true) end, { desc = "Зібрати" })
map("n", "<F5>", function() run(false) end, { desc = "Запустити" })

-- Зручності
map("n", "<C-s>", "<cmd>w<cr>", { desc = "Зберегти" })
map("i", "jk", "<esc>", { desc = "Вийти з режиму вставки" })
map("i", "ол", "<esc>", { desc = "Вийти з режиму вставки (укр. розкладка)" })

pcall(function() require("which-key").add({ { "<leader>r", group = "Запуск / збірка", icon = "󰐊" } }) end)

-- Керування завданнями (Overseer): <leader>ow — список, <leader>oo — вибрати й запустити
-- Git: <leader>gg lazygit, <leader>gb blame, <leader>gh* hunks (gitsigns) — з LazyVim
require("config.mouse")
