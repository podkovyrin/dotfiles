# My config files, as links: target in ~ = file in this repository. The dotkit
# base links the shared files (see nix/home.nix in dotkit). A target here that
# the base also links replaces the base file.
{
  dotkit.links = {
    # Replace base files.
    ".config/git/ignore" = "config/gitignore";
    ".npmrc" = "config/npmrc";

    # Read after the base files, which source or include them.
    ".zprofile.local" = "config/zsh/zprofile";
    ".zshrc.local" = "config/zsh/zshrc";
    ".gitconfig" = "config/gitconfig";
    ".config/ghostty/config.local" = "config/ghostty.conf";

    ".editrc" = "config/editrc";

    ".config/btop/btop.conf" = "config/btop.conf";
    ".config/karabiner/karabiner.json" = "config/karabiner.json";
    ".config/omniwm/settings.toml" = "config/omniwm/settings.toml";
    ".config/omniwm/shell/shell.toml" = "config/omniwm/shell.toml";
    ".config/zed/settings.json" = "config/zed.json";
    ".config/zed/tasks.json" = "config/zed-tasks.json";

    # Herdr.app writes settings.json through the link (zoom, theme). Its other
    # files are generated or bookkeeping.
    ".config/herdr-app/settings.json" = "config/herdr-app/settings.json";
    ".config/herdr-app/keys.json" = "config/herdr-app/keys.json";
    ".config/herdr-app/themes/catppuccin-latte.json" = "config/herdr-app/themes/catppuccin-latte.json";
    # Link mod files, not the folder: Herdr writes jsconfig.json and .d.ts beside them.
    ".config/herdr-app/mods/jump-attention/main.js" = "config/herdr-app/mods/jump-attention/main.js";
    ".config/herdr-app/mods/jump-attention/mod.json" = "config/herdr-app/mods/jump-attention/mod.json";

    ".local/bin/audio-toggle" = "scripts/audio-toggle";
    ".local/bin/omniwm-browser" = "scripts/omniwm-browser";

    # LazyVim keeps plugins and state in ~/.local, so the config directory can be live.
    ".config/nvim" = "config/nvim";

    # Skill and extension installers write into these directories. The changes
    # show up in Git; .gitignore lists the ones to keep out.
    ".agents/skills" = "config/agents/skills";
    ".agents/.skill-lock.json" = "config/agents/.skill-lock.json";
    ".pi/agent/extensions" = "config/pi/extensions";
    ".pi/agent/settings.json" = "config/pi/settings.json";
    ".pi/agent/models.json" = "config/pi/models.json";
    ".pi/agent/cloak.json" = "config/pi/cloak.json";
    ".pi/agent/claude-bridge.json" = "config/pi/claude-bridge.json";
    ".pi/agent/open-tui.json" = "config/pi/open-tui.json";
    ".pi/agent/AGENTS.md" = "config/pi/AGENTS.md";
    ".pi/agent/pi-fff.json" = "config/pi/pi-fff.json";
  };

  # Keep settings writable for /setup-pstack and /agents.
  # pi-subagent-manager also rejects symlinked settings.
  # A differing local copy is kept as .bak.
  dotkit.copies = {
    ".cua-driver/config.json" = "config/cua-driver/config.json";
    ".pi/agent/pstack-models.md" = "config/pi/pstack-models.md";
    ".pi/agent/subagent-manager/settings.json" = "config/pi/subagent-manager/settings.json";
  };
}
