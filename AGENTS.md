# Agent Guide

This repository manages personal Nix configuration for macOS and WSL.

## Scope

- Personal MacBook Pro: `darwinConfigurations.styx`, also exposed as `darwinConfigurations.MAC-F0Q3XN9HR9`, account `hades` UID 501. This former company laptop is personally owned through the laptop ownership program.
- Company MacBook Air: `darwinConfigurations.MAC-YP2JJ9KNWT`, account `hades` UID 503. It is work-only and must not use the personal `styx` alias.
- The MBP and MBA intentionally share the full `nix/home/home.nix` Home Manager profile and most of the privileged Homebrew baseline. Both install the `tailscale-app` Darwin cask so they can reach charon's tailnet-only SSH. The MBA's company-managed ExpressVPN is excluded from Homebrew. The personal MBP excludes ExpressVPN at the owner's request after its first-install helper failed, and excludes Pritunl and Mullvad VPN at the owner's request. The MBA retains Pritunl and Mullvad VPN. Homebrew cleanup is `none`, so removing their MBP declarations requires an explicit cask uninstall to remove existing installations. Keep their host modules separate so they can diverge later without changing host identity or UID handling.
- Mac mini server: `darwinConfigurations.luna`, account `kerberos`; see `docs/luna-setup.md`.
- WSL host: `nixosConfigurations.wsl`
- Charon VPS (Tencent Cloud via SumoPod, Singapore): `nixosConfigurations.charon`, account `hades`; see `docs/charon-setup.md`.
- Standalone macOS Home Manager profile: `homeConfigurations.hades`
- Shared Home Manager profile: `nix/home/home.nix`
- Primary reference docs: `docs/setup-guide.md`
- Fresh styx migrations use `nix/hosts/mbp/scripts/prepare-migration.py` to snapshot user state outside the flake. Preserve dependency lockfiles and SQLite state with online backups, including committed WAL data; regenerate Nix-managed links on the target. `activate-migration.sh` can import an assisted, checksum-verified export of the validated styx closure and activate it from the MBP's local Terminal, where sudo and app permissions work. See `docs/styx-migration.md`. Verify the source Nix installer before recommending one: the MBA currently uses the NixOS community installer and upstream Nix, not Determinate Nix.
- Verify Claude authentication after restoring sessions: its copied credentials fallback was not recognized on styx, and Keychain import through SSH returned interaction-not-allowed. The console helper `import-claude-keychain.py` imports a fresh named Claude export without printing tokens or putting them in process arguments. It unlocks the default Keychain through a local password prompt and privately backs up a different existing credential before updating it. A duplicate-item result alone does not prove login works. Sign into 1Password separately and enable the MBP's SSH agent; private keys are vault-backed rather than copied files.
- Check Claude login at the MBP console after Keychain import. SSH can still observe a locked default Keychain and report no login while the console reports success; inspect the SSH session's Keychain lock state instead of repeatedly replacing credentials.

## Working Rules

