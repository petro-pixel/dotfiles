return {
  -- Claude Code всередині Neovim (панель праворуч, diff-и зі згодою, відправка вибраного)
  {
    "coder/claudecode.nvim",
    dependencies = { "folke/snacks.nvim" },
    opts = { terminal = { split_side = "right", split_width_percentage = 0.38 } },
    keys = {
      { "<leader>a", nil, desc = "Claude Code" },
      { "<leader>ac", "<cmd>ClaudeCode<cr>", desc = "Claude: показати/сховати" },
      { "<leader>af", "<cmd>ClaudeCodeFocus<cr>", desc = "Claude: фокус" },
      { "<leader>ar", "<cmd>ClaudeCode --resume<cr>", desc = "Claude: відновити сесію" },
      { "<leader>aC", "<cmd>ClaudeCode --continue<cr>", desc = "Claude: продовжити" },
      { "<leader>am", "<cmd>ClaudeCodeSelectModel<cr>", desc = "Claude: модель" },
      { "<leader>ab", "<cmd>ClaudeCodeAdd %<cr>", desc = "Claude: додати цей файл" },
      { "<leader>as", "<cmd>ClaudeCodeSend<cr>", mode = "v", desc = "Claude: надіслати вибране" },
      { "<leader>aa", "<cmd>ClaudeCodeDiffAccept<cr>", desc = "Claude: прийняти diff" },
      { "<leader>ad", "<cmd>ClaudeCodeDiffDeny<cr>", desc = "Claude: відхилити diff" },
    },
  },

  -- Git: повний diff / історія файлу / merge-конфлікти
  {
    "sindrets/diffview.nvim",
    cmd = { "DiffviewOpen", "DiffviewClose", "DiffviewFileHistory" },
    keys = {
      { "<leader>gD", "<cmd>DiffviewOpen<cr>", desc = "Diffview: усі зміни" },
      { "<leader>gH", "<cmd>DiffviewFileHistory %<cr>", desc = "Історія цього файлу" },
      { "<leader>gC", "<cmd>DiffviewClose<cr>", desc = "Закрити Diffview" },
    },
    opts = {},
  },
}
