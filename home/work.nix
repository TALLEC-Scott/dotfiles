{ lib, homeDirectory, ... }:
let
  # Company hosts, login and servers stay out of this public repo: they are read from a local
  # file (format: home/work.example.json). Reading a file outside the flake needs --impure,
  # which `hms` and bootstrap.sh pass.
  localFile = "${homeDirectory}/.config/dotfiles/work.json";
  found = !lib.inPureEvalMode && builtins.pathExists localFile;
  w = if found then builtins.fromJSON (builtins.readFile localFile) else { };
in
{
  config = lib.mkMerge [
    { warnings = lib.optional (!found)
        "work profile: ${localFile} not found (or not --impure), company SSH hosts and Advanced Paste skipped"; }

    (lib.mkIf (w ? advancedPaste) {
      # PowerToys Advanced Paste (Windows, via WSL): copy, then Ctrl+Shift+X pastes it with spelling
      # and grammar fixed by an OpenAI-compatible server (see home/base/wsl.nix)
      dotfiles.windows.advancedPaste = w.advancedPaste or { };
    })

    (lib.mkIf (w ? ssh) {
      # Company SSH hosts, for WSL / Linux
      programs.ssh = {
        enable = true;
        enableDefaultConfig = false;
        settings = w.ssh or { };
      };
    })
  ];
}
