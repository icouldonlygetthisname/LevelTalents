local _, ns = ...

-- Class trainer spells that the levelling builds don't need, marked in the
-- trainer window so you can save the gold. Nothing is bought or skipped for you.
-- Each entry is { spell, from level, kind, reason }:
--   from level: 0 marks every rank, 32 marks the ranks the trainer offers from level 32 up.
--   kind: "skip" (red) is not worth buying for the build, "maybe" (yellow) is
--   situational, so buy it only if you use it.
-- Names must match the trainer exactly (English client).
ns.TrainerSkips = {
    WARRIOR = { -- Protection
        { "Slam", 0, "skip", "cast time, not used with a shield" },
        { "Mocking Blow", 0, "skip", "Taunt covers it" },
        { "Pummel", 0, "skip", "Berserker Stance, Shield Bash interrupts" },
        { "Hamstring", 32, "skip", "higher ranks only add damage" },
        { "Shield Bash", 32, "skip", "higher ranks only add damage" },
        { "Mortal Strike", 0, "skip", "talent not in this build" },
        { "Bloodthirst", 0, "skip", "talent not in this build" },
        { "Overpower", 28, "maybe", "Battle Stance only" },
        { "Execute", 32, "maybe", "Battle or Berserker Stance only" },
        { "Retaliation", 0, "maybe", "Battle Stance, long cooldown" },
        { "Intercept", 0, "maybe", "Berserker Stance only" },
        { "Whirlwind", 0, "maybe", "Berserker Stance only" },
        { "Berserker Rage", 0, "maybe", "Berserker Stance only" },
        { "Recklessness", 0, "maybe", "Berserker Stance, long cooldown" },
        { "Charge", 26, "maybe", "higher ranks only add rage" },
    },

    HUNTER = {
        { "Distracting Shot", 0, "skip", "group threat tool" },
        { "Wing Clip", 38, "skip", "higher ranks only add damage" },
        { "Trueshot Aura", 0, "skip", "talent not in this build" },
        { "Summon Hawk", 0, "skip", "talent not in this build" },
        { "Counterattack", 0, "skip", "talent not in this build" },
        { "Sniper Shot", 0, "skip", "talent not in this build" },
        { "Viper Sting", 0, "maybe", "mana drain, rarely needed solo" },
        { "Scorpid Sting", 0, "maybe", "Serpent Sting is better solo" },
        { "Scare Beast", 30, "maybe", "rank 1 covers most levelling mobs" },
        { "Disengage", 34, "maybe", "higher ranks only drop more threat" },
        { "Eyes of the Beast", 0, "maybe", "scouting only" },
        { "Aspect of the Wild", 0, "maybe", "nature resistance, for raids" },
        { "Tranquilizing Shot", 0, "maybe", "removes enrage, for raids" },
    },

    SHAMAN = { -- Enhancement
        { "Frost Resistance Totem", 0, "skip", "resistance, for raids" },
        { "Fire Resistance Totem", 0, "skip", "resistance, for raids" },
        { "Nature Resistance Totem", 0, "skip", "resistance, for raids" },
        { "Windwall Totem", 0, "skip", "rarely needed" },
        { "Sentry Totem", 0, "skip", "scouting only" },
        { "Far Sight", 0, "skip", "scouting only" },
        { "Rockbiter Weapon", 34, "skip", "Windfury Weapon replaces it from 30" },
        { "Mana Tide Totem", 0, "skip", "talent not in this build" },
        { "Riptide", 0, "skip", "talent not in this build" },
        { "Lightning Shield", 48, "maybe", "Water Shield from 42" },
        { "Frostbrand Weapon", 0, "maybe", "Windfury is the main imbue" },
        { "Stoneclaw Totem", 18, "maybe", "rank 1 still pulls mobs off you" },
        { "Purge", 32, "maybe", "rank 2 only removes a second buff" },
        { "Poison Cleansing Totem", 0, "maybe", "Cure Poison does it for you" },
        { "Disease Cleansing Totem", 0, "maybe", "Cure Disease does it for you" },
    },

    ROGUE = { -- Combat
        { "Backstab", 12, "skip", "needs a dagger, Sinister Strike for Combat" },
        { "Ambush", 0, "skip", "needs a dagger" },
        { "Mutilate", 0, "skip", "talent not in this build" },
        { "Death Mark", 0, "skip", "talent not in this build" },
        { "Mind-numbing Poison", 0, "skip", "for PvP" },
        { "Mind-numbing Poison II", 0, "skip", "for PvP" },
        { "Mind-numbing Poison III", 0, "skip", "for PvP" },
        { "Wound Poison", 0, "skip", "for PvP" },
        { "Wound Poison II", 0, "skip", "for PvP" },
        { "Wound Poison III", 0, "skip", "for PvP" },
        { "Wound Poison IV", 0, "skip", "for PvP" },
        { "Feint", 28, "skip", "group threat tool" },
        { "Garrote", 22, "maybe", "Cheap Shot is the usual Combat opener" },
        { "Gouge", 18, "maybe", "higher ranks only add damage" },
        { "Kick", 26, "maybe", "higher ranks only add damage" },
        { "Expose Armor", 26, "maybe", "for groups, costs your combo points" },
        { "Sap", 28, "maybe", "rank 1 covers most levelling mobs" },
        { "Crippling Poison II", 0, "maybe", "rank 1 slows the same" },
        { "Blind", 0, "maybe", "needs reagents, mostly for PvP" },
        { "Blinding Powder", 0, "maybe", "only needed for Blind" },
    },

    DRUID = { -- Feral
        { "Starfire", 0, "skip", "Balance spell, not used in forms" },
        { "Hurricane", 0, "skip", "Balance spell, not used in forms" },
        { "Tranquility", 0, "skip", "group heal" },
        { "Soothe Animal", 0, "skip", "rarely needed" },
        { "Insect Swarm", 0, "skip", "talent not in this build" },
        { "Wild Growth", 0, "skip", "talent not in this build" },
        { "Wrath", 30, "maybe", "only for pulling, a low rank does" },
        { "Moonfire", 34, "maybe", "only for pulling, a low rank does" },
        { "Hibernate", 38, "maybe", "rank 1 is enough while levelling" },
        { "Nature's Grasp", 0, "maybe", "caster form only" },
        { "Gift of the Wild", 0, "maybe", "group buff, needs reagents" },
        { "Ravage", 0, "maybe", "only from Prowl behind the target" },
    },
}
