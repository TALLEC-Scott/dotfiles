{ config, pkgs, lib, ... }:
let
  cfg = config.dotfiles.windows;
  font = pkgs.nerd-fonts.jetbrains-mono;
  fontFace = "JetBrainsMono NFM";  # family name of the JetBrainsMonoNerdFontMono-*.ttf files
  jq = "${pkgs.jq}/bin/jq";

  # Windows Terminal color scheme for this distro's profile (Atom One Dark; Terminal only ships One Half Dark)
  wtScheme = {
    name = "One Dark";
    background = "#282C34"; foreground = "#ABB2BF";
    cursorColor = "#528BFF"; selectionBackground = "#3E4451";
    black = "#3F4451"; red = "#E06C75"; green = "#98C379"; yellow = "#E5C07B";
    blue = "#61AFEF"; purple = "#C678DD"; cyan = "#56B6C2"; white = "#ABB2BF";
    brightBlack = "#5C6370"; brightRed = "#E06C75"; brightGreen = "#98C379"; brightYellow = "#E5C07B";
    brightBlue = "#61AFEF"; brightPurple = "#C678DD"; brightCyan = "#56B6C2"; brightWhite = "#FFFFFF";
  };

  # PowerToys Keyboard Manager mappings. Keys are decimal VK codes joined by ";" (as strings);
  # 260 = Win (either side), 18 = Alt (either side), 162 = Left Ctrl.
  keyboardManager = pkgs.writeText "keyboard-manager.json" (builtins.toJSON {
    remapKeys.inProcess = [
      { originalKeys = "20"; newRemapKeys = "162"; }                  # Caps Lock -> Left Ctrl
    ];
    remapKeysToText.inProcess = [ ];
    remapShortcuts = {
      global = [
        { originalKeys = "18;81"; newRemapKeys = "18;115"; exactMatch = false; operationType = 0; }  # Alt+Q -> Alt+F4
        {                                                               # Win+Enter -> Windows Terminal
          originalKeys = "260;13";
          exactMatch = false;
          operationType = 1;                    # run program
          runProgramFilePath = "@WT@";          # filled in at activation (needs the Windows user path)
          runProgramArgs = "";
          runProgramStartInDir = "";
          runProgramElevationLevel = 0;         # not elevated
          runProgramAlreadyRunningAction = 0;   # already open: bring it to the front
          runProgramStartWindowType = 0;        # normal window
          unicodeText = "*Unsupported*";
        }
      ];
      appSpecific = [ ];
    };
    remapShortcutsToText = { global = [ ]; appSpecific = [ ]; };
  });

  # PowerToys Advanced Paste: AI provider (see options below) + "fix spelling and grammar" on a hotkey
  ap = cfg.advancedPaste;
  apProvider = lib.optionalAttrs (ap.provider != null) ({
    # Azure AI Inference: calls <endpoint-url>/chat/completions with model-name in the body,
    # so it works with any OpenAI-compatible server (vLLM, ...)
    service-type = "AzureAIInference";
    api-version = ""; deployment-name = ""; model-path = ""; system-prompt = "";
    moderation-enabled = false; enable-advanced-ai = false; is-local-model = false;
  } // ap.provider);
  # Where PowerToys looks up an Azure AI Inference provider's API key (Windows Credential Locker)
  apVaultResource = "https://azure.microsoft.com/products/ai-services/ai-inference";
  apVaultUser = "PowerToys_AdvancedPaste_PasteAI_azureaiinference_"
    + lib.toLower (lib.concatStrings (builtins.filter (c: builtins.match "[A-Za-z0-9]" c != null)
        (lib.stringToCharacters (apProvider.id or ""))));
  psQuote = v: "'" + lib.replaceStrings [ "'" ] [ "''" ] v + "'";   # PowerShell single-quoted string
  apHotkey = { win = false; ctrl = true; alt = false; shift = true; code = 88; key = ""; };  # Ctrl+Shift+X
  apFilter = pkgs.writeText "advanced-paste.jq" ''
    .properties.IsAIEnabled.value = true
    | .properties["paste-ai-configuration"] = { "active-provider-id": $p.id, providers: [ $p ] }
    | .properties["additional-actions"]["fix-spelling-and-grammar"] |=
        (.shortcut = ${builtins.toJSON apHotkey} | .isShown = true | .["provider-id"] = $p.id)
  '';

  # Firefox prefs written to every profile's user.js (applied at each Firefox start)
  firefoxPrefs = {
    "sidebar.revamp" = true;
    "sidebar.verticalTabs" = true;   # tabs in the sidebar
    "browser.toolbars.bookmarks.visibility" = "always";   # bookmarks toolbar on every page
  };
  # Turn ClearType on through the API (SPIF_UPDATEINIFILE | SPIF_SENDCHANGE): saved and applied now
  clearType = pkgs.writeText "cleartype.ps1" ''
    Add-Type -Namespace Win32 -Name Spi -MemberDefinition '[DllImport("user32.dll")] public static extern bool SystemParametersInfo(uint a, uint b, System.IntPtr c, uint d);'
    [void][Win32.Spi]::SystemParametersInfo(0x004B, 1, [IntPtr]::Zero, 3)
    [void][Win32.Spi]::SystemParametersInfo(0x200B, 0, [IntPtr]2, 3)
  '';

  # Same oh-my-posh theme as bash in WSL (home/base/bash.nix)
  ompTheme = "${config.programs.oh-my-posh.package}/share/oh-my-posh/themes/${config.programs.oh-my-posh.useTheme}.omp.json";

  firefoxUserJs = lib.concatStrings (lib.mapAttrsToList
    (k: v: "user_pref(${builtins.toJSON k}, ${builtins.toJSON v});\n") firefoxPrefs);
in
{
  options.dotfiles.windows.apps = lib.mkOption {
    type = lib.types.listOf (lib.types.submodule {
      options = {
        id = lib.mkOption { type = lib.types.str; description = "winget package id"; };
        shortcut = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Windows path of the program (%VARS% allowed): put a shortcut to it on the Desktop.";
        };
      };
    });
    default = [ ];
    description = "Windows apps installed with winget if missing (user scope when the package has one).";
  };

  options.dotfiles.windows.advancedPaste = {
    provider = lib.mkOption {
      type = lib.types.nullOr (lib.types.attrsOf lib.types.anything);
      default = null;
      description = ''
        PowerToys Advanced Paste AI provider, an OpenAI-compatible server used through the
        Azure AI Inference type (keys as in its settings.json: id, endpoint-url, model-name).
        null: Advanced Paste is left alone.
      '';
    };
    apiKey = lib.mkOption {
      type = lib.types.str;
      default = "unused";
      description = "Key stored in Windows Credential Locker for the provider (PowerToys requires one).";
    };
  };

  # WSL only (no-op elsewhere): set up the Windows side, since the terminal runs on Windows.
  # - JetBrainsMono Nerd Font installed for the Windows user (no admin: per-user fonts + HKCU)
  # - Windows Terminal: that font everywhere, this distro as the default profile with One Dark, Ctrl+T = new tab, Ctrl+W = close tab
  # - PowerToys (user install, starts at login): Keyboard Manager mappings above; Advanced Paste if a provider is set
  # - PowerShell (5.1 and 7): oh-my-posh prompt, same theme as WSL
  # - Firefox: vertical tabs in every profile
  # - Windows apps (dotfiles.windows.apps) installed with winget
  config.dotfiles.windows.apps = [
    { id = "Obsidian.Obsidian"; }                     # notes (makes its own Desktop shortcut)
    { id = "KeePassXCTeam.KeePassXC"; shortcut = "%ProgramFiles%\\KeePassXC\\KeePassXC.exe"; }
    { id = "Microsoft.VisualStudioCode"; shortcut = "%LOCALAPPDATA%\\Programs\\Microsoft VS Code\\Code.exe"; }
  ];

  config.home.activation.windowsSide = lib.hm.dag.entryAfter [ "writeBoundary" ] (''
    win=/mnt/c/Windows/System32
    if [ -x "$win/cmd.exe" ] && grep -qi microsoft /proc/version && [[ ! -v DRY_RUN ]]; then
      wincmd() { (cd /mnt/c && "$win/cmd.exe" /c "$@" 2>/dev/null | tr -d '\r'); }
      # Start a Windows program without waiting for it (interop would otherwise block until it exits)
      winstart() { (cd /mnt/c && setsid "$win/cmd.exe" /c start "" "$1" </dev/null >/dev/null 2>&1 &); }
      lad_win=$(wincmd "echo %LOCALAPPDATA%")
      lad=$(/usr/bin/wslpath -u "$lad_win")
      appdata=$(/usr/bin/wslpath -u "$(wincmd "echo %APPDATA%")")

      # --- Font ---
      fonts_win="$lad_win\\Microsoft\\Windows\\Fonts"
      fonts="$lad/Microsoft/Windows/Fonts"
      mkdir -p "$fonts"
      n=0
      for f in ${font}/share/fonts/truetype/NerdFonts/JetBrainsMono/JetBrainsMonoNerdFontMono-*.ttf; do
        b=$(basename "$f")
        if ! cmp -s "$f" "$fonts/$b"; then
          cp -f "$f" "$fonts/$b"
          "$win/reg.exe" add 'HKCU\Software\Microsoft\Windows NT\CurrentVersion\Fonts' \
            /v "''${b%.ttf} (TrueType)" /t REG_SZ /d "$fonts_win\\$b" /f >/dev/null
          n=$((n + 1))
        fi
      done
      [ "$n" -gt 0 ] && echo "Installed $n JetBrainsMono Nerd Font files on Windows"

      # --- ClearType: font smoothing on (off = jagged text everywhere, e.g. after "best performance") ---
      if ! "$win/reg.exe" query 'HKCU\Control Panel\Desktop' /v FontSmoothing 2>/dev/null | grep -q 'REG_SZ *2'; then
        (cd /mnt/c && "$win/WindowsPowerShell/v1.0/powershell.exe" -NoProfile -NonInteractive -Command - < ${clearType} >/dev/null) && echo "Enabled ClearType font smoothing" || echo "warning: could not enable ClearType" >&2
      fi

      # --- Windows Terminal ---
      for wt in "$lad"/Packages/Microsoft.WindowsTerminal_*/LocalState/settings.json; do
        [ -f "$wt" ] || continue
        [ -f "$wt.dotfiles-backup" ] || cp "$wt" "$wt.dotfiles-backup"
        distro="''${WSL_DISTRO_NAME:-}"
        if ${jq} --arg face ${lib.escapeShellArg fontFace} --arg distro "$distro" \
            --argjson scheme ${lib.escapeShellArg (builtins.toJSON wtScheme)} '
            .profiles.defaults.font.face = $face
            | .schemes = ([.schemes[]? | select(.name != $scheme.name)] + [$scheme])
            # closeTab without an index closes the active tab
            | .actions = ([.actions[]? | select(.id != "User.closeTab")]
                          + [{ command: { action: "closeTab" }, id: "User.closeTab" }])
            | .keybindings = ([.keybindings[]? | select(.keys != "ctrl+t" and .keys != "ctrl+w")]
                              + [{ id: "Terminal.OpenNewTab", keys: "ctrl+t" },
                                 { id: "User.closeTab", keys: "ctrl+w" }])
            | if $distro == "" then . else
                (.profiles.list | map(select(.name == $distro and .source != null)) | first) as $p
                # name works too: Terminal resolves it once it has generated the WSL profile
                | .defaultProfile = (if $p == null then $distro else $p.guid end)
                | .profiles.list |= map(if .name == $distro and .source != null
                                        then .colorScheme = $scheme.name else . end)
              end
          ' "$wt" > "$wt.tmp" 2>/dev/null; then
          if cmp -s "$wt.tmp" "$wt"; then rm -f "$wt.tmp"; else mv -f "$wt.tmp" "$wt"; echo "Updated Windows Terminal settings"; fi
        else
          rm -f "$wt.tmp"
          echo "warning: could not parse $wt (comments?), Windows Terminal not configured" >&2
        fi
      done

      # --- PowerToys ---
      pt="$lad/PowerToys/PowerToys.exe"
      ptcfg="$lad/Microsoft/PowerToys"
      if [ ! -x "$pt" ]; then
        echo "Installing PowerToys (winget, user scope)"
        wincmd "winget install --id Microsoft.PowerToys -e --scope user --silent --accept-source-agreements --accept-package-agreements" >/dev/null \
          || echo "warning: PowerToys install failed" >&2
      fi
      if [ -x "$pt" ]; then
        if [ ! -f "$ptcfg/settings.json" ]; then       # first run creates the settings
          winstart "$lad_win\\PowerToys\\PowerToys.exe"
          for _ in $(seq 30); do [ -f "$ptcfg/settings.json" ] && break; sleep 1; done
        fi
        # Stage each settings file as *.tmp; if any differs, restart PowerToys around the swap
        # (Keyboard Manager only reads its config when it starts)
        staged=()
        stage() { if cmp -s "$1.tmp" "$1"; then rm -f "$1.tmp"; else staged+=("$1"); fi; }

        km="$ptcfg/Keyboard Manager"
        mkdir -p "$km"
        ${jq} --arg wt "$lad_win\\Microsoft\\WindowsApps\\wt.exe" \
          '.remapShortcuts.global |= map(if .runProgramFilePath == "@WT@" then .runProgramFilePath = $wt else . end)' \
          ${keyboardManager} > "$km/default.json.tmp"
        stage "$km/default.json"

        ${jq} '.startup = true | .enabled["Keyboard Manager"] = true${lib.optionalString (ap.provider != null) '' | .enabled.AdvancedPaste = true''}' \
          "$ptcfg/settings.json" > "$ptcfg/settings.json.tmp"
        stage "$ptcfg/settings.json"
      '' + lib.optionalString (ap.provider != null) ''
        apcfg="$ptcfg/AdvancedPaste/settings.json"
        if [ -f "$apcfg" ]; then
          ${jq} --argjson p ${lib.escapeShellArg (builtins.toJSON apProvider)} -f ${apFilter} "$apcfg" > "$apcfg.tmp"
          stage "$apcfg"
        fi
        # API key in Windows Credential Locker (added once, left alone afterwards)
        (cd /mnt/c && "$win/WindowsPowerShell/v1.0/powershell.exe" -NoProfile -NonInteractive -Command ${lib.escapeShellArg ''
          [void][Windows.Security.Credentials.PasswordVault,Windows.Security.Credentials,ContentType=WindowsRuntime]
          $v = New-Object Windows.Security.Credentials.PasswordVault
          $r = ${psQuote apVaultResource}; $u = ${psQuote apVaultUser}
          try { [void]$v.Retrieve($r, $u) }
          catch { $v.Add((New-Object Windows.Security.Credentials.PasswordCredential($r, $u, ${psQuote ap.apiKey}))); 'Stored Advanced Paste API key' }
        ''} | tr -d '\r') || echo "warning: could not store the Advanced Paste API key" >&2
      '' + ''

        if [ ''${#staged[@]} -gt 0 ]; then
          wincmd "taskkill /IM PowerToys.exe /T /F" >/dev/null || true   # not running is fine
          sleep 2
          for f in "''${staged[@]}"; do mv -f "$f.tmp" "$f"; done
          winstart "$lad_win\\PowerToys\\PowerToys.exe"
          echo "Updated PowerToys settings (restarted): ''${staged[*]##*/PowerToys/}"
        else
          wincmd 'tasklist /FI "IMAGENAME eq PowerToys.exe"' | grep -qi PowerToys.exe \
            || winstart "$lad_win\\PowerToys\\PowerToys.exe"
        fi
      fi

      # Replace (or append) the dotfiles-managed block of a file, keeping the rest of it.
      # managed_block <file> <comment prefix> <content>
      managed_block() {
        local f="$1" begin="$2 >>> dotfiles (home/base/wsl.nix)" end="$2 <<< dotfiles"
        mkdir -p "$(dirname "$f")"
        { [ -f "$f" ] && sed "\\|^$begin\r\\?\$|,\\|^$end\r\\?\$|d" "$f"
          printf '%s\n%s%s\n' "$begin" "$3" "$end"; } > "$f.tmp"
        if cmp -s "$f.tmp" "$f"; then rm -f "$f.tmp"; else mv -f "$f.tmp" "$f"; echo "Updated $f"; fi
      }

      # --- Windows apps ---
      desktop=$("$win/WindowsPowerShell/v1.0/powershell.exe" -NoProfile -Command '[Environment]::GetFolderPath("Desktop")' | tr -d '\r')
      ${lib.concatMapStrings (app: ''
        if wincmd "winget list --id ${app.id} -e --accept-source-agreements" | grep -qF ${lib.escapeShellArg app.id}; then :; else
          echo "Installing ${app.id} (winget)"
          a="winget install --id ${app.id} -e --silent --accept-source-agreements --accept-package-agreements"
          # user scope if the package offers it, else machine-wide (UAC prompt)
          wincmd "$a --scope user" | grep -q "Successfully installed" || wincmd "$a" >/dev/null \
            || echo "warning: could not install ${app.id}" >&2
        fi
      '' + lib.optionalString (app.shortcut != null) ''
        target=$(wincmd "echo ${app.shortcut}")   # expands %LOCALAPPDATA% etc.
        lnk="$(/usr/bin/wslpath -u "$desktop")/$(basename "$(/usr/bin/wslpath -u "$target")" .exe).lnk"
        if [ ! -e "$lnk" ] && [ -e "$(/usr/bin/wslpath -u "$target")" ]; then
          (cd /mnt/c && "$win/WindowsPowerShell/v1.0/powershell.exe" -NoProfile -Command "\$s = (New-Object -ComObject WScript.Shell).CreateShortcut('$(/usr/bin/wslpath -w "$lnk")'); \$s.TargetPath = '$target'; \$s.Save()") \
            && echo "Added Desktop shortcut: $(basename "$lnk")"
        fi
      '') cfg.apps}

      # --- PowerShell: oh-my-posh ---
      omp_win="$lad_win\\Microsoft\\WindowsApps\\oh-my-posh.exe"   # winget installs it as an MSIX app alias
      if [ ! -x "$(/usr/bin/wslpath -u "$omp_win")" ]; then
        echo "Installing oh-my-posh for Windows (winget, user scope)"
        wincmd "winget install --id JanDeDobbeleer.OhMyPosh -e --scope user --silent --accept-source-agreements --accept-package-agreements" >/dev/null \
          || echo "warning: oh-my-posh install failed" >&2
      fi
      theme="$lad/oh-my-posh/$(basename ${ompTheme})"
      mkdir -p "$(dirname "$theme")"
      cmp -s ${ompTheme} "$theme" || install -m 644 ${ompTheme} "$theme"
      theme_win=$(/usr/bin/wslpath -w "$theme")
      docs=$(/usr/bin/wslpath -u "$("$win/WindowsPowerShell/v1.0/powershell.exe" -NoProfile -Command '[Environment]::GetFolderPath("MyDocuments")' | tr -d '\r')")
      for ps in WindowsPowerShell PowerShell; do   # 5.1 and 7
        managed_block "$docs/$ps/Microsoft.PowerShell_profile.ps1" "#" \
          "& '$omp_win' init pwsh --config '$theme_win' | Invoke-Expression"$'\n'
      done
      # Profiles only load if scripts may run (Windows default: Restricted). RemoteSigned, this user only.
      if [ "$("$win/WindowsPowerShell/v1.0/powershell.exe" -NoProfile -Command 'Get-ExecutionPolicy' | tr -d '\r')" = Restricted ]; then
        "$win/WindowsPowerShell/v1.0/powershell.exe" -NoProfile -Command 'Set-ExecutionPolicy RemoteSigned -Scope CurrentUser -Force' \
          && echo "PowerShell execution policy: RemoteSigned (CurrentUser)"
      fi

      # --- Firefox ---
      for prof in "$appdata"/Mozilla/Firefox/Profiles/*/; do
        if [ -f "$prof/prefs.js" ]; then managed_block "$prof/user.js" "//" ${lib.escapeShellArg firefoxUserJs}; fi
      done
    fi
  '');
}
