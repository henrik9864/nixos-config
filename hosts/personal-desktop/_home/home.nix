{
  pkgs,
  pkgs-unstable,
  inputs,
  ...
}: {
  home.username = "henrik";
  home.homeDirectory = "/home/henrik";

  home.packages = with pkgs; [
    imagemanip

    # Nix tooling
    home-manager
    nix-search-tv
    pkgs-unstable.nixd
    nixfmt
    pkgs-unstable.statix
    pkgs-unstable.deadnix
    pkgs-unstable.alejandra

    # Fonts
    nerd-fonts.jetbrains-mono
    nerd-fonts.fira-code

    # System utilities
    efibootmgr
    pciutils
    evtest
    nmap
    curl
    jq
    htop
    btop
    ncdu
    tree
    pkgs-unstable.fd
    pkgs-unstable.ripgrep
    tio
    ydotool
    unzip
    tcpdump

    # Images
    exiftool
    openimageio

    # Video
    yt-dlp
    ffmpeg
    gst_all_1.gstreamer
    gst_all_1.gstreamer.out
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gst_all_1.gst-plugins-bad
    gst_all_1.gst-plugins-rs
    v4l-utils

    # Audio
    pavucontrol
    sox

    # Chat
    discord

    # Gaming
    prismlauncher
    ckan

    # Monitoring
    siomon

    # Productivity
    libreoffice

    # Coding
    pkgs-unstable.pi-coding-agent

    # Emulator
    melonds

    # 3D Printing
    prusa-slicer
  ];

  home.file.".pi/agent/models.json".text = builtins.toJSON {
    providers."llama-cpp" = {
      baseUrl = "http://127.0.0.1:8080/v1";
      api = "openai-completions";
      apiKey = "dummy";
      models = [
        {
          id = "glimmer";
          name = "Muse Glimmer 1.5 30B DFlash (local)";
          reasoning = false;
          input = ["text"];
          contextWindow = 131072;
          maxTokens = 8192;
          cost = {
            input = 0;
            output = 0;
            cacheRead = 0;
            cacheWrite = 0;
          };
        }
      ];
    };
  };

  home.file.".pi/agent/settings.json".text = builtins.toJSON {
    defaultProvider = "llama-cpp";
    defaultModel = "glimmer";
    skills = [
      "${inputs.anthropic-skills}/skills"
      "${inputs.pi-skills}"
    ];
    extensions = [
      "${pkgs-unstable.pi-coding-agent}/lib/node_modules/pi-monorepo/examples/extensions/plan-mode"
    ];
  };

  home.file.".pi/agent/mcp.json".text = builtins.toJSON {
    mcpServers.nixos = {
      command = "${pkgs-unstable.mcp-nixos}/bin/mcp-nixos";
      description = "Query NixOS, Home Manager, nixpkgs packages, flakes, and NixOS wiki/docs.";
      exposure = "direct";
    };
  };

  home.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    MOZ_ENABLE_WAYLAND = "1";
    XDG_CURRENT_DESKTOP = "Hyprland";
    XDG_SESSION_TYPE = "wayland";
    XDG_SESSION_DESKTOP = "Hyprland";
    QT_QPA_PLATFORM = "wayland";
    QT_WAYLAND_DISABLE_WINDOWDECORATION = "1";
    GDK_BACKEND = "wayland";
    GBM_BACKEND = "nvidia-drm";
    __GLX_VENDOR_LIBRARY_NAME = "nvidia";
  };

  gtk = {
    enable = true;
    gtk3.extraConfig = {
      gtk-application-prefer-dark-theme = 1;
      gtk-tooltip-timeout = 0;
    };
    gtk4.extraConfig = {
      gtk-application-prefer-dark-theme = 1;
      gtk-tooltip-timeout = 0;
    };
  };

  programs.claude-code = {
    enable = true;
    # TODO: remove this override (and claude-code-manifest.json) once nixpkgs-unstable ships claude-code >= 2.1.354 (Opus 5.6 support)
    package =
      (pkgs-unstable.claude-code.override {
        manifest = pkgs.lib.importJSON ./claude-code-manifest.json;
      }).overrideAttrs {preferLocalBuild = true;};
    mcpServers = {
      nixos = {
        command = "${pkgs-unstable.mcp-nixos}/bin/mcp-nixos";
      };
      microsoft-learn = {
        type = "http";
        url = "https://learn.microsoft.com/api/mcp";
      };
      # The running Hengine editor (started with --mcp), which writes the headers file
      hengine = {
        type = "http";
        url = "http://127.0.0.1:8017/mcp";
        headersHelper = "cat ~/.local/state/hengine/editor-mcp-headers.json";
      };
    };
    lspServers = {
      nix = {
        command = "${pkgs-unstable.nixd}/bin/nixd";
        extensionToLanguage.".nix" = "nix";
      };
      cpp = {
        command = "${pkgs.clang-tools}/bin/clangd";
        args = ["--background-index"];
        extensionToLanguage = {
          ".c" = "c";
          ".h" = "c";
          ".cpp" = "cpp";
          ".cc" = "cpp";
          ".cxx" = "cpp";
          ".hpp" = "cpp";
          ".hh" = "cpp";
        };
      };
      csharp = {
        command = "${pkgs-unstable.roslyn-ls}/bin/Microsoft.CodeAnalysis.LanguageServer";
        args = ["--stdio" "--autoLoadProjects"];
        extensionToLanguage.".cs" = "csharp";
      };
    };
  };

  programs.git = {
    enable = true;
    settings.user = {
      name = "Henrik Strocka";
      email = "henstr@hotmail.com";
    };
  };

  programs.delta = {
    enable = true;
    enableGitIntegration = true;
    options = {
      navigate = true;
      side-by-side = true;
      line-numbers = true;
    };
  };

  programs.zsh.initContent = ''
    export LS_COLORS="$LS_COLORS:ow=1;38;2;0;0;0;48;2;64;160;43"
    if [ -z "$DISPLAY" ] && [ "$XDG_VTNR" = "1" ]; then
      exec start-hyprland
    fi
  '';

  programs.zsh.shellAliases = {
    dr = "dotnet run";
    db = "dotnet build";
    dt = "dotnet test";
    dw = "dotnet watch";
    dR = "dotnet restore";
    dc = "dotnet clean";
    dp = "dotnet publish";
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.kitty = {
    enable = true;
    shellIntegration.enableZshIntegration = true;
    themeFile = "Catppuccin-Mocha";

    font = {
      name = "JetBrainsMono Nerd Font";
      size = 9.5;
    };
    keybindings = {
      "ctrl+insert" = "copy_to_clipboard";
      "shift+insert" = "paste_from_clipboard";
    };
    settings = {
      background_opacity = "0.85";
      cursor_trail = 1;
      cursor_trail_decay = "0.1 0.4";
      remember_window_size = "no";
    };
    extraConfig = ''
      startup_session ~/.config/kitty/startup.session
    '';
  };

  programs.yazi = {
    enable = true;
    shellWrapperName = "yy";

    settings = {
      opener = {
        edit = [
          {
            run = ''vim "$@"'';
            block = true;
          }
        ];
      };
    };
  };

  home.file.".config/kitty/startup.session".text = ''
    launch --type=os-window sh -c "fastfetch; exec $SHELL"
  '';

  home.pointerCursor = {
    gtk.enable = true;
    package = pkgs.bibata-cursors;
    name = "Bibata-Modern-Classic";
    size = 24;
  };

  fonts.fontconfig.enable = true;

  home.stateVersion = "25.11";
  programs.home-manager.enable = true;
}
