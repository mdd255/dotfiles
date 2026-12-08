-- Helper function to disable specific LSP capabilities
-- Usage: disable_capabilities({ "inlayHintProvider", "documentHighlightProvider" })
local function disable_capabilities(caps_to_disable)
  return function(client, _)
    for _, cap in ipairs(caps_to_disable) do
      client.server_capabilities[cap] = false
    end
  end
end

return {
  {
    "neovim/nvim-lspconfig",
    keys = false,
    opts = {
      servers = {
        ["*"] = {
          keys = false,
        },
        kulala_ls = {},
        graphql = {
          filetypes = { "graphql" },
        },
        tailwindcss = {
          filetypes = { "typescriptreact", "javascriptreact" },
        },
        lua_ls = {
          cmd = { "lua-language-server", "--maxMemoryUsage=1024" },
        },
        biome = {
          cmd = { "biome", "lsp-proxy", "--watcher-kind=none" },
          single_file_support = true,
          root_markers = { "biome.json", "biome.jsonc", ".git" },
          on_attach = disable_capabilities({ "definitionProvider" }),
        },
        clangd = {
          on_attach = disable_capabilities({ "inlayHintProvider" }),
        },
        tsc = {
          cmd = { "tsc", "--lsp", "--stdio" },
          cmd_env = { GOMEMLIMIT = "6GiB" },
          on_attach = function(client, _)
            for _, cap in ipairs({
              "documentFormattingProvider",
              "documentRangeFormattingProvider",
              "documentHighlightProvider",
              "inlayHintProvider",
            }) do
              client.server_capabilities[cap] = false
            end
            client.server_capabilities.semanticTokensProvider = nil
          end,
        },
      },
    },
  },
  {
    "mason-org/mason.nvim",
    keys = {
      { "<Leader>cm", false },
      { "<Leader>m", "<cmd>Mason<Cr>", desc = "Mason" },
    },
    opts = {
      ensure_installed = {
        "json-lsp",
        "biome",
        "stylua",
        "gopls",
        "tailwindcss-language-server",
        "docker-language-server",
        "tsc",
        "graphql-language-service-cli",
      },
      ui = { scrollbar = false },
    },
  },
  {
    "stevearc/conform.nvim",
    dependencies = { "mason.nvim" },
    lazy = true,
    cmd = "ConformInfo",
    keys = false,
    opts = {
      formatters_by_ft = {
        lua = { "stylua" },
        http = {},
        python = {},
        rust = { "rustfmt", lsp_format = "fallback" },
        javascript = { "biome", stop_after_first = true },
        typescript = { "biome", stop_after_first = true },
      },
    },
  },
}
