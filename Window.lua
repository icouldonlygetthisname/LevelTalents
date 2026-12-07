local _, ns = ...

-- The build as a list, one row per talent rank in the order it is learned, in
-- two columns. It sits on the right of the game's talent window whenever that
-- is open, and floats on its own after /ltal show. This file only displays:
-- everything it shows comes from ns.GetPlan.

local WIDTH = 460
local FLOAT_HEIGHT = 700
local HEADER = 106 -- space above the rows
local SIDE = 10
local COLUMN_GAP = 10
local MAX_ROW, MIN_ROW = 26, 16
local FALLBACK_ICON = 134400 -- question mark
local TALENT_ADDON = "Blizzard_PlayerSpells"

-- Every state has its own word, so nothing depends on telling colours apart.
local STATES = {
    new = { label = "New", text = { 1, 0.85, 0.2 }, back = { 1, 0.75, 0, 0.28 } },
    learned = { label = "Done", text = { 0.35, 0.85, 0.35 }, back = { 0.2, 0.7, 0.2, 0.1 } },
    due = { label = "Due", text = { 1, 0.55, 0.2 }, back = { 1, 0.45, 0, 0.2 } },
    next = { label = "Next", text = { 0.4, 0.8, 1 }, back = { 0.2, 0.6, 1, 0.22 } },
    upcoming = { label = "", text = { 0.6, 0.6, 0.6 } },
    unknown = { label = "", text = { 0.6, 0.6, 0.6 } },
}

local frame
local rows = {}
local justLearned = {}
local refreshPending = false
local docked = false
local hooked = false

local function TalentsOpen()
    local talents = PlayerSpellsFrame and PlayerSpellsFrame.TalentsFrame
    return talents ~= nil and talents:IsVisible()
end

local function SavePosition()
    local point, _, relativePoint, x, y = frame:GetPoint()
    ns.db.window = { point = point, relativePoint = relativePoint, x = x, y = y }
end

local function Row_OnEnter(self)
    if self.spellID then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(self.spellID)
        GameTooltip:Show()
    end
end

local function Row_OnLeave()
    GameTooltip:Hide()
end

