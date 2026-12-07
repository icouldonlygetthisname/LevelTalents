local ADDON, ns = ...

local PREFIX = "|cff66ccffLevel Talents:|r "
local MAX_BACKUPS = 10
local COMMIT_TIMEOUT = 30
local PANEL_RETRY = 5
local PRIMARY_SPEC_GROUP = 1

local db
local committing
local failedLevel
local waitingForCombat = false
local panelRetryQueued = false
local currencyRunQueued = false
local lastNotice

local function Say(message)
    print(PREFIX .. message)
end

-- Automatic runs repeat often, so they only report a problem when it changes.
local function Notify(message, manual)
    if manual or message ~= lastNotice then
        Say(message)
    end
    lastNotice = message
end

-- On Forever, UnitName returns ("First Surname", "Surname").
local function IsProtected()
    return ns.ProtectedCharacters[(UnitName("player"))] == true
end

local function CurrentBuild()
    local _, classToken = UnitClass("player")
    return ns.Builds[classToken]
end

-- Unspent talent points, or nil if the game doesn't say. The three trees share
-- one currency, so each currency is counted once.
local function UnspentPoints(configID)
    local config = C_Traits.GetConfigInfo(configID)
    if not config or not config.treeIDs or not C_Traits.GetTreeCurrencyInfo then
        return nil
    end
    local byCurrency, found = {}, false
    for _, treeID in ipairs(config.treeIDs) do
        for _, currency in ipairs(C_Traits.GetTreeCurrencyInfo(configID, treeID, false) or {}) do
            byCurrency[currency.traitCurrencyID] = currency.quantity
            found = true
        end
    end
    if not found then
        return nil
    end
    local total = 0
    for _, quantity in pairs(byCurrency) do
        total = total + quantity
    end
    return total
end

local function EntryDetails(configID, entryID)
    local entry = C_Traits.GetEntryInfo(configID, entryID)
    local definition = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
    if not definition then
        return nil
    end
    local spellID = definition.spellID or definition.overriddenSpellID
    local name = definition.overrideName or (spellID and C_Spell.GetSpellName(spellID))
    return spellID, name
end

-- Reads the character's talent tree and matches it to the build. Nothing is
-- bought unless every talent in the build was found.
local function ReadTree(configID, build)
    local config = C_Traits.GetConfigInfo(configID)
    if not config or not config.treeIDs then
        return nil
    end

    local nameBySpell = {}
    for name, spellID in pairs(build.talents) do
        if spellID then
            nameBySpell[spellID] = name
        end
    end

    local tree = { nodes = {}, purchased = {}, offBuild = {} }
    for _, treeID in ipairs(config.treeIDs) do
        for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
            local info = C_Traits.GetNodeInfo(configID, nodeID)
            if info then
                local talent, displayName, matchedEntry, matchedSpell
                for _, entryID in ipairs(info.entryIDs) do
                    local spellID, name = EntryDetails(configID, entryID)
                    displayName = displayName or name
                    local match = (spellID and nameBySpell[spellID])
                        or (name and build.talents[name] ~= nil and name)
                    if match then
                        talent, matchedEntry, matchedSpell = match, entryID, spellID
                        break
                    end
                end
                if talent then
                    tree.nodes[talent] = { nodeID = nodeID, entryID = matchedEntry, spellID = matchedSpell }
                    tree.purchased[talent] = info.ranksPurchased
                elseif info.ranksPurchased > 0 then
                    tree.offBuild[#tree.offBuild + 1] = {
                        name = displayName or ("node " .. nodeID),
                        ranks = info.ranksPurchased,
                    }
                end
            end
        end
    end
    return tree
end

local function PlannedRanks(build)
    local totals = {}
    for _, step in ipairs(build.order) do
        totals[step[2]] = (totals[step[2]] or 0) + step[3]
    end
    return totals
end

