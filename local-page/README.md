# local-page

A small skill for AI coding agents. You describe a page, and give your data if you have some. The agent makes one HTML file, saves it on your computer and opens it in your browser.

The page has no hosting, account, server, build step, tracking or network requests. It works offline, and you can print it or keep it for years.

Most of the skill is about design: decide what the page must show, take the look from the subject, and avoid the usual generated style.

## Examples

Download the files in `examples/` and open them in a browser. All people, places and numbers in them are invented.

- `examples/household-budget.html`: where one month went over plan
- `examples/weekend-trip.html`: a two-day trip that depends on the tide

## Install

```bash
npx skills add BorisSlutski/skills/local-page -g -y
```

Needs Node.js 22.20 or newer. To update or remove it later, see the [main README](https://github.com/BorisSlutski/skills#install-update-remove).

### Or copy it by hand for Claude Code

Copy this folder to `~/.claude/skills/local-page`, so that the main file is at `~/.claude/skills/local-page/SKILL.md`.

From the folder that contains this README, on macOS or Linux:

```bash
mkdir -p ~/.claude/skills/local-page
cp -R SKILL.md LICENSE README.md examples ~/.claude/skills/local-page/
```

In Windows PowerShell:

```powershell
New-Item -ItemType Directory -Force "$HOME\.claude\skills\local-page"
Copy-Item -Recurse -Force SKILL.md, LICENSE, README.md, examples "$HOME\.claude\skills\local-page\"
```

If you already have a skill with this name, these commands replace its files. Start a new session, then ask for a page or type `/local-page`.

Other agents that read `SKILL.md` files may also work. I have not tested them.

## Try it

> Make a local page from budget.csv. I want to see where we went over plan this month.

> Plan a page for our weekend trip that I can print. Here are my notes: …

> I am choosing between these three bicycles. Make a page that compares them. I care most about weight and the cost of repairs.

The page is saved in the `local-pages` folder inside your Documents folder, unless you name another place. The agent tells you the path. To change the page, say what to change: "make the table bigger" or "sort by price".

You can ask for any style. Your choice wins over the skill's own design advice.

If you keep a `DESIGN.md` (a text file that describes your colours, fonts and spacing), the skill follows it. You do not need one.

## Limits

- One file, one page. It is not for websites with many pages, shared data or logins.
- Pages use fonts already on your computer, so they look a little different on macOS, Windows and Linux.
- The page is not updated when your data changes. Ask for a new version.
- An AI agent can still make mistakes. Check important numbers and dates.
- The page itself sends nothing, but the agent does read your request and data to make it. Your AI provider's privacy terms apply to that part.
- Anyone who gets the file can read everything in it. Check it for personal data before you share it.

## Credit

The order of work in the skill (style first, then behaviour, then small finishing details) was inspired by the three layers in [Nick Babich's article on UX Planet](https://uxplanet.org/how-to-avoid-the-vibe-coded-design-look-when-building-with-claude-a7f05ebdaf0d) (members only).

## Licence

MIT. See `LICENSE`.