local function GetRow(index)
    local row = rows[index]
    if row then
        return row
    end

    row = CreateFrame("Frame", nil, frame)
    row:EnableMouse(true)
    row:SetScript("OnEnter", Row_OnEnter)
    row:SetScript("OnLeave", Row_OnLeave)

    row.back = row:CreateTexture(nil, "BACKGROUND")
    row.back:SetAllPoints()

    row.level = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    row.level:SetPoint("LEFT", 2, 0)
    row.level:SetWidth(18)
    row.level:SetJustifyH("RIGHT")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", row.level, "RIGHT", 5, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.status = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    row.status:SetPoint("RIGHT", -3, 0)
    row.status:SetWidth(30)
    row.status:SetJustifyH("RIGHT")

    row.rank = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.rank:SetPoint("RIGHT", row.status, "LEFT", -4, 0)
    row.rank:SetWidth(24)
    row.rank:SetJustifyH("RIGHT")

    -- Long names are cut short here; the tooltip has the full name.
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
    row.name:SetPoint("RIGHT", row.rank, "LEFT", -4, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    rows[index] = row
    return row
end

-- Rows fill the left column first, then the right one, and shrink to fit the
-- window's height so the whole build is visible without scrolling.
local function PlaceRow(row, index, count)
    local perColumn = math.ceil(count / 2)
    local rowHeight = math.floor((frame:GetHeight() - HEADER - SIDE) / perColumn)
    rowHeight = math.max(MIN_ROW, math.min(MAX_ROW, rowHeight))
    local columnWidth = (WIDTH - 2 * SIDE - COLUMN_GAP) / 2
    local column = index > perColumn and 1 or 0
    local line = column == 1 and (index - perColumn - 1) or (index - 1)

    row:ClearAllPoints()
    row:SetSize(columnWidth, rowHeight)
    row:SetPoint("TOPLEFT", SIDE + column * (columnWidth + COLUMN_GAP), -(HEADER + line * rowHeight))
end

local function DisplayState(info, index, nextRow)
    if info.state == "learned" and justLearned[index] then
        return "new"
    end
    if info.state == "upcoming" and index == nextRow then
        return "next"
    end
    return info.state
end

local function UpdateRow(index, info, plan)
    local row = GetRow(index)
    local state = DisplayState(info, index, plan.nextRow)
    local style = STATES[state]
    local dim = state == "upcoming" or state == "unknown"

    PlaceRow(row, index, #plan.rows)
    row.spellID = info.spellID
    row.level:SetText(info.level)
    row.icon:SetTexture(info.spellID and C_Spell.GetSpellTexture(info.spellID) or FALLBACK_ICON)
    row.icon:SetDesaturated(dim)
    row.icon:SetAlpha(dim and 0.6 or 1)
    row.name:SetText(info.talent)
    row.name:SetAlpha(dim and 0.7 or 1)
    row.rank:SetText(info.rank .. "/" .. info.maxRank)
    row.rank:SetAlpha(dim and 0.7 or 1)
    row.status:SetText(style.label)
    row.status:SetTextColor(style.text[1], style.text[2], style.text[3])
    if style.back then
        row.back:SetColorTexture(style.back[1], style.back[2], style.back[3], style.back[4])
        row.back:Show()
    else
        row.back:Hide()
    end
    row:Show()
end

local function SpendingState(plan)
    if plan.protected then
        return "protected"
    end
    return plan.enabled and "on" or "off"
end

local function NextLine(plan)
    local info = plan.nextRow and plan.rows[plan.nextRow]
    if not info then
        return "Every talent in this build is learned."
    end
    local where = ("%s, rank %d of %d"):format(info.talent, info.rank, info.maxRank)
    if info.state == "due" then
        return "Due now: " .. where
    end
    return ("Next: %s, at your next talent point"):format(where)
end

local function Refresh()
    if not frame or not frame:IsShown() then
        return
    end

    local plan = ns.GetPlan()
    local count = plan and #plan.rows or 0
    for index = count + 1, #rows do
        rows[index]:Hide()
    end

    if not plan then
        frame.summary:SetText("No build is set up for this class yet.")
        frame.progress:SetText("")
        frame.nextLine:SetText("")
        frame.notice:SetText("")
        return
    end

    frame.summary:SetText(plan.build.name)
    frame.progress:SetText(("Level %d. %d of %d learned, %d unspent. Automatic spending: %s."):format(
        plan.level, plan.learned, count, plan.unspent or 0, SpendingState(plan)))
    frame.nextLine:SetText(NextLine(plan))
    frame.notice:SetText(plan.notice or "")

    for index, info in ipairs(plan.rows) do
        UpdateRow(index, info, plan)
    end
end

-- Docked: on the right of the talent window, as tall as it is. Floating: where
-- the player last dragged it.
local function Place()
    frame:ClearAllPoints()
    if docked then
        local height = PlayerSpellsFrame:GetHeight() * PlayerSpellsFrame:GetEffectiveScale() / frame:GetEffectiveScale()
        frame:SetHeight(height)
        frame:SetPoint("TOPLEFT", PlayerSpellsFrame, "TOPRIGHT", 2, 0)
        frame:SetFrameStrata(PlayerSpellsFrame:GetFrameStrata())
        return
    end
    frame:SetHeight(FLOAT_HEIGHT)
    frame:SetFrameStrata("MEDIUM")
    local saved = ns.db.window
    if saved then
        frame:SetPoint(saved.point, UIParent, saved.relativePoint, saved.x, saved.y)
    else
        frame:SetPoint("CENTER")
    end
end

local function CreateWindow()
    frame = CreateFrame("Frame", "LevelTalentsWindow", UIParent, "BasicFrameTemplateWithInset")
    frame:SetWidth(WIDTH)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if not docked then
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        if not docked then
            self:StopMovingOrSizing()
            SavePosition()
        end
    end)
    frame:Hide()

    if frame.TitleText then
        frame.TitleText:SetText("Level Talents")
    end
    if frame.CloseButton then
        frame.CloseButton:HookScript("OnClick", function()
            ns.db.windowShown = false
        end)
    end

    frame.summary = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    frame.summary:SetPoint("TOPLEFT", 14, -32)
    frame.summary:SetPoint("TOPRIGHT", -14, -32)
    frame.summary:SetJustifyH("LEFT")

    frame.progress = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.progress:SetPoint("TOPLEFT", frame.summary, "BOTTOMLEFT", 0, -5)
    frame.progress:SetPoint("TOPRIGHT", frame.summary, "BOTTOMRIGHT", 0, -5)
    frame.progress:SetJustifyH("LEFT")

    frame.nextLine = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.nextLine:SetPoint("TOPLEFT", frame.progress, "BOTTOMLEFT", 0, -4)
    frame.nextLine:SetPoint("TOPRIGHT", frame.progress, "BOTTOMRIGHT", 0, -4)
    frame.nextLine:SetJustifyH("LEFT")

    frame.notice = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    frame.notice:SetPoint("TOPLEFT", frame.nextLine, "BOTTOMLEFT", 0, -4)
    frame.notice:SetPoint("TOPRIGHT", frame.nextLine, "BOTTOMRIGHT", 0, -4)
    frame.notice:SetHeight(24)
    frame.notice:SetJustifyH("LEFT")
    frame.notice:SetJustifyV("TOP")
    frame.notice:SetTextColor(1, 0.55, 0.2)
end

-- Shown while the talent window is open, and otherwise only if the player
-- left it open with /ltal show.
local function UpdateVisibility()
    if not ns.db then
        return
    end
    local talents = TalentsOpen()
    if not talents and not ns.db.windowShown then
        if frame then
            frame:Hide()
        end
        return
    end
    if not frame then
        CreateWindow()
    end
    docked = talents
    Place()
    frame:Show()
    Refresh()
end

-- The talent window is load-on-demand, so it is hooked once it exists.
local function UpdateSoon()
    C_Timer.After(0, UpdateVisibility)
end

local function HookTalentWindow()
    local talents = PlayerSpellsFrame and PlayerSpellsFrame.TalentsFrame
    if hooked or not talents then
        return
    end
    hooked = true
    talents:HookScript("OnShow", UpdateSoon)
    talents:HookScript("OnHide", UpdateSoon)
    UpdateSoon()
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
    if name == TALENT_ADDON then
        self:UnregisterEvent("ADDON_LOADED")
        HookTalentWindow()
    end
end)

function ns.ToggleWindow()
    local floating = frame and frame:IsShown() and not docked
    ns.db.windowShown = not floating
    UpdateVisibility()
end

-- A window left open stays open across logins and reloads.
function ns.RestoreWindow()
    HookTalentWindow()
    UpdateVisibility()
end

function ns.MarkLearned(learnedRows)
    for _, index in ipairs(learnedRows) do
        justLearned[index] = true
    end
end

-- Several events can arrive together, so they share one update.
function ns.RefreshWindow()
    if refreshPending or not frame or not frame:IsShown() then
        return
    end
    refreshPending = true
    C_Timer.After(0.1, function()
        refreshPending = false
        Refresh()
    end)
end