- Prefer the existing Nix module layout over introducing new structure.
- Keep host-specific changes under `nix/hosts/mbp`, `nix/hosts/mba`, `nix/hosts/mac-mini`, `nix/hosts/wsl`, or `nix/hosts/charon`.
- Charon is internet-facing and the least trusted tailnet host: it is disposable and (re)installed only through `nix/hosts/charon/scripts/provision.sh` (nixos-anywhere and disko, erasing the target disk), which stages a one-time Tailscale auth key, the persistent SSH host key and restic credentials from the 1Password item `host-secrets__nixos__charon__provision` (written by `scripts/save-secrets.sh`), then restores `/srv`. It has no account passwords and accepts SSH only from Tailscale addresses (`bootstrapPublicSsh` is an escape hatch for manual installs). Apps are modules under `nix/hosts/charon/apps/` following `apps/aiostreams.nix` (pinned oci-container on `127.0.0.1`, hardened, state in `/srv/<app>`, secrets in `/var/lib/secrets/<app>/env` saved with `save-secrets.sh`, `partOf`/`wantedBy` `charon-apps.target`, conditioned on `!/var/lib/charon/restore-pending`, exposed only through a `tailscale-serve-<app>` oneshot). Nightly backups stop `charon-apps.target` for consistency; see the Applications section of `docs/charon-setup.md`. Docker binds unqualified published ports to `127.0.0.1` because Docker's iptables rules bypass the NixOS firewall; expose apps via `tailscale serve` or Caddy. Charon apps keep all state under `/srv/<app>`, the only path restic backs up (`nix/hosts/charon/backup.nix`); restic credentials live root-only in `/var/lib/secrets/restic/` on the host, never in the flake. The Macs have no Linux builder, so validate charon by evaluating `nixosConfigurations.charon.config.system.build.toplevel.drvPath` and build it on the VPS.
- Luna uses the minimal `nix/home/server.nix` profile; do not import the laptop's desktop apps or hard-coded hades secrets into it. Its Home Manager is activated through the Darwin output.
- Luna uses upstream Nix managed by nix-darwin, the Nix Tailscale system daemon (not Tailscale.app), and Colima as a system LaunchDaemon running as kerberos. Verify boot without GUI login on the actual mini before claiming unattended readiness.
- First luna activation must run at its console with a valid authorized_keys already installed: SSH is restricted to Tailscale source ranges. FileVault and automatic login are manual owner decisions; no change to either is implied by activation. GUI agents need a separate session/permissions design.
- Validate luna with `nix build .#darwinConfigurations.luna.system --no-link` (plus feature flags if needed); activate only on the mini with `sudo darwin-rebuild switch --flake /Users/kerberos/.config/nix#luna`. Use a `path:` flake URL when validating new untracked modules.
- Keep host-specific helper scripts under `nix/hosts/<host>/scripts`.
- Keep shared user packages, shells, Git, prompt, and dotfile behavior under `nix/home`.
- Keep shared host import wiring in `nix/lib/mkImports.nix`; prefer updating host module lists over bypassing the helper.
- Host modules imported through `mkImports.nix` receive Home Manager's helper `lib`; use `pkgs.lib` for Nix module combinators such as `mkAfter` in those modules.
- Keep custom package overrides in `nix/overlays` and reusable local package definitions in `nix/packages`; expose new packages through `nix/overlays/default.nix`.
- Keep Codex CLI user-managed through `nix/home/codex.nix`; use `codex-upgrade` to rerun OpenAI's standalone installer without sudo.
- Keep Herdr user-managed through the pinned upstream flake input and `nix/home/herdr.nix`; update its version in `flake.nix`, run `nix flake update herdr`, and rebuild Home Manager. Its config and wrapper are also owned by that module: mouse capture stays enabled for pane navigation, while the wrapper clears host mouse-reporting modes after Herdr exits so they cannot leak into the parent shell. A Nix upgrade does not replace a running Herdr server. A server restart ends pane processes and restores only the layout unless Herdr has current agent integrations and native session references; check `herdr integration status` and pane session references before restarting active agents. The user-installed Claude and Codex integrations live in their own config directories, outside the Nix-managed Herdr config.
- Keep the Moshi phone-terminal host setup in `nix/hosts/mbp/moshi.nix`, personal MBP only. It adds Nix `mosh` to the user profile because non-interactive SSH commands get the Home Manager profile but not `/opt/homebrew/bin` on PATH, and installs `moshi-hook` into `~/.local/bin` only when missing. `moshi-hook` updates itself and owns its launchd service; do not wrap it in a Home Manager agent or install the `rjyo/moshi` Homebrew formula as well. Pairing (`moshi-hook host setup`, `moshi-hook pair --token …`), first-run choices (`moshi-hook set --first-run`) and agent hooks (`moshi-hook install`, which edits the user-owned `~/.claude/settings.json` and `~/.codex/hooks.json`) are manual steps. Keep Tailscale SSH off on the MBP: it takes port 22 and bypasses `authorized_keys`.
- Keep global npm package management in `nix/home/node-packages.nix`. That module writes `~/.npmrc` so `npm install --global` uses the user-writable `~/.local` prefix instead of the immutable Nix store. Home Manager installs missing packages without upgrading existing ones; use `node-packages-upgrade` for an explicit update of all declared global npm packages.
- Keep Ghostty user-managed through the `ghostty` cask in `nix/home/homebrew.nix`, with its configuration in `nix/home/ghostty.nix`.
- Both MacBooks use Apple's `container` runtime and Opossum for Compose projects. The Opossum cask in `nix/home/homebrew.nix` pulls in Homebrew's `container` formula; keep its tap pinned in both laptop Homebrew modules and trust only the exact Opossum cask. Do not reintroduce OrbStack, Colima, or Docker CLI packages into the shared laptop profile. Luna's Colima/Docker setup and WSL Docker remain separate. See `docs/apple-container.md` for setup and limitations.
- After a Darwin rebuild moves Home Manager packages into `/etc/profiles/per-user/hades`, an already-open zsh prompt may still call the old `~/.nix-profile/bin/starship`. If the rebuild process has exited, restart that shell with `exec zsh -l`; a fresh shell resolves Starship from the new profile.
- Ghostty currently forces zsh shell integration in the shared Home Manager profile. If a host switches its Ghostty shell to fish, update this setting to match; the Darwin laptop modules currently declare fish as the user shell.
- Keep Zed user-managed through the `zed` cask in `nix/home/homebrew.nix`, with settings and font installation in `nix/home/zed.nix`. Zed's buffer uses Geist Mono and its terminal uses SF Mono Terminal at regular weight (400), while its UI uses Geist. Ghostty also uses Geist Mono, with native Italic and Bold Italic styles. The Zed module copies Geist font files and Terminal.app's bundled `SFMono*-Terminal.ttf` files into the top level of `~/Library/Fonts` during Home Manager activation; packaging Geist alone leaves it under a nested `HomeManager` directory, and SF Mono Terminal is otherwise private to Terminal.app.
- Keep Zellij user-managed through `nix/home/zellij.nix`. Its wrapper intentionally normalizes `TMPDIR` outside direnv/Nix `nix-shell.*` temp directories, sets `ZELLIJ_SOCKET_DIR` to a short per-user `/tmp` path to avoid macOS socket path limits, and downgrades Ghostty's outer `TERM` to avoid leaked DSR responses like `?997;2n` when launching Zellij from this repo. Ghostty config sets the left Option key as terminal Alt for Zellij bindings while the right Option key remains available for macOS character input. Zellij clears default bindings so `Alt+Left`/`Alt+Right` stay available for shell word navigation, and `nix/home/zsh.nix` binds the common Option+Arrow escape sequences to zsh word movement so trailing `C`/`D` bytes are not inserted. `Alt+Shift+f` toggles floating panes, `Alt+Shift+n` opens a tab, and `Ctrl+y` launches zellij-forgot. The zellij-autolock plugin is defined but intentionally not loaded because upstream issue fresh2dev/zellij-autolock#20 reports that it can immediately undo manual `Ctrl+g` lock/unlock changes. For Zellij prompts that show `<Del>` on Mac keyboards, use `Fn+Delete`; Ghostty cannot bind `fn` directly.
- Keep the VS Code CLI user-scoped on macOS. Home Manager installs a `code` wrapper for `/Users/hades/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code` because this machine previously had VS Code ownership and app-bundle issues when moving between Homebrew, Home Manager app links, and system locations.
- Keep local secrets outside this flake. The expected external secrets path is documented in `docs/setup-guide.md`.
- Git SSH signing verification is managed through Home Manager. `nix/home/git.nix` writes `~/.config/git/allowed_signers` from the external `userEmail` and `sshSigningKey` values when 1Password signing is enabled.
- SSH and Git signing use the 1Password agent. Do not add `ssh-add --apple-load-keychain` to shell startup. Claude's migration helper writes to the local login Keychain, not iCloud Keychain; do not conflate those stores when discussing its authentication. A 1Password-backed Claude setup-token flow has feature limits and must preserve the user's billing and feature preferences.
- The 1Password CLI is installed by each Mac's nix-darwin `programs._1password` at `/usr/local/bin/op`, the only path the app's CLI integration (Touch ID sign-in) accepts. Do not add `_1password-cli` to Home Manager packages: a copy earlier on PATH falls back to master-password sign-in ("could not find session token"). The stale pre-Darwin profile at `~/.nix-profile` (`home-manager-path` from 2026-10-03) still shadows PATH with an old `op`.
- Do not mutate Nix store paths or Nix-managed Homebrew tap symlinks directly. Change flake inputs or Nix modules instead.
- Use `rg` for repository search.
- Use `nixpkgs-fmt` for Nix formatting when editing Nix files.
- Markdown documentation filenames must be lower kebab case. `AGENTS.md` is the only exception.

