{ pkgs, lib, username, unstable, ... }:

let
  isDarwin = pkgs.stdenv.isDarwin;
  homeDir = if isDarwin then "/Users/${username}" else "/home/${username}";
  fishPkg = if isDarwin then pkgs.fish.overrideAttrs (old: {
    postFixup = (old.postFixup or "") + ''
      /usr/bin/codesign --force --sign - $out/bin/fish
    '';
  }) else pkgs.fish;

  workmux = let
    version = "0.1.221";
    srcs = {
      "aarch64-darwin" = pkgs.fetchurl {
        url = "https://github.com/raine/workmux/releases/download/v${version}/workmux-darwin-arm64.tar.gz";
        hash = "sha256-x2QriVvrBhobUu+P2cACrZqSL2IG6Wwe2J8YwwUtPt8=";
      };
      "x86_64-darwin" = pkgs.fetchurl {
        url = "https://github.com/raine/workmux/releases/download/v${version}/workmux-darwin-amd64.tar.gz";
        hash = "sha256-N6Uyi2gUdEJzaNVnhBLyGFU4HgeiEuVWrdl/gqyPj/k=";
      };
      "aarch64-linux" = pkgs.fetchurl {
        url = "https://github.com/raine/workmux/releases/download/v${version}/workmux-linux-arm64.tar.gz";
        hash = "sha256-4kHC7HDlB19pG15LDFezA2nVLUXmifyLiwjhaUEg0TI=";
      };
      "x86_64-linux" = pkgs.fetchurl {
        url = "https://github.com/raine/workmux/releases/download/v${version}/workmux-linux-amd64.tar.gz";
        hash = "sha256-8Kl3ylKkwIbTTk58BBGxlOY9GjR6HIAX80Q9se5vatk=";
      };
    };
  in pkgs.stdenvNoCC.mkDerivation {
    pname = "workmux";
    inherit version;
    src = srcs.${pkgs.system};
    sourceRoot = ".";
    dontBuild = true;
    installPhase = ''
      mkdir -p $out/bin
      find . -name workmux -type f -exec install -m755 {} $out/bin/workmux \;
    '';
  };

  slk = unstable.buildGoModule rec {
    pname = "slk";
    version = "0.7.7";
    src = unstable.fetchFromGitHub {
      owner = "gammons";
      repo = "slk";
      rev = "v${version}";
      hash = "sha256-adB2BGWctFERPaGQ2ISf7pW5ziZohqYY3YcrClzu3+s=";
    };
    vendorHash = "sha256-mkTmZt9R59bjVzcTWOGz+Uta6WpNZmoA0Tcy7SqSvpw=";
    subPackages = [ "cmd/slk" ];
    nativeBuildInputs = [ unstable.pkg-config ];
    buildInputs = [ unstable.libx11 ];
    doCheck = false; # tests need a database
  };
