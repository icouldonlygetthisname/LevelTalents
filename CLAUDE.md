# Level Talents

The user's own addon, for WoW Forever only (16001). It spends new talent points in a set order as you level, out of combat only. It's off until enabled per character, and it saves the talent string before each change (`/ltal backup`). README.md describes it.

- Builds live in `Builds.lua`. So far: Shaman, Druid, Hunter, Protection Warrior and Combat Rogue.
- Never spend points in combat, and never on a character that hasn't been enabled.
- **This folder is not a git repo yet.** Run `git init` and make a first commit before relying on it being portable.
- Deploy to `_forever_\Interface\AddOns\LevelTalents`.