## Build And Validation

Run lightweight evaluation before handing off meaningful config changes:

```bash
nix --extra-experimental-features nix-command --extra-experimental-features flakes flake check --no-build
```

For the Darwin host, select the configured host explicitly:

```bash
sudo darwin-rebuild switch --flake /Users/hades/.config/nix#styx --impure
```

The personal MacBook Pro hostname is also exposed as `#MAC-F0Q3XN9HR9`; keep `#styx` as its friendly alias. Use only `#MAC-YP2JJ9KNWT` for the company MacBook Air.

For user-level macOS Home Manager changes, validate the standalone profile without sudo:

```bash
nix --extra-experimental-features nix-command --extra-experimental-features flakes build /Users/hades/.config/nix#homeConfigurations.hades.activationPackage --impure
```

Activate the standalone profile only when the change should be applied to the user environment:

```bash
home-manager switch --extra-experimental-features nix-command --extra-experimental-features flakes --flake /Users/hades/.config/nix#hades --impure
```

Keep root-required macOS settings in the applicable MacBook Darwin configuration; move user packages, shells, Git, prompt, and dotfile behavior through `homeConfigurations.hades` when possible.

For WSL:

```bash
sudo nixos-rebuild switch --flake ~/.config/nix#wsl
```

## Homebrew Notes