-- Anything spent outside the build stops the addon, because fixing it would
-- mean refunding talents the player chose.
local function FindProblem(build, tree)
    local totals = PlannedRanks(build)
    for talent in pairs(totals) do
        if not tree.nodes[talent] then
            return talent .. " was not found in the talent tree"
        end
    end
    if tree.offBuild[1] then
        return tree.offBuild[1].name .. " is not part of this build"
    end
    for talent, ranks in pairs(tree.purchased) do
        if ranks > (totals[talent] or 0) then
            return talent .. " has more ranks than this build uses"
        end
    end
end

-- Ranks of each talent in the first `points` ranks of the order.
local function RanksInOrder(build, points)
    local due = {}
    for _, step in ipairs(build.order) do
        local talent, count = step[2], step[3]
        local taken = math.max(0, math.min(count, points))
        due[talent] = (due[talent] or 0) + taken
        points = points - taken
    end
    return due
end

-- Read-only comparison of the primary spec with the build. The result is also
-- saved, so it can be read from SavedVariables after a reload.
local function CheckBuild()
    local build = CurrentBuild()
    if not build then
        Say("no build is set up for this class yet.")
        return
    end
    local configID = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(PRIMARY_SPEC_GROUP)
    local tree = configID and ReadTree(configID, build)
    if not tree then
        Say("talent data is not ready yet.")
        return
    end

    local level = UnitLevel("player")
    local totals = PlannedRanks(build)
    local spent = 0
    for _, ranks in pairs(tree.purchased) do
        spent = spent + ranks
    end
    local due = RanksInOrder(build, spent)
    local talents = {}
    for talent in pairs(totals) do
        talents[#talents + 1] = talent
    end
    table.sort(talents)

    local lines = {}
    for _, extra in ipairs(tree.offBuild) do
        lines[#lines + 1] = ("Not in build: %s, %d %s"):format(extra.name, extra.ranks, extra.ranks == 1 and "rank" or "ranks")
    end
    for _, talent in ipairs(talents) do
        local have = tree.purchased[talent] or 0
        if not tree.nodes[talent] then
            lines[#lines + 1] = "Not found in the talent tree: " .. talent
        elseif have > totals[talent] then
            lines[#lines + 1] = ("Too many ranks: %s, has %d, build uses %d"):format(talent, have, totals[talent])
        elseif have ~= due[talent] then
            lines[#lines + 1] = ("Out of order: %s, has %d, the build has %d after %d points"):format(talent, have, due[talent], spent)
        end
    end
    local unspent = UnspentPoints(configID)
    if unspent and unspent > 0 then
        lines[#lines + 1] = ("Unspent points: %d"):format(unspent)
    end

    db.lastCheck = { build = build.name, level = level, time = time(), lines = lines }
    if #lines == 0 then
        Say(("matches %s at level %d."):format(build.name, level))
        return
    end
    Say(("%d differences from %s at level %d:"):format(#lines, build.name, level))
    for _, line in ipairs(lines) do
        Say(line)
    end
end

local function BuyRank(configID, node)
    local info = C_Traits.GetNodeInfo(configID, node.nodeID)
    if not info then
        return false
    end
    if info.type == Enum.TraitNodeType.Selection and info.ranksPurchased == 0 then
        return C_Traits.CanPurchaseRank(configID, node.nodeID, node.entryID)
            and C_Traits.SetSelection(configID, node.nodeID, node.entryID)
    end
    return info.canPurchaseRank and C_Traits.PurchaseRank(configID, node.nodeID)
end

-- Walks the order from the start. Ranks already owned count towards the
-- earliest steps. Buying stops at the first rank that can't be bought, which is
-- usually because the points have run out, so a later talent never jumps the
-- queue. The character's level isn't checked: points are spent when they exist.
local function StagePurchases(configID, build, tree)
    local owned = {}
    for talent, ranks in pairs(tree.purchased) do
        owned[talent] = ranks
    end

    local bought = { rows = {} }
    local position = 0
    for _, step in ipairs(build.order) do
        local talent, count = step[2], step[3]
        for _ = 1, count do
            position = position + 1
            if (owned[talent] or 0) > 0 then
                owned[talent] = owned[talent] - 1
            elseif BuyRank(configID, tree.nodes[talent]) then
                bought[#bought + 1] = talent
                bought.rows[#bought] = position
            else
                return bought, talent
            end
        end
    end
    return bought
end

-- Says why points would not be spent right now, using the same checks as Run.
local function PlanNotice(build, tree, configID)
    if not tree then
        return "Talent data is not ready yet."
    end
    if IsProtected() then
        return "This character is protected, so nothing will be spent."
    end
    if not db.enabled then
        return "Automatic spending is off. Use /ltal on to start it."
    end
    if C_SpecializationInfo.GetActiveSpecGroup() ~= PRIMARY_SPEC_GROUP then
        return "Your second spec is active, so nothing will be spent. This list shows your primary spec."
    end
    if C_ClassTalents.GetStarterBuildActive() then
        return "The Starter Build is active, so nothing will be spent."
    end
    if C_Traits.ConfigHasStagedChanges(configID) then
        return "There are unapplied talent changes, so nothing will be spent."
    end
    local problem = FindProblem(build, tree)
    if problem then
        return "Stopped, because " .. problem .. "."
    end
    if failedLevel == UnitLevel("player") then
        return "The last attempt failed. Use /ltal run to try again."
    end
end

-- Read-only view of the build, one row per rank, for the window. It walks the
-- order the same way as StagePurchases, so it shows what a run would do.
function ns.GetPlan()
    local build = CurrentBuild()
    if not build then
        return nil
    end

    local configID = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(PRIMARY_SPEC_GROUP)
    local tree = configID and ReadTree(configID, build)
    local level = UnitLevel("player")
    local unspent = configID and UnspentPoints(configID) or 0
    local totals = PlannedRanks(build)
    local plan = {
        build = build,
        level = level,
        unspent = unspent,
        rows = {},
        learned = 0,
        enabled = db.enabled,
        protected = IsProtected(),
        notice = PlanNotice(build, tree, configID),
    }

    local owned, ranksSoFar = {}, {}
    if tree then
        for talent, ranks in pairs(tree.purchased) do
            owned[talent] = ranks
        end
    end

    for _, step in ipairs(build.order) do
        local startLevel, talent, count = step[1], step[2], step[3]
        local node = tree and tree.nodes[talent]
        for offset = 0, count - 1 do
            ranksSoFar[talent] = (ranksSoFar[talent] or 0) + 1
            -- The level from the build list, shown for reference only.
            local rankLevel = startLevel + offset
            local state
            if not tree then
                state = "unknown"
            elseif (owned[talent] or 0) > 0 then
                owned[talent] = owned[talent] - 1
                state = "learned"
                plan.learned = plan.learned + 1
            elseif unspent > 0 then
                unspent = unspent - 1
                state = "due"
            else
                state = "upcoming"
            end

            local row = {
                level = rankLevel,
                talent = talent,
                rank = ranksSoFar[talent],
                maxRank = totals[talent],
                spellID = (node and node.spellID) or build.talents[talent] or nil,
                state = state,
            }
            plan.rows[#plan.rows + 1] = row
            if tree and state ~= "learned" and not plan.nextRow then
                plan.nextRow = #plan.rows
            end
        end
    end

    -- Run waits for the talent window to close, so say so while it is open.
    local nextInfo = plan.nextRow and plan.rows[plan.nextRow]
    if not plan.notice and nextInfo and nextInfo.state == "due"
        and PlayerSpellsFrame and PlayerSpellsFrame:IsShown() then
        plan.notice = "Points that are due are spent when you close the talent window."
    end
    return plan
end

local function SaveBackup(importString)
    table.insert(db.backups, 1, {
        level = UnitLevel("player"),
        time = time(),
        import = importString,
    })
    while #db.backups > MAX_BACKUPS do
        table.remove(db.backups)
    end
end

local function Summarize(bought)
    local parts = {}
    local index = 0
    for _, talent in ipairs(bought) do
        if parts[index] and parts[index].talent == talent then
            parts[index].count = parts[index].count + 1
        else
            index = index + 1
            parts[index] = { talent = talent, count = 1 }
        end
    end
    local text = {}
    for i, part in ipairs(parts) do
        text[i] = part.count > 1 and (part.talent .. " x" .. part.count) or part.talent
    end
    return table.concat(text, ", ")
end

local function FailRun(configID, message, manual)
    C_Traits.RollbackConfig(configID)
    failedLevel = UnitLevel("player")
    Notify(message, manual)
end

local function QueuePanelRetry(run)
    if panelRetryQueued then
        return
    end
    panelRetryQueued = true
    C_Timer.After(PANEL_RETRY, function()
        panelRetryQueued = false
        run("auto")
    end)
end

local function Run(mode)
    local manual = mode ~= "auto"
    local preview = mode == "preview"

    if IsProtected() then
        if manual then
            Say("this character is protected, so nothing was changed.")
        end
        return
    end
    if not preview and not db.enabled then
        if manual then
            Say("off for this character. Use /ltal on first.")
        end
        return
    end
    if mode == "auto" and failedLevel == UnitLevel("player") then
        return
    end
    if committing then
        if manual then
            Say("still applying the last change.")
        end
        return
    end
    if InCombatLockdown() then
        if preview then
            Say("not available in combat.")
        else
            waitingForCombat = true
            if manual then
                Say("in combat, so this will run when combat ends.")
            end
        end
        return
    end
    if PlayerSpellsFrame and PlayerSpellsFrame:IsShown() then
        if manual then
            Say("close the talent window first.")
        end
        if not preview then
            QueuePanelRetry(Run)
        end
        return
    end

    local build = CurrentBuild()
    if not build then
        if manual then
            Say("no build is set up for this class yet.")
        end
        return
    end

    -- The second spec gets its own build later, so it is left alone for now.
    local specGroup = C_SpecializationInfo.GetActiveSpecGroup()
    if specGroup ~= PRIMARY_SPEC_GROUP then
        Notify("your second spec is active, so nothing was changed.", manual)
        return
    end

    local configID = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(specGroup)
    local tree = configID and ReadTree(configID, build)
    if not tree then
        if manual then
            Say("talent data is not ready yet.")
        end
        return
    end

    if C_ClassTalents.GetStarterBuildActive() then
        Notify("the Starter Build is active, so nothing was changed.", manual)
        return
    end
    if C_Traits.ConfigHasStagedChanges(configID) then
        Notify("there are unapplied talent changes, so nothing was changed.", manual)
        return
    end

    local problem = FindProblem(build, tree)
    if problem then
        Notify(build.name .. ": stopped, because " .. problem .. ". Nothing was changed.", manual)
        return
    end

    local backup = C_Traits.GenerateImportString(configID)
    local bought, nextTalent = StagePurchases(configID, build, tree)
    if #bought == 0 then
        if manual then
            local unspent = UnspentPoints(configID)
            if not nextTalent then
                Say("this build is complete.")
            elseif unspent and unspent > 0 then
                Say(("%s can't be learned yet, although %d %s unspent."):format(
                    nextTalent, unspent, unspent == 1 and "point is" or "points are"))
            else
                Say("no unspent points. Next talent: " .. nextTalent .. ".")
            end
        end
        return
    end

    local names = Summarize(bought)
    if preview then
        C_Traits.RollbackConfig(configID)
        Say("would learn: " .. names)
        return
    end

    if not C_Traits.IsReadyForCommit() then
        FailRun(configID, "could not apply talents yet. Use /ltal run to try again.", manual)
        return
    end

    SaveBackup(backup)
    if not C_Traits.CommitConfig(configID) then
        FailRun(configID, "could not apply talents. Use /ltal run to try again.", manual)
        return
    end

    local commit = { configID = configID, names = names, rows = bought.rows }
    committing = commit
    C_Timer.After(COMMIT_TIMEOUT, function()
        if committing == commit then
            committing = nil
        end
    end)
end

local copyFrame

local function ShowCopyWindow(text)
    if not copyFrame then
        copyFrame = CreateFrame("Frame", "LevelTalentsCopyFrame", UIParent, "BasicFrameTemplateWithInset")
        copyFrame:SetSize(460, 90)
        copyFrame:SetPoint("CENTER")
        copyFrame:SetFrameStrata("DIALOG")
        if copyFrame.TitleText then
            copyFrame.TitleText:SetText("Level Talents backup: press Ctrl+C")
        end

        local box = CreateFrame("EditBox", nil, copyFrame, "InputBoxTemplate")
        box:SetSize(420, 24)
        box:SetPoint("CENTER", 0, -10)
        box:SetAutoFocus(true)
        box:SetScript("OnEscapePressed", function()
            copyFrame:Hide()
        end)
        copyFrame.box = box
    end
    copyFrame:Show()
    copyFrame.box:SetText(text)
    copyFrame.box:SetFocus()
    copyFrame.box:HighlightText()
end

local function ShowStatus()
    local build = CurrentBuild()
    local state = db.enabled and "on" or "off"
    if IsProtected() then
        state = "protected"
    end
    Say("this character: " .. state .. ". Build: " .. (build and build.name or "none for this class") .. ".")
end

SLASH_LEVELTALENTS1 = "/leveltalents"
SLASH_LEVELTALENTS2 = "/ltal"
SlashCmdList.LEVELTALENTS = function(input)
    local command = strtrim(input or ""):lower()
    if command == "on" then
        if IsProtected() then
            Say("this character is protected, so it stays off.")
            return
        end
        db.enabled = true
        failedLevel = nil
        lastNotice = nil
        Say("on for this character.")
        Run("manual")
    elseif command == "off" then
        db.enabled = false
        waitingForCombat = false
        Say("off for this character.")
    elseif command == "run" then
        failedLevel = nil
        Run("manual")
    elseif command == "preview" then
        Run("preview")
    elseif command == "check" then
        CheckBuild()
    elseif command == "backup" then
        local latest = db.backups[1]
        if latest then
            ShowCopyWindow(latest.import)
        else
            Say("no backups yet.")
        end
    elseif command == "status" then
        ShowStatus()
    elseif command == "show" then
        ns.ToggleWindow()
    else
        Say("/ltal show, on, off, status, check, preview, run, backup")
    end
    ns.RefreshWindow()
end

local function Later(delay)
    C_Timer.After(delay, function()
        Run("auto")
        ns.RefreshWindow()
    end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON then
            return
        end
        self:UnregisterEvent("ADDON_LOADED")
        LevelTalentsCharDB = LevelTalentsCharDB or {}
        db = LevelTalentsCharDB
        db.enabled = db.enabled == true
        db.backups = db.backups or {}
        ns.db = db
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("PLAYER_LEVEL_UP")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("TRAIT_CONFIG_UPDATED")
        self:RegisterEvent("CONFIG_COMMIT_FAILED")
        -- Points can arrive without a level-up, for example from legacy ranks.
        self:RegisterEvent("TRAIT_TREE_CURRENCY_INFO_UPDATED")
    elseif event == "TRAIT_TREE_CURRENCY_INFO_UPDATED" then
        -- Fires several times per change, including for our own commits; one
        -- run shortly after is enough, and it is quiet when nothing is due.
        if not currencyRunQueued then
            currencyRunQueued = true
            C_Timer.After(2, function()
                currencyRunQueued = false
                Run("auto")
                ns.RefreshWindow()
            end)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        ns.RestoreWindow()
        Later(3)
    elseif event == "PLAYER_LEVEL_UP" then
        -- New points can arrive slightly after the level-up event.
        failedLevel = nil
        Later(2)
        Later(6)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if waitingForCombat then
            waitingForCombat = false
            Later(1)
        end
    elseif event == "TRAIT_CONFIG_UPDATED" then
        if committing and ... == committing.configID then
            Say("learned " .. committing.names .. ".")
            ns.MarkLearned(committing.rows)
            committing = nil
        end
        ns.RefreshWindow()
    elseif event == "CONFIG_COMMIT_FAILED" then
        if committing and ... == committing.configID then
            local configID = committing.configID
            committing = nil
            FailRun(configID, "the game rejected the talent change. Use /ltal run to try again.", true)
        end
        ns.RefreshWindow()
    end
end)