in
{
  home.username = username;
  home.homeDirectory = homeDir;
  home.stateVersion = "25.11";

  programs.home-manager.enable = true;

  home.packages = [
    pkgs.browsh
    pkgs.fzf
    pkgs.gh
    pkgs.granted
    pkgs.jq
    pkgs.mosh
    workmux
  ] ++ lib.optionals (!isDarwin) [
    slk
    pkgs.firefox  # browsh's runtime; Linux-only via Nix
    pkgs.xdg-utils  # provides xdg-open

    # Wrapper: splits a tmux pane for browsh if inside tmux, else runs inline.
    # Also exposed as `www-browser` so xdg-open's headless fallback finds it.
    (pkgs.symlinkJoin {
      name = "browsh-tmux-launcher";
      paths = let
        body = ''
          if [ -n "$TMUX" ]; then
            exec tmux split-window -h "${pkgs.browsh}/bin/browsh --startup-url '$1'"
          else
            exec ${pkgs.browsh}/bin/browsh --startup-url "$1"
          fi
        '';
      in [
        (pkgs.writeShellScriptBin "browsh-open" body)
        (pkgs.writeShellScriptBin "www-browser" body)
      ];
    })
  ];

  xdg.desktopEntries = lib.optionalAttrs (!isDarwin) {
    browsh = {
      name = "Browsh";
      exec = "browsh-open %u";
      mimeType = [ "x-scheme-handler/http" "x-scheme-handler/https" ];
      terminal = false;
    };
  };

  xdg.mimeApps = lib.mkIf (!isDarwin) {
    enable = true;
    defaultApplications = {
      "x-scheme-handler/http" = "browsh.desktop";
      "x-scheme-handler/https" = "browsh.desktop";
    };
  };

  programs.neovim = {
    enable = true;
    defaultEditor = true;
    viAlias = true;
    vimAlias = true;
  };

  xdg.configFile."nvim".source = ./config/nvim;

  home.sessionPath = [ "$HOME/.nix-profile/bin" ];

  home.file.".config/mise/config.toml".text = ''
    [settings.node]
    compile = false
  '';

  home.file.".claude/CLAUDE.md".source = ./config/claude/CLAUDE.md;

  # settings.json must be writable so Claude Code can persist runtime changes
  # (effort level, etc). Use activation to copy rather than symlink.
  home.activation.claudeSettings = lib.hm.dag.entryAfter ["writeBoundary"] ''
    install -d -m 755 "$HOME/.claude"
    install -m 644 ${./config/claude/settings.json} "$HOME/.claude/settings.json"
  '';

  # Workaround: `granted sso populate` creates ~/.aws with mode 0644 on fresh
  # hosts, which is missing the dir execute bit and breaks every subsequent
  # call. Pre-create it with 0700.
  home.activation.awsConfigDir = lib.hm.dag.entryAfter ["writeBoundary"] ''
    install -d -m 700 "$HOME/.aws"
  '';

  xdg.configFile."fish/functions/fish_prompt.fish".source =
    ./config/fish/functions/fish_prompt.fish;

  # Manage the workmux config so the agent pane can't be silently dropped
  # (a stray rewrite to this file once reduced it to theme-only, which made
  # `workmux add -P` fail with "no pane is configured to run the agent").
  xdg.configFile."workmux/config.yaml".text = ''
    nerdfont: false
    theme: obsidian-pop

    # Named agent profiles (referenced by name from projects, CLI, and skills).
    # Interactive sessions use the default `agent:` below (Opus). Delegated
    # worktrees are routed to cheaper models by the /coordinator and /worktree
    # skills via `-a`.
    agents:
      cc-opus:
        type: claude
        command: claude
        args: [--model, opus]
      cc-sonnet:
        type: claude
        command: claude
        args: [--model, sonnet]
      cc-haiku:
        type: claude
        command: claude
        args: [--model, haiku]

    # Default agent for the `<agent>` placeholder (your interactive driver).
    agent: cc-opus

    panes:
      - command: <agent>
        focus: true
      - split: horizontal
  '';

  xdg.configFile."ghostty/config" = lib.mkIf isDarwin {
    source = ./config/ghostty/config;
  };

  programs.zsh = {
    enable = !isDarwin;
    initContent = ''
      if { [[ -n "$SSH_CONNECTION" ]] || [[ -n "$MOSH_CONNECTION" ]] || [[ -n "$SSH_TTY" ]]; } \
         && [[ -z "$TMUX" ]] \
         && [[ $- == *i* ]] \
         && command -v tmux >/dev/null; then
        exec tmux new -A -s dev
      fi
    '';
  };

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    matchBlocks = {
      "github.com" = {
        user = "git";
        identityFile = "${homeDir}/.ssh/id_ed25519";
      };
      "*" = {
        addKeysToAgent = "yes";
        extraOptions = lib.optionalAttrs isDarwin {
          UseKeychain = "yes";
        };
      };
    };
  };

  programs.tmux = {
    enable = true;
    prefix = "C-b";
    mouse = true;
    terminal = "tmux-256color";
    focusEvents = true; # workmux (and other agents) use tmux focus events for status tracking

    plugins = let
      fzf-links = pkgs.tmuxPlugins.mkTmuxPlugin {
        pluginName = "fzf-links";
        rtpFilePath = "fzf-links.tmux";
        version = "1.4.15";
        src = pkgs.fetchFromGitHub {
          owner = "alberti42";
          repo = "tmux-fzf-links";
          rev = "1.4.15";
          hash = "sha256-ZAZNOBE4n7tXpszNFw6Ri8BlV9s/4x9H2NovqRmOrCY=";
        };
      };
    in [{
      plugin = fzf-links;
      # tmux-fzf-links uses Python 3.10+ syntax (match/case). The system
      # /usr/bin/python3 on macOS is 3.9, so pin to Nix's python3.
      extraConfig = ''
        set -g @fzf-links-python "${pkgs.python3}/bin/python3"
      '';
    }];

    extraConfig = ''
      set -g allow-passthrough on
      set -g set-clipboard on
      set -ag terminal-overrides ",xterm-256color:RGB"
      # mosh strips tmux's default OSC 52 selection format. Override Ms to
      # force the literal "c" (clipboard) selection that mosh accepts.
      set -ag terminal-overrides ",xterm-256color:Ms=\033]52;c%p1%.0s;%p2%s\007"
      set -as terminal-features ",*:hyperlinks"

      bind '"' split-window -v -c "#{pane_current_path}"
      bind % split-window -h -c "#{pane_current_path}"
      bind -n C-l send-keys -R \; clear-history \; send-keys Enter

      # workmux — use the store path directly. run-shell / display-popup -E go
      # through /bin/sh in the tmux *server* environment, whose PATH lacks
      # ~/.nix-profile/bin, so a bare `workmux` there exits 127 (not found).
      bind C-t run-shell "${workmux}/bin/workmux sidebar"
      bind C-s display-popup -h 30 -w 100 -d "#{pane_current_path}" -E "${workmux}/bin/workmux dashboard"

      set-option -g default-shell ${fishPkg}/bin/fish

      # Tint the status bar red on remote sessions so it's obvious where you are.
      if-shell '[ -n "$SSH_CONNECTION$SSH_TTY$MOSH_CONNECTION" ]' \
        'set -g status-style "bg=colour88 fg=white"' \
        'set -g status-style "bg=green fg=black"'

      # F12 toggles OFF mode: disables the prefix so keys pass through to a
      # nested tmux. Status bar greys out and a bold [OFF] flag appears on the
      # left so the disabled state is unmistakable.
      bind -T root F12 \
        set prefix None \;\
        set key-table off \;\
        set status-style "bg=colour238 fg=colour245" \;\
        set status-left "#[fg=colour238,bg=colour160,bold] [OFF] #[default] " \;\
        if -F '#{pane_in_mode}' 'send-keys -X cancel' \;\
        refresh-client -S
      bind -T off F12 \
        set -u prefix \;\
        set -u key-table \;\
        set -u status-style \;\
        set -u status-left \;\
        refresh-client -S
    '';
  };

  programs.fish = {
    enable = true;
    package = fishPkg;

    shellAliases = {
      assume = "source ${pkgs.granted}/share/assume.fish";
    } // lib.optionalAttrs isDarwin {
      mosh = "mosh --ssh=/usr/bin/ssh";
    } // lib.optionalAttrs (!isDarwin) {
      bootstrap = "bash /etc/nixos-config/install.sh --home-manager github:jagregory/dotfiles#${username}";
    };

    shellInit = ''
      set -x PATH $PATH ./node_modules/.bin
      set -x PATH $PATH ~/.local/bin
      set -x PATH $PATH ~/go/bin
    '' + lib.optionalString isDarwin ''
      # Nix installer drops a bash init in /etc/profile.d but no fish equivalent.
      fish_add_path -p /nix/var/nix/profiles/default/bin ~/.nix-profile/bin

      # Homebrew (Apple Silicon) — equivalent of `brew shellenv` for fish.
      if test -x /opt/homebrew/bin/brew
        /opt/homebrew/bin/brew shellenv fish | source
      end

      if not set -q SSH_AUTH_SOCK
        set -gx SSH_AUTH_SOCK (launchctl getenv SSH_AUTH_SOCK)
      end
    '';

    interactiveShellInit = ''
      set -gx PNPM_HOME ~/Library/pnpm
      if not string match -q -- $PNPM_HOME $PATH
        set -gx PATH $PNPM_HOME $PATH
      end

      mise activate fish | source
    '';
  };

  programs.atuin = {
    enable = true;
    package = pkgs.atuin;
    enableFishIntegration = true;
    settings = {
      dialect = "uk";
      auto_sync = false;
      workspaces = true;
      style = "compact";
      tmux.enabled = true;
    };
  };

  programs.git = {
    enable = true;

    lfs.enable = true;

    ignores = [
      ".zed/"
      ".vscode/settings.json"
      "**/.claude/settings.local.json"
    ];

    signing = {
      format = "ssh";
      signByDefault = true;
      key = "${homeDir}/.ssh/id_ed25519.pub";
    };

    settings = {
      user = {
        name = "James Gregory";
        email = "james@jagregory.com";
      };

      alias = {
        st = "status";
        aa = "!git add -A";
        ci = "commit";
        cia = "!git aa && git ci";
        co = "checkout";
        lb = "!git branch -vv";
        rb = "rebase";
        fixup = "!git log -n 50 --pretty=format:'%h %s' --no-merges | fzf | cut -c -7 | xargs -o git commit --fixup";
        branchd = "!git branch --no-color | fzf -m | xargs -I {} git branch -D '{}'";
        cb = ''!git switch ''${1:-$(git branch -vv | fzf | cut -c3- | awk '{print $1;}')} #'';
        ci-dd = ''!f() { set -e; d=$1; (echo "$d" | grep -q '^[+-]\d*[ymwdHMS]$') || (echo 'Usage: git ci-dd <datediff> <args...>' && return 1); shift; GIT_COMMITTER_DATE="$(date -v$d)" git commit --date "$(date -v$d)" "$@"; }; f'';
        ci-dd-abs = ''!f() { set -e; d=$1; (echo "$d") || (echo 'Usage: git ci-dd-abs <date> <args...>' && return 1); shift; GIT_COMMITTER_DATE="$d" git commit --date "$d" "$@"; }; f'';
        tag-dd = ''!f() { set -e; d=$1; (echo "$d" | grep -q '^[+-]\d*[ymwdHMS]$') || (echo 'Usage: git tag-dd <datediff> <args...>' && return 1); shift; GIT_COMMITTER_DATE="$(date -v$d)" git tag "$@"; }; f'';
        branch-prune = ''!git fetch --prune && git branch --format '%(refname:short) %(upstream:track)' | awk '$2 == "[gone]" { print $1 }' | xargs git branch -D'';
      };

      init.defaultBranch = "main";
      rebase.autosquash = true;
      pull.rebase = "merges";
      branch = {
        autoSetupRebase = "always";
        sort = "-committerdate";
      };
      log.follow = true;
      push.autoSetupRemote = true;

    } // lib.optionalAttrs isDarwin {
      credential.helper = "osxkeychain";
      gpg.ssh.allowedSignersFile = "${homeDir}/.ssh/allowed_signers";
    } // {
      "credential \"github.com\"".useHttpPath = true;
      "credential \"https://github.com\"".helper = [ "" "!${pkgs.gh}/bin/gh auth git-credential" ];
      "credential \"https://gist.github.com\"".helper = [ "" "!${pkgs.gh}/bin/gh auth git-credential" ];
    };
  };
}
