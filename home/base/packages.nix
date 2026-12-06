{ pkgs, ... }:
{
  home.packages = with pkgs; [
    # system / monitoring
    fastfetch
    htop
    btop               # GPU support built in (loads NVIDIA NVML at run time)
    bottom             # btm
    glances
    nvitop
    python3Packages.gpustat  # `gpustat` top-level is a different project
    util-linux         # lscpu
    dust
    ncdu

    # git
    lazygit

    # shell niceties
    bat
    eza
    ripgrep
    jq
    fzf
    tmux
    lolcat
    cowsay
    speedtest-cli
    wpm
    asciinema
    spotify-player
    yt-dlp
    ffmpeg
    visidata

    uv
    nodejs             # needed by coc.nvim (vim)

    # C++ tooling
    clang-tools        # clang-tidy, clang-format (CMake's CXX_CLANG_TIDY)
  ];
}
