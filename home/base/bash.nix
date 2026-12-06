{ ... }:
let
  # GPU driver for Nix-built programs (ffmpeg NVENC, nvitop, gpustat, btop, CUDA).
  # /run/opengl-driver/lib is where Nix binaries look first; on WSL it links to
  # /usr/lib/wsl/lib (wsl/nix-gpu.conf, installed by bootstrap.sh). The driver then loads
  # its own deps by bare name (libdxcore.so, libnvcuvid.so.1), which Nix's glibc only
  # finds through LD_LIBRARY_PATH: it never reads the distro's ld.so.cache.
  # Set for every shell, not just interactive ones, so scripts and tools see the GPU too.
  gpuDriverPath = ''
    if [ -d /run/opengl-driver/lib ]; then
      case ":''${LD_LIBRARY_PATH:-}:" in
        *:/run/opengl-driver/lib:*) ;;
        *) export LD_LIBRARY_PATH="/run/opengl-driver/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ;;
      esac
    fi
  '';
in
{
  programs.bash = {
    # bashrcExtra runs before the interactive-only guard; profileExtra covers login shells
    bashrcExtra = gpuDriverPath;
    profileExtra = gpuDriverPath;

    enable = true;
    enableCompletion = true;
    historyControl = [ "ignoreboth" ];
    historySize = 100000;
    historyFileSize = 200000;
    shellOptions = [ "histappend" "checkwinsize" ];

    sessionVariables = {
      UV_MANAGED_PYTHON = "1";
      # Nix's cmake doesn't search /usr: let it find system dev libs (OpenGL, GLFW...)
      CMAKE_PREFIX_PATH = "/usr";
    };

    initExtra = ''
      ${builtins.readFile ../../.bash_aliases}
      ${builtins.readFile ../../.bashrc}
    '';
  };

  programs.oh-my-posh = {
    enable = true;
    enableBashIntegration = true;
    useTheme = "atomic";
  };
}