Homebrew bootstrap, pinned taps, and privileged casks are managed per laptop through `nix-homebrew` and the applicable `nix/hosts/mbp/homebrew.nix` or `nix/hosts/mba/homebrew.nix` module.

- Keep `homebrew/cask` in `homebrew.taps`.
- Keep `inputs.homebrew-cask` exposed through `nix-homebrew.taps."homebrew/homebrew-cask"`.
- Keep `manaflow-ai/cmux` in `homebrew.taps` and expose `inputs.homebrew-cmux` through `nix-homebrew.taps."manaflow-ai/homebrew-cmux"` for the cmux cask.
- Trust only the exact cmux, AeroSpace, and Opossum casks through `nix-homebrew.trust.casks`; do not trust their complete third-party taps.
- Keep Tinycast user-managed through the official `tinycast` cask in `nix/home/homebrew.nix`, pinned by `inputs.homebrew-cask`. Its former `abue-ammar/tinycast` tap now serves only Intel Macs. The user cask cleanup normalizes the former fully qualified token to `tinycast` so migration does not uninstall the app. Keep launcher preferences in `nix/home/tinycast.nix` so the user-owned Claude app wins duplicate bundle-ID resolution. Tinycast 0.12.15 changed its bundle ID from `com.tinycast.app` to `com.abueammar.tinycast`, and only that release migrates existing data: move an older install through 0.12.15 and open it once before installing anything newer, or the new version starts empty. `brew bundle install --no-upgrade` treats the cask as installed even when `~/Applications/Tinycast.app` is missing, so a rebuild does not restore a deleted app bundle.
- Keep AeroSpace fully user-managed through its official cask and tap in `nix/home/homebrew.nix`; expose `inputs.homebrew-aerospace` through `nix-homebrew.taps."nikitabobko/homebrew-tap"` so its cask stays pinned. Its configuration lives in `nix/home/aerospace.nix`; app updates must not require admin access after the pinned tap has been bootstrapped by Darwin. Its `start-at-login` is `false` because Rift is the window manager started at login; run only one tiling window manager at a time.
- Keep Rift user-managed through the `acsandmann/tap/rift` formula in `nix/home/homebrew.nix`; expose `inputs.homebrew-rift` through `nix-homebrew.taps."acsandmann/homebrew-tap"` in both laptop modules so its tap stays pinned. Its configuration lives in `nix/home/rift.nix`, keeping `com.1password.1password` unmanaged (`manage = false`) and in `auto_focus_blacklist` so 1Password Touch ID prompts do not pull focus onto the main 1Password window, and keeping `Alt+Left`/`Alt+Right` and Zellij's `Alt+Shift+f`/`Alt+Shift+n` unbound. The same module's `launchd.agents.rift` starts Rift at login under Rift's own label, `git.acsandmann.rift`, so `rift service restart|stop` act on it; do not also run `rift service install` or `brew services start`. Accessibility must be granted to `Rift.app` once (`open /opt/homebrew/opt/rift/Rift.app`), and quit a manually opened Rift before the first activation that loads the agent.
- Keep Opossum user-managed through its cask in `nix/home/homebrew.nix`; expose `inputs.homebrew-opossum` through `nix-homebrew.taps."suruseas/homebrew-opossum"` in both laptop modules. The cask depends on Homebrew's Apple `container` formula. Trust only `suruseas/opossum/opossum`, not the whole tap.
- Keep ZapFast user-managed through its cask and `crmne/tap` entry in `nix/home/homebrew.nix`; the tap intentionally stays user-owned so ZapFast can be updated without sudo. Trust only `crmne/tap/zapfast`, not the whole tap. Home Manager's `brew bundle install --no-upgrade` does not upgrade it; use `brew update` and `brew upgrade --cask --appdir="$HOME/Applications" crmne/tap/zapfast` for explicit updates. It is a companion WhatsApp client; account linking happens in the app with the phone.
- Fresh styx bootstrap creates only the user-owned `crmne` tap namespace after nix-homebrew setup, before Home Manager clones `crmne/tap`; the root-owned Taps parent otherwise blocks new namespaces. Do not recursively chown the prefix or pinned taps. Home Manager also creates `share/pwsh/completions` before cask installation so Zed's generated-completion sandbox does not need to create parent directories.
- Keep Spotifast user-managed through the `crmne/tap/spotifast` cask in `nix/home/homebrew.nix`. Trust only that exact cask, not the whole tap. It uses a separate Spotify approval for local playback. The official Spotify desktop cask is intentionally omitted after Spotifast playback was verified with Spotify closed.
- Keep ordinary app-bundle casks out of Darwin `homebrew.casks`; declare them in `nix/home/homebrew.nix` instead. Home Manager writes a user Brewfile and runs `brew bundle install --no-upgrade` with `HOMEBREW_CASK_OPTS=--appdir=/Users/hades/Applications`. Casks with package installers or privileged components may still need the admin path.
- Keep personal-only Chrome at `/Users/hades/Applications/Google Chrome.app`, owned by `hades`, through the MBP module's `installStyxHomebrewCasks` Home Manager activation and separate user Brewfile after shared casks. Styx's Dock entry must use this same user path. Keep Chrome out of Darwin `homebrew.casks` and Nix app packages. It is installed by the styx Darwin profile, not the company MBA or standalone shared Home Manager profile; the shared cask cleanup must not track it. The MBA's existing `/Applications` Dock entry is separate company-host configuration, not a Styx install target.
- If Chrome traps immediately on startup, capture stderr and check ownership of `~/Library/Application Support/Google`. On styx an empty root-owned directory prevented profile creation (`Failed to get the path for 1001`); changing only that directory's ownership to the user fixed startup. Inspect contents before repair; do not recursively chown the Library or reset browser data. See `docs/setup-guide.md`.
- Keep `HOMEBREW_CASK_OPTS` scoped to the user Home Manager activation rather than exporting it as a session variable. A global value also redirects Darwin-managed casks such as 1Password into the user Applications directory; 1Password belongs at `/Applications/1Password.app`.
- Do not enable automatic `brew bundle cleanup` in the user Homebrew module; cleanup sees all Homebrew casks, including privileged casks owned by the Darwin profile.
- Keep `homebrew.onActivation.cleanup = "none"` unless intentionally pruning user-installed Homebrew apps.
- Treat cask ownership changes as state-changing: removing a cask from the user-managed list can uninstall it during Home Manager activation unless it is explicitly exempted or moved through an approved admin/user flow. For audit-only work, report drift without changing cask membership.
- Activation sets `HOMEBREW_NO_INSTALL_FROM_API=1`, so cask behavior should be checked with the no-API path when debugging casks.
- On a fresh Mac, no-API Homebrew bootstrap may clone the full `homebrew/core` history. Check Git process state and pack-file size/mtime before calling it stalled. If the download stalls, stop that activation's Git/Brew processes and seed the ordinary, user-owned core tap from a verified complete checkout on the other Mac. Keep the upstream remote and full history: `brew update` rejects shallow core taps. Do not replace pinned tap symlinks or enable API installs as a workaround. See `docs/styx-migration.md`.
- ExpressVPN is excluded from styx's Darwin cask list after both the cask installer and its normal GUI helper installation failed. Do not reintroduce it during bootstrap. Homebrew cleanup is `none`, so removing its declaration does not remove partial root-owned files from a failed attempt. See `docs/styx-migration.md`. That attempt also created `~/Library/LaunchAgents` as root (holding its `com.express.vpn.client.plist`), which makes Home Manager's `setupLaunchAgents` fail with `Permission denied`; change ownership of only that directory to the user, not recursively.
- If a cask DSL error appears, consider whether `nix-homebrew`, its `brew-src`, and `homebrew-cask` are pinned to compatible revisions.

## Documentation Maintenance

Update this file whenever a change meaningfully alters how future agents should work in this repo.

A meaningful change includes:

- adding, removing, or renaming flake outputs, hosts, modules, or major directories;
- changing rebuild, validation, formatting, or activation commands;
- changing Homebrew management, cask resolution, or cleanup behavior;
- changing where secrets, dotfiles, shells, Git signing, or shared Home Manager configuration live;
- adding a new recurring troubleshooting rule or operational pitfall.
- changing documentation naming conventions.

Small package list edits, version bumps, and lock-file refreshes usually do not need an `AGENTS.md` update unless they change the workflow above.
