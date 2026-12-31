# mac-migration-audit

Records how your current Mac is set up, then helps you rebuild it on a new one. It has two parts:

- **`mac-migration`**, a command that collects the inventory and restores packages. It works without an AI agent.
- **The skill**, which lets your agent read that inventory and write a migration plan, checklist and list of manual steps.

## Install

```bash
npx skills add BorisSlutski/skills/mac-migration-audit -g -y
export PATH="$HOME/.agents/skills/mac-migration-audit/bin:$PATH"
mac-migration help
```

Needs Node.js 22.20 or newer. The `export` line lasts until you close the terminal; add it to `~/.zshrc` to keep it.

**Without Node:** clone the repo and run the command from there.

```bash
git clone https://github.com/BorisSlutski/skills.git
./skills/mac-migration-audit/bin/mac-migration help
```

<details>
<summary>Download only the launcher</summary>

On its first run it downloads the rest to `~/.cache/mac-migration-audit`. Read the file before you run it.

```bash
export MAC_MIGRATION_BRANCH=HEAD
curl -fsSL https://raw.githubusercontent.com/BorisSlutski/skills/HEAD/mac-migration-audit/bin/mac-migration -o /tmp/mac-migration
chmod +x /tmp/mac-migration
/tmp/mac-migration help
```

To download it again later, add `MAC_MIGRATION_FORCE_REFRESH=1` before the command.

</details>

## Move to a new Mac

**On the old Mac**

1. Preview, then create the bundle (a folder with the inventory):

   ```bash
   mac-migration create-image ~/Desktop/my-mac-bundle --dry-run
   mac-migration create-image ~/Desktop/my-mac-bundle
   ```

2. **Look for secrets in the bundle.** Open every file in `dotfiles/`, and `raw/automation.txt`. See [Secrets](#secrets).
3. Ask your agent for a plan: "Use mac-migration-audit to write a migration plan from ~/Desktop/my-mac-bundle."
4. Push your git work, and copy files that exist only on this Mac. The bundle does not contain your documents or projects.
5. Copy the bundle to the new Mac with AirDrop or a USB drive.

**On the new Mac**

6. Install the command there too, then check the bundle and preview the restore:

   ```bash
   mac-migration validate-bundle ~/Desktop/my-mac-bundle
   mac-migration unimage ~/Desktop/my-mac-bundle --dry-run
   ```

7. Restore. It asks before each group of changes:

   ```bash
   mac-migration unimage ~/Desktop/my-mac-bundle
   ```

8. Fill in the removed secrets. The restore lists the files and line numbers. Then do the manual steps: SSH keys, sign-ins, two-factor codes and App Store apps.

Keep the old Mac until you have checked the new one.

## Commands

| Command | What it does |
|---|---|
| `mac-migration create-image [dir] [--dry-run] [--install-homebrew]` | Collects the inventory. Without `dir`, it creates a dated folder on the Desktop. |
| `mac-migration validate-bundle <dir>` | Checks that the bundle is complete |
| `mac-migration unimage <dir> [--dry-run]` | Restores packages, settings and editor extensions |
| `mac-migration help` | Shows the commands |

If Homebrew is missing on the old Mac, the audit continues without the package list; `--install-homebrew` offers to install it first. On the new Mac, `unimage` asks before it installs Homebrew.

## What it collects

- macOS version, hardware and disk use
- Homebrew packages, and the versions of common developer tools
- git settings, SSH public key names and SSH config
- shell files such as `.zshrc`, and Starship settings
- VS Code and Cursor extensions
- installed applications and when you last used them
- git repositories up to five folders deep in your home folder (at most 200), with unsaved and unpushed work
- launch agents, cron jobs and fonts

The audit does not change your settings or files. It writes the bundle, and temporary copies of the inventory in `/tmp`, also with `--dry-run`. Delete those when you finish:

```bash
rm -f /tmp/mac-migration-*.txt /tmp/vscode-extensions.txt /tmp/cursor-extensions.txt
```

## Secrets

It never reads private SSH keys, the Keychain or browser passwords. In your shell files, cron jobs, git and SSH settings, repository list and `Brewfile`, it replaces these with `[REDACTED]`:

- values with names such as `PASSWORD`, `DB_PASS`, `API_KEY` or `authToken`
- passwords and tokens inside web and database addresses
- passwords in command options and HTTP headers
- well-known token formats, for example from GitHub, Slack and AWS
- private key blocks

**No filter finds every secret.** A password under an ordinary name, such as `export FOO=hunter2`, stays. The bundle also shows your computer's name, folder paths and repository addresses. Check it before you copy it, and do not put it in a public place or a shared drive.

## Limits

- Before it replaces a file, `unimage` saves the old one next to it, for example `.zshrc.bak-20260314-101500-a1b2`. Delete these when you no longer need them.
- `unimage` skips a shell file that has a syntax error, and tells you to copy it by hand.
- Bundles made with an older version of this tool can still contain passwords. Create a new one.
- Git repositories are listed, not cloned.
