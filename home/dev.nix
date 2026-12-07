{ pkgs, lib, ... }:
let
  # Python CLIs installed with `uv tool install` on switch (not in nixpkgs)
  uvTools = [ "hf-mem" ];
in
{
  home.packages = with pkgs; [
    # workflow
    gh
    glab
    lazydocker
    pre-commit
    dive
    osv-scanner

    # python
    ruff
    ty
    deptry
    python3Packages.huggingface-hub  # `hf` CLI
    llm

    # toolchains
    gcc
    cmake
    ninja
    go

    # AI
    qwen-code          # `qwen`
  ];

  home.activation.uvTools = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    export PATH="${pkgs.uv}/bin:$PATH"
    installed=$(uv tool list 2>/dev/null | cut -d' ' -f1)
    for t in ${lib.escapeShellArgs uvTools}; do
      if ! grep -qx "$t" <<<"$installed"; then
        echo "uv tool install $t (first time: can take minutes)"
        run uv tool install "$t" || echo "warning: uv tool install $t failed" >&2
      fi
    done
  '';

  # Grok CLI, unified build (not in nixpkgs): xAI's installer, run once on switch; `grok update`
  # keeps it current. It lands in ~/.grok and links ~/.local/bin/grok (on PATH via .bashrc).
  # ~/.local/bin goes on PATH here too, otherwise the installer appends it to the managed ~/.bashrc.
  home.activation.grokCli = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -x "$HOME/.grok/bin/grok" ]; then
      echo "Installing Grok CLI (unified build)"
      PATH="$HOME/.local/bin:${lib.makeBinPath (with pkgs; [ bash curl zstd gzip coreutils gawk gnused gnugrep findutils ])}:$PATH" \
        run ${pkgs.bash}/bin/bash -c '${pkgs.curl}/bin/curl -fsSL https://x.ai/cli/unified/install.sh | bash' \
        || echo "warning: Grok CLI install failed" >&2
    fi
  '';
}
