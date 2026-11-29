{...}: {
  flake.modules.nixos.vim = {
    config,
    lib,
    pkgs,
    inputs,
    pkgs-unstable ? pkgs,
    ...
  }: let
    cfg = config.programs.nvim;
    keymaps = import ./_vim_keymaps.nix;
  in {
    options.programs.nvim = {
      enable = lib.mkEnableOption "Henrik's Neovim configuration";
    };
    config = lib.mkIf cfg.enable {
      programs.nixvim = {
        enable = true;
        nixpkgs.source = inputs.nixpkgs;
        # package = pkgs-unstable.neovim-unwrapped;
        globals.mapleader = " ";

        colorschemes.gruvbox = {
          enable = true;
          settings.transparent_mode = true;
        };

        opts = {
          number = true;
          relativenumber = true;
          smartindent = true;
          shiftwidth = 2;
          tabstop = 2;
          whichwrap = "b,s,<,>,[,],h,l";
          scrolloff = 5;
          smoothscroll = true;
          ignorecase = true;
          smartcase = true;

          # New: quality of life
          undofile = true; # persistent undo across sessions
          clipboard = "unnamedplus"; # yank/paste <-> wayland clipboard (wl-clipboard)
          termguicolors = true;
          splitright = true;
          splitbelow = true;
          signcolumn = "yes"; # stop the gutter jumping when diagnostics appear
          updatetime = 300; # faster CursorHold / gitsigns blame
        };

        extraPackages = with pkgs-unstable; [
          nixd
          alejandra
          statix
          deadnix
          fd
          ripgrep
          lazygit
          claude-agent-acp
          prettierd
        ];

        dependencies.roslyn_ls.package = pkgs-unstable.roslyn-ls;

        keymaps = keymaps;

        files."ftplugin/cs.lua".opts = {
          shiftwidth = 4;
          tabstop = 4;
        };

        files."ftplugin/markdown.lua".opts = {
          wrap = true;
          linebreak = true;
          breakindent = true;
          spell = true;
          conceallevel = 2;
        };

        plugins.lualine = {
          enable = true;
          settings.sections.lualine_x = [
            {
              __raw = ''
                {
                  "codecompanion",
                  icon = "",
                }
              '';
            }
            "encoding"
            "fileformat"
            "filetype"
          ];
        };

        plugins = {
          telescope = {
            enable = true;
            extensions = {
              fzf-native.enable = true;
              ui-select.enable = true;
            };
            settings = {
              defaults.file_ignore_patterns = [
                "%.git/"
                "node_modules/"
                "build/"
                "dist/"
              ];
              pickers = {
                find_files.hidden = true;
                live_grep.additional_args = ["--hidden"];
              };
            };
          };
          neo-tree.enable = true;
          gitsigns.enable = true;
          which-key.enable = true;
          indent-blankline.enable = true;
          web-devicons.enable = true;

          treesitter = {
            enable = true;
            highlight.enable = true;
            indent.enable = false;
            grammarPackages = with config.programs.nixvim.plugins.treesitter.package.builtGrammars; [
              markdown
              markdown_inline
              yaml
              nix
              c_sharp
              # For kernel / embedded work
              c
              cpp
              devicetree
              bash
              make
              # Editor self-documentation
              lua
              vim
              vimdoc
            ];
          };

          lsp = {
            enable = true;
            servers = {
              nixd = {
                enable = true;
                extraOptions.flags.debounce_text_changes = 300;
              };
              clangd.enable = true;
              marksman.enable = true;
            };
            keymaps = {
              lspBuf = {
                gd = {
                  action = "definition";
                  desc = "Go to definition";
                };
                gD = {
                  action = "declaration";
                  desc = "Go to declaration";
                };
                gi = {
                  action = "implementation";
                  desc = "Go to implementation";
                };
                gr = {
                  action = "references";
                  desc = "Find references";
                };
                K = {
                  action = "hover";
                  desc = "Hover docs";
                };
                "<leader>lr" = {
                  action = "rename";
                  desc = "Rename symbol";
                };
                "<leader>la" = {
                  action = "code_action";
                  desc = "Code action";
                };
              };
              diagnostic = {
                "<leader>ld" = {
                  action = "open_float";
                  desc = "Line diagnostics";
                };
              };
            };
          };

          roslyn = {
            enable = true;
            package = pkgs-unstable.vimPlugins.roslyn-nvim;
            settings.broad_search = true;
          };

          blink-cmp = {
            enable = true;
            setupLspCapabilities = true;
            settings = {
              appearance.nerd_font_variant = "normal";
              completion = {
                menu.auto_show = true;
                documentation.auto_show = true;
                accept.auto_brackets.enabled = true;
              };
              signature.enabled = true;
              sources.default = ["lsp" "path" "buffer"];
              keymap = {
                preset = "none";
                "<C-Space>" = ["show" "show_documentation" "hide_documentation"];
                "<C-e>" = ["hide" "fallback"];
                "<C-d>" = ["scroll_documentation_down" "fallback"];
                "<C-u>" = ["scroll_documentation_up" "fallback"];
                "<CR>" = ["accept" "fallback"];
                "<Tab>" = ["select_next" "fallback"];
                "<S-Tab>" = ["select_prev" "fallback"];
              };
            };
          };

          conform-nvim = {
            enable = true;
            settings = {
              formatters_by_ft = {
                nix = ["alejandra"];
                markdown = ["prettierd"];
              };
              # Format on save; falls back to the LSP formatter (clangd,
              # roslyn, ...) for filetypes without an explicit entry.
              format_on_save = {
                timeout_ms = 1000;
                lsp_format = "fallback";
              };
            };
          };

          lint = {
            enable = true;
            lintersByFt.nix = ["statix" "deadnix"];
          };

          fidget = {
            enable = true;
            settings.progress.display.done_ttl = 1;
          };

          flash = {
            enable = true;
            settings = {
              modes = {
                char.enabled = true;
                search.enabled = false;
              };
            };
          };

          render-markdown = {
            enable = true;
            settings.file_types = ["markdown" "codecompanion"];
          };

          markdown-preview.enable = true;

          toggleterm = {
            enable = true;
            settings = {
              direction = "float";
              float_opts.border = "rounded";
              start_in_insert = true;
            };
          };

          # nvim-colorizer = {
          #   enable = true;
          #   settings = {
          #     filetypes = ["*"];
          #     user_default_options = {
          #       AARRGGBB = true;
          #       RGB = true;
          #       RRGGBB = true;
          #       RRGGBBAA = true;
          #     };
          #   };
          # };
        };

        extraPlugins = [
          pkgs.vimPlugins.ccc-nvim
          pkgs-unstable.vimPlugins.codecompanion-nvim
          pkgs.vimPlugins.dropbar-nvim
        ];

        extraConfigLua = ''
          vim.diagnostic.config({
            virtual_text = false,
            virtual_lines = { current_line = true },
          })

          vim.api.nvim_set_hl(0, "@lsp.type.class.cs",        { fg = "#8ec07c" })
          vim.api.nvim_set_hl(0, "@lsp.type.struct.cs",       { fg = "#b8bb26" })
          vim.api.nvim_set_hl(0, "@lsp.type.recordClass.cs",  { fg = "#689d6a" })
          vim.api.nvim_set_hl(0, "@lsp.type.recordStruct.cs", { fg = "#98971a" })
          vim.api.nvim_set_hl(0, "@lsp.type.interface.cs",    { fg = "#d79921" })
          vim.api.nvim_set_hl(0, "@lsp.type.typeParameter.cs", { fg = "#fe8019" })
          vim.api.nvim_set_hl(0, "@lsp.type.variable.cs",     { fg = "#a3bfcf" })
          vim.api.nvim_set_hl(0, "@lsp.type.method.cs",       { fg = "#d5b96d" })
          vim.api.nvim_set_hl(0, "@lsp.type.extensionMethod.cs", { fg = "#d5b96d" })

          vim.lsp.config("roslyn", {
            cmd = {
              require("roslyn.utils").get_roslyn_lsp_path(),
              "--stdio",
              "--clientProcessId",
              tostring(vim.uv.os_getpid()),
              "--extensionLogDirectory",
              vim.fs.joinpath(vim.fn.stdpath("log"), "roslyn"),
            },
            settings = {
              ["csharp|background_analysis"] = {
                dotnet_analyzer_diagnostics_scope = "fullSolution",
                dotnet_compiler_diagnostics_scope = "fullSolution",
              },
              ["csharp|symbol_search"] = {
                dotnet_search_reference_assemblies = true,
              },
              ["navigation"] = {
                dotnet_navigate_to_decompiled_sources = true,
              },
            },
          })

          require("dropbar").setup({})

          require("ccc").setup({})

          require("codecompanion").setup({
            display = {
              chat = {
                window = {
                  layout = "float",
                  width = 0.8,
                  height = 0.8,
                  relative = "editor",
                  border = "rounded",
                  pertab = true,
                },
              },
            },
            adapters = {
              acp = {
                claude_code = function()
                  return require("codecompanion.adapters").extend("claude_code", {})
                end,
              },
              http = {
                llamacpp = function()
                  return require("codecompanion.adapters").extend("openai_compatible", {
                    env = {
                      url      = "http://127.0.0.1:8080",
                      api_key  = "dummy",
                      chat_url = "/v1/chat/completions",
                    },
                    schema = {
                      model = { default = "Qwen3.8-27B-Q5_K_S" },
                    },
                    opts = { tools = true },
                  })
                end,
              },
            },
            strategies = {
              chat   = { adapter = "llamacpp" },
              inline = { adapter = "llamacpp" },
            },
            extensions = {
            },
          })
        '';
      };
    };
  };
}
