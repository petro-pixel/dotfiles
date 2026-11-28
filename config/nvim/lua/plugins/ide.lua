return {
  -- Інструменти, які Mason ставить автоматично
  {
    "mason-org/mason.nvim",
    opts = {
      ensure_installed = {
        "basedpyright", "ruff", "debugpy",          -- Python
        "codelldb",                                 -- налагодження C / C++ / Rust
        "clang-format",                             -- форматування C / C++
        "tree-sitter-cli",                          -- збірка парсерів підсвітки
        "taplo", "marksman",                        -- TOML, Markdown
      },
    },
  },
  -- clangd: більше підказок, автоімпорти
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        clangd = {
          mason = false, -- системний clangd 22 з Ubuntu
          cmd = {
            "clangd", "--background-index", "--clang-tidy", "--header-insertion=iwyu",
            "--completion-style=detailed", "--function-arg-placeholders", "--fallback-style=llvm",
          },
        },
      },
      inlay_hints = { enabled = true },
    },
  },
  -- Тести: Python (pytest) і Rust (cargo test через rustaceanvim)
  { "nvim-neotest/neotest-python" },
  {
    "nvim-neotest/neotest",
    opts = { adapters = { ["neotest-python"] = { runner = "pytest" }, ["rustaceanvim.neotest"] = {} } },
  },
}
