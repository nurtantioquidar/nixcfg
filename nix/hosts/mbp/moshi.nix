{ pkgs, lib, ... }:

# Host side for the Moshi phone terminal (https://getmoshi.app): SSH via
# macOS Remote Login, mosh-server for Mosh transport, and the moshi-hook
# daemon for agent notifications and approvals. Personal MBP only.
let
  # moshi-hook updates itself and restarts its own launchd service, so it is
  # user-managed in ~/.local/bin like Claude Code and Codex. The installer's
  # first-run prompt needs a terminal; run `moshi-hook set --first-run` instead.
  moshiHookInstall = pkgs.writeShellScript "moshi-hook-install" ''
    set -eu

    export PATH="$HOME/.local/bin:${pkgs.curl}/bin:${pkgs.gawk}/bin:${pkgs.gnugrep}/bin:${pkgs.gnutar}/bin:${pkgs.gzip}/bin:${pkgs.coreutils}/bin:/usr/bin:/bin:/usr/sbin:/sbin"

    ${pkgs.curl}/bin/curl -fsSL https://getmoshi.app/install.sh \
      | MOSHI_HOOK_SKIP_FIRST_RUN=1 /bin/sh
  '';
in
{
  home-manager.users.hades = {
    # Moshi starts mosh-server over a non-interactive SSH command, whose PATH
    # includes the Home Manager profile but not /opt/homebrew/bin.
    home.packages = [ pkgs.mosh ];

    home.activation.installMoshiHook = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [ ! -x "$HOME/.local/bin/moshi-hook" ]; then
        $DRY_RUN_CMD ${moshiHookInstall} \
          || echo "moshi-hook install failed; rerun: ${moshiHookInstall}" >&2
      fi
    '';
  };
}
