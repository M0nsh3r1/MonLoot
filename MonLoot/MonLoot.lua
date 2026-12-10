-- Mon Loot by Monsheri (WoW Legion 7.3.5)
-- Loot window for the group: Mythic+ chest, raid / dungeon bosses, optionally open world.
local ADDON = ...
BINDING_HEADER_MONLOOT = "Mon Loot"
BINDING_NAME_MONLOOT_TOGGLE = "Show / hide loot window"
local E = _G.ElvUI and _G.ElvUI[1]
local S = E and E.GetModule and E:GetModule("Skins", true)
local AceConfig = LibStub("AceConfig-3.0")
local AceConfigDialog = LibStub("AceConfigDialog-3.0")
local AceConfigRegistry = LibStub("AceConfigRegistry-3.0")

local DEFAULTS = {
  enabled = true, autoShow = true, hideTimeOn = true, hideTime = 30, fadeOn = true, fadeTime = 5, showBonus = true, hideInCombat = true,
  key = true, raid = true, dungeon = true, world = false,
  minQuality = 3, minIlvl = 0, showSelf = true, onlyUsable = false,
  whisper = true, msg = "Hi! Do you need %item? If not, can I get it?",
  scale = 1, x = 40, y = nil, unlocked = false,
  hideBanner = false, debug = false, maxItems = 100,
  legSelf = true, legBorder = true, legOther = true,
}
local PRESETS = {
  "Hi! Do you need %item? If not, can I get it?",
  "Hi! Can you trade me %item if you don't need it?",
  "May I have %item if you're not using it?",
}

local db
local f, hdr, scroll, content          -- window parts
local runs = {}                        -- newest first: {title=, t=, entries={}}
local rows = {}
local lastKey, lastBoss, recent = nil, nil, {}
local pendingShow = false
local FONT = STANDARD_TEXT_FONT

local function dprint(...)
  if db and db.debug then print("|cff66ccffMonLoot:|r", ...) end
end

---------------------------------------------------------------- styling (ElvUI if present, Blizzard otherwise)
local BACKDROP = {bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                  tile = true, tileSize = 16, edgeSize = 12, insets = {left = 3, right = 3, top = 3, bottom = 3}}
local function skinFrame(fr)
  if E and fr.SetTemplate then fr:SetTemplate("Transparent")
  else fr:SetBackdrop(BACKDROP); fr:SetBackdropColor(0, 0, 0, 0.85) end
end
local function skinButton(b) if S and S.HandleButton then S:HandleButton(b) end end
local function font()
  if E and E.media and E.media.normFont then return E.media.normFont end
  return FONT
end

---------------------------------------------------------------- item helpers
local ARMOR_BY_CLASS = {
  MAGE = 1, PRIEST = 1, WARLOCK = 1, DRUID = 2, ROGUE = 2, MONK = 2, DEMONHUNTER = 2,
  HUNTER = 3, SHAMAN = 3, WARRIOR = 4, PALADIN = 4, DEATHKNIGHT = 4,
}
local LOC_SLOTS = {
  INVTYPE_HEAD = {1}, INVTYPE_NECK = {2}, INVTYPE_SHOULDER = {3}, INVTYPE_CHEST = {5}, INVTYPE_ROBE = {5},
  INVTYPE_WAIST = {6}, INVTYPE_LEGS = {7}, INVTYPE_FEET = {8}, INVTYPE_WRIST = {9}, INVTYPE_HAND = {10},
  INVTYPE_FINGER = {11, 12}, INVTYPE_TRINKET = {13, 14}, INVTYPE_CLOAK = {15},
}
local SECONDARY = {
  {"ITEM_MOD_CRIT_RATING_SHORT", "Crit"}, {"ITEM_MOD_HASTE_RATING_SHORT", "Haste"},
  {"ITEM_MOD_MASTERY_RATING_SHORT", "Mastery"}, {"ITEM_MOD_VERSATILITY", "Vers"},
}
local TERTIARY = {
  {"ITEM_MOD_CR_LIFESTEAL_SHORT", "Leech", "ff4040"}, {"ITEM_MOD_CR_AVOIDANCE_SHORT", "Avoidance", "ffd100"},
  {"ITEM_MOD_CR_SPEED_SHORT", "Speed", "40ff40"}, {"ITEM_MOD_CR_STURDINESS_SHORT", "Indestructible", "c0c0c0"},
}
local COLOR_QUALITY = {["9d9d9d"] = 0, ["ffffff"] = 1, ["1eff00"] = 2, ["0070dd"] = 3, ["a335ee"] = 4, ["ff8000"] = 5, ["e6cc80"] = 6}

local function linkQuality(link)
  local c = link:match("|cff(%x%x%x%x%x%x)")
  return c and COLOR_QUALITY[c:lower()] or 1
end

local function itemIlvl(link)
  local ilvl = GetDetailedItemLevelInfo and GetDetailedItemLevelInfo(link)
  if not ilvl then ilvl = select(4, GetItemInfo(link)) end
  return ilvl
end

local function equippedIlvl(slots)
  local low
  for _, slot in ipairs(slots) do
    local l = GetInventoryItemLink("player", slot)
    local v = l and itemIlvl(l) or 0
    if not low or v < low then low = v end
  end
  return low or 0
end

-- class restriction ("Classes: ...") from the tooltip; nil = tooltip not loaded yet
local scanTip
local function foreignClass(e)
  if e.foreign ~= nil then return e.foreign end
  if not scanTip then scanTip = CreateFrame("GameTooltip", "MonLootScanTip", UIParent, "GameTooltipTemplate") end
  scanTip:SetOwner(UIParent, "ANCHOR_NONE"); scanTip:ClearLines(); scanTip:SetHyperlink(e.link)
  local n = scanTip:NumLines()
  if n < 2 then return nil end
  local fmt = ITEM_CLASSES_ALLOWED or "Classes: %s"
  local p = (fmt:gsub("([%(%)%.%[%]%+%-%*%?%^%$])", "%%%1")):gsub("%%s", "(.+)")
  local myClass = UnitClass("player")
  for i = 2, n do
    local fs = _G["MonLootScanTipTextLeft" .. i]
    local text = fs and fs:GetText()
    local m = text and text:match(p)
    if m then
      e.foreign = not m:find(myClass, 1, true)
      return e.foreign
    end
  end
  e.foreign = false
  return false
end

-- everything needed to draw one entry; works even if the item is not cached yet
local function describe(e)
  local _, _, _, loc, icon, classID, subID = GetItemInfoInstant(e.link)
  local name, _, _, _, _, _, _, _, _, icon2 = GetItemInfo(e.link)
  local d = {}
  d.cached = name ~= nil
  d.name = name or e.link:match("|h%[(.-)%]|h") or "?"
  d.icon = icon2 or icon or "Interface\\Icons\\INV_Misc_QuestionMark"
  d.quality = e.q or linkQuality(e.link)
  d.loc = loc or ""
  d.ilvl = e.ilvl or itemIlvl(e.link)
  d.usable = true
  if classID == 4 and subID and subID >= 1 and subID <= 4 and loc ~= "INVTYPE_CLOAK" then
    local _, cls = UnitClass("player")
    d.usable = (ARMOR_BY_CLASS[cls] == subID)
  end
  local stats = e.stats or GetItemStats(e.link) or {}
  local sec, ter = {}, {}
  if d.loc ~= "INVTYPE_TRINKET" then
    for _, s in ipairs(SECONDARY) do if stats[s[1]] then sec[#sec + 1] = s[2] end end
    for _, s in ipairs(TERTIARY) do if stats[s[1]] then ter[#ter + 1] = "|cff" .. s[3] .. s[2] .. "|r" end end
    local sockets = 0
    for k, v in pairs(stats) do if type(k) == "string" and k:find("^EMPTY_SOCKET") then sockets = sockets + v end end
    if sockets > 0 then ter[#ter + 1] = "|cff00ccffSocket" .. (sockets > 1 and (" x" .. sockets) or "") .. "|r" end
  end
  d.sec, d.ter = table.concat(sec, " / "), table.concat(ter, "  ")
  local slots = LOC_SLOTS[d.loc]
  if slots and d.usable and d.ilvl then
    local diff = d.ilvl - equippedIlvl(slots)
    if diff > 0 then d.upgrade = diff end
  end
  d.complete = d.cached and d.ilvl ~= nil
  return d
end

---------------------------------------------------------------- window
local ROWH, HEADH, WIDTH, HEAD, MAXROWS = 44, 30, 360, 30, 8
local MAXH = HEAD + MAXROWS * ROWH + 10
local ROWW = WIDTH - 36

local function savePos()
  local s = f:GetScale()
  db.x = math.floor((f:GetLeft() or 0) * s + 0.5)
  db.y = math.floor((f:GetTop() or 0) * s + 0.5)
  AceConfigRegistry:NotifyChange("MonLoot")
end
local function applyPos()
  f:SetScale(db.scale)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", db.x / db.scale, db.y / db.scale)
end

local function makeRow(i)
  local r = CreateFrame("Frame", nil, content)
  r:SetSize(ROWW, ROWH)
  r.hl = r:CreateTexture(nil, "BACKGROUND"); r.hl:SetAllPoints(); r.hl:Hide()
  r.legbg = r:CreateTexture(nil, "BACKGROUND", nil, 1); r.legbg:SetAllPoints(); r.legbg:SetBlendMode("ADD"); r.legbg:SetAlpha(0.45); r.legbg:Hide()
  r.flash = r:CreateTexture(nil, "OVERLAY"); r.flash:SetAllPoints(); r.flash:SetColorTexture(1, 0.55, 0, 1); r.flash:SetAlpha(0)
  r.flashAnim = r.flash:CreateAnimationGroup()
  r.flashAnim:SetLooping("REPEAT")
  local a1 = r.flashAnim:CreateAnimation("Alpha"); a1:SetFromAlpha(0); a1:SetToAlpha(0.6); a1:SetDuration(0.3); a1:SetOrder(1)
  local a2 = r.flashAnim:CreateAnimation("Alpha"); a2:SetFromAlpha(0.6); a2:SetToAlpha(0); a2:SetDuration(0.5); a2:SetOrder(2)
  r.head = r:CreateFontString(nil, "OVERLAY"); r.head:SetFont(font(), 13, "OUTLINE")
  r.head:SetPoint("LEFT", r, "LEFT", 2, -6); r.head:SetJustifyH("LEFT")
  r.line = r:CreateTexture(nil, "ARTWORK"); r.line:SetColorTexture(1, 1, 1, 0.25)
  r.line:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 12); r.line:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 12); r.line:SetHeight(1)
  local ib = CreateFrame("Button", nil, r)
  ib:SetSize(34, 34); ib:SetPoint("LEFT", r, "LEFT", 2, 0)
  ib.tex = ib:CreateTexture(nil, "ARTWORK"); ib.tex:SetAllPoints(); ib.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  ib.bd = ib:CreateTexture(nil, "BACKGROUND"); ib.bd:SetPoint("TOPLEFT", -1, 1); ib.bd:SetPoint("BOTTOMRIGHT", 1, -1)
  ib.atl = ib:CreateTexture(nil, "OVERLAY"); ib.atl:SetPoint("TOPLEFT", -7, 7); ib.atl:SetPoint("BOTTOMRIGHT", 7, -7); ib.atl:Hide()
  ib:SetScript("OnEnter", function(self)
    if r.entry then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(r.entry.link); GameTooltip:Show() end
  end)
  ib:SetScript("OnLeave", function() GameTooltip:Hide() end)
  ib:SetScript("OnClick", function()
    if r.entry and IsModifiedClick("CHATLINK") then ChatEdit_InsertLink(r.entry.link) end
  end)
  r.icon = ib
  r.name = r:CreateFontString(nil, "OVERLAY"); r.name:SetFont(font(), 12, "OUTLINE"); r.name:SetJustifyH("LEFT")
  r.name:SetPoint("TOPLEFT", ib, "TOPRIGHT", 6, 1); r.name:SetWidth(ROWW - 150); r.name:SetWordWrap(false)
  r.ilvl = r:CreateFontString(nil, "OVERLAY"); r.ilvl:SetFont(font(), 12, "OUTLINE"); r.ilvl:SetJustifyH("RIGHT")
  r.ilvl:SetPoint("TOPRIGHT", r, "TOPRIGHT", -34, -2)
  r.sec = r:CreateFontString(nil, "OVERLAY"); r.sec:SetFont(font(), 10, "OUTLINE"); r.sec:SetJustifyH("LEFT")
  r.sec:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -1); r.sec:SetTextColor(0.85, 0.85, 0.85)
  r.ter = r:CreateFontString(nil, "OVERLAY"); r.ter:SetFont(font(), 10, "OUTLINE"); r.ter:SetJustifyH("LEFT")
  r.ter:SetPoint("TOPLEFT", r.sec, "BOTTOMLEFT", 0, -1)
  r.who = r:CreateFontString(nil, "OVERLAY"); r.who:SetFont(font(), 11, "OUTLINE"); r.who:SetJustifyH("RIGHT")
  r.who:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -34, 1)
  -- bonus roll loot: silver border, soft silver flash, coin instead of the W button, "not tradeable" note
  r.bb = CreateFrame("Frame", nil, r)
  r.bb:SetAllPoints(); r.bb:SetBackdrop({edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1})
  r.bb:SetBackdropBorderColor(0.78, 0.82, 0.9, 0.85); r.bb:Hide()
  r.sflash = r:CreateTexture(nil, "OVERLAY"); r.sflash:SetAllPoints(); r.sflash:SetColorTexture(0.8, 0.85, 1, 1); r.sflash:SetAlpha(0)
  r.sflashAnim = r.sflash:CreateAnimationGroup()
  local s1 = r.sflashAnim:CreateAnimation("Alpha"); s1:SetFromAlpha(0); s1:SetToAlpha(0.45); s1:SetDuration(0.25); s1:SetOrder(1)
  local s2 = r.sflashAnim:CreateAnimation("Alpha"); s2:SetFromAlpha(0.45); s2:SetToAlpha(0); s2:SetDuration(0.7); s2:SetOrder(2)
  r.nt = r:CreateFontString(nil, "OVERLAY"); r.nt:SetFont(font(), 9, "OUTLINE")
  r.nt:SetPoint("BOTTOM", r, "BOTTOM", 20, 2); r.nt:SetTextColor(0.7, 0.7, 0.7, 0.8); r.nt:SetText("Not tradeable"); r.nt:Hide()
  local coin = CreateFrame("Button", nil, r)
  coin:SetSize(22, 22); coin:SetPoint("RIGHT", r, "RIGHT", -4, 0)
  coin.tex = coin:CreateTexture(nil, "ARTWORK"); coin.tex:SetAllPoints()
  coin.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  coin:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetText("Bonus roll loot", 1, 0.82, 0)
    GameTooltip:AddLine("Seal of Broken Fate", 0.8, 0.85, 1)
    GameTooltip:AddLine("Can't be traded to other players.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  coin:SetScript("OnLeave", function() GameTooltip:Hide() end)
  coin:Hide(); r.coin = coin
  local w = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
  w:SetSize(26, 22); w:SetPoint("RIGHT", r, "RIGHT", -2, 0); w:SetText("W")
  skinButton(w)
  w:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetText("Whisper")
    if r.entry then GameTooltip:AddLine((db.msg:gsub("%%item", function() return r.entry.link end)), 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  w:SetScript("OnLeave", function() GameTooltip:Hide() end)
  w:SetScript("OnClick", function()
    local e = r.entry
    if not e then return end
    local text = db.msg:gsub("%%item", function() return e.link end):gsub("%%name", function() return e.looter end)
    SendChatMessage(text, "WHISPER", nil, e.looter)
  end)
  r.w = w
  r:Hide()
  return r
end

local function updateMore()
  if not scroll then return end
  local range, cur = scroll:GetVerticalScrollRange() or 0, scroll:GetVerticalScroll() or 0
  f.more:SetShown(range > 1 and cur < range - 1)
end

local retry = 0
local render
local function renderInner()
  local list = {}
  for _, run in ipairs(runs) do
    local vis = {}
    for _, e in ipairs(run.entries) do
      local q = e.q or linkQuality(e.link)
      local hide = (q == 5 and not db.legOther and foreignClass(e) == true) or (e.bonus and not db.showBonus)
      if not hide then vis[#vis + 1] = e end
    end
    if #vis > 0 then
      list[#list + 1] = {header = run.title}
      for _, e in ipairs(vis) do list[#list + 1] = {entry = e} end
    end
  end
  local incomplete = false
  local now = GetTime()
  local y = 0
  for i = 1, #list do
    local r = rows[i]
    if not r then r = makeRow(i); rows[i] = r end
    local it = list[i]
    r.entry = nil
    r.flashAnim:Stop(); r.flash:SetAlpha(0)
    r.legbg:Hide(); r.icon.atl:Hide()
    r.bb:Hide(); r.nt:Hide(); r.coin:Hide(); r.sflashAnim:Stop(); r.sflash:SetAlpha(0)
    r:SetAlpha(1); r.icon.tex:SetDesaturated(false)
    if it.header then
      r:SetHeight(ROWH - 14)
      r.icon:Hide(); r.name:SetText(""); r.ilvl:SetText(""); r.sec:SetText(""); r.ter:SetText(""); r.who:SetText("")
      r.w:Hide(); r.hl:Hide(); r.head:SetText(it.header); r.head:Show(); r.line:Show()
    else
      local e = it.entry
      r:SetHeight(ROWH)
      r.head:Hide(); r.line:Hide(); r.icon:Show()
      local d = describe(e)
      if not d.complete then incomplete = true end
      r.entry = e
      local c = ITEM_QUALITY_COLORS[d.quality] or ITEM_QUALITY_COLORS[1]
      r.icon.tex:SetTexture(d.icon); r.icon.bd:SetColorTexture(c.r, c.g, c.b, 1)
      r.name:SetText(d.name); r.name:SetTextColor(c.r, c.g, c.b)
      local up = d.upgrade and ("  |cff00ff00+" .. d.upgrade .. "|r") or ""
      r.ilvl:SetText((d.ilvl and d.ilvl > 0 and ("|cffffffff" .. d.ilvl .. "|r") or "") .. up)
      r.sec:SetText(d.sec); r.ter:SetText(d.ter)
      local leg = d.quality == 5
      if leg then
        r.hl:SetColorTexture(1, 0.5, 0, e.mine and 0.35 or 0.18); r.hl:Show()
        if db.legBorder and GetAtlasInfo then
          if GetAtlasInfo("loottoast-itemborder-orange") then r.icon.atl:SetAtlas("loottoast-itemborder-orange"); r.icon.atl:Show() end
          if e.mine and GetAtlasInfo("LegendaryToast-background") then r.legbg:SetAtlas("LegendaryToast-background"); r.legbg:Show() end
        end
        if e.flashPending then e.flashPending = false; e.flashUntil = now + 2.5 end
        if e.flashUntil and now < e.flashUntil then r.flashAnim:Play() end
      elseif d.upgrade then r.hl:SetColorTexture(0, 1, 0, 0.12); r.hl:Show()
      else r.hl:Hide() end
      local cc = e.class and RAID_CLASS_COLORS[e.class]
      local who = cc and string.format("|cff%02x%02x%02x%s|r", math.floor(cc.r * 255), math.floor(cc.g * 255), math.floor(cc.b * 255), e.looter) or e.looter
      r.who:SetText(who .. (e.bonus and "  |cffc8d2f0Bonus|r" or ""))
      if e.bonus then
        r.w:Hide()
        local tex = GetCurrencyInfo and select(3, GetCurrencyInfo(1273))
        r.coin.tex:SetTexture(tex or "Interface\\Icons\\INV_Misc_Coin_01"); r.coin:Show()
        if e.mine then
          r.bb:Show()
          if e.bflash then e.bflash = false; e.bflashUntil = now + 1.2 end
          if e.bflashUntil and now < e.bflashUntil then r.sflashAnim:Play() end
        else
          r:SetAlpha(0.6); r.icon.tex:SetDesaturated(true); r.icon.bd:SetColorTexture(0.5, 0.5, 0.5, 1)
          r.name:SetTextColor(0.65, 0.65, 0.65); r.nt:Show()
        end
      elseif db.whisper and not e.mine and not leg then r.w:Show() else r.w:Hide() end
    end
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
    y = y + r:GetHeight()
    r:Show()
  end
  for i = #list + 1, #rows do rows[i]:Hide() end
  content:SetHeight(math.max(1, y))
  f:SetSize(WIDTH, math.min(MAXH, math.max(HEAD + 34, HEAD + y + 10)))
  scroll:UpdateScrollChildRect()
  f.empty:SetShown(#list == 0)
  updateMore()
  if incomplete and retry < 8 then
    retry = retry + 1
    C_Timer.After(0.5, render)
  elseif not incomplete then
    retry = 0
  end
end

local lastErr
function render()
  local ok, err = pcall(renderInner)
  if not ok and err ~= lastErr then
    lastErr = err
    print("|cffff4040MonLoot render error:|r", err)
  end
end

local function showWindow()
  if not db.enabled then return end
  if InCombatLockdown() and db.hideInCombat then pendingShow = true; return end
  f.lastActivity = GetTime()
  f:Show()
end

local panelFrame
local function openOptions()
  if not panelFrame then return end
  InterfaceOptionsFrame_OpenToCategory(panelFrame); InterfaceOptionsFrame_OpenToCategory(panelFrame)
end

local function headButton(text, tip, onclick, anchor)
  local b = CreateFrame("Button", nil, hdr, "UIPanelButtonTemplate")
  b:SetSize(22, 18); b:SetText(text); skinButton(b)
  if anchor then b:SetPoint("RIGHT", anchor, "LEFT", -3, 0) else b:SetPoint("RIGHT", hdr, "RIGHT", -6, 0) end
  b:SetScript("OnClick", onclick)
  b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(tip); GameTooltip:Show() end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

local addTest, addTestBonus

local function buildWindow()
  f = CreateFrame("Frame", "MonLootFrame", UIParent)
  f:SetSize(WIDTH, HEAD + 34); f:SetFrameStrata("MEDIUM"); f:SetClampedToScreen(true)
  f:SetMovable(true); f:EnableMouse(true)
  skinFrame(f)
  f:Hide()
  -- fixed header: logo + title on the left, buttons on the right (always at the top, whatever the window height)
  hdr = CreateFrame("Frame", nil, f)
  hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0); hdr:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0); hdr:SetHeight(HEAD)
  local bag = hdr:CreateTexture(nil, "ARTWORK"); bag:SetSize(24, 24); bag:SetPoint("LEFT", hdr, "LEFT", 6, 0)
  if GetAtlasInfo and GetAtlasInfo("LootBanner-LootBagCircle") then bag:SetAtlas("LootBanner-LootBagCircle")
  else bag:SetTexture("Interface\\Icons\\INV_Misc_Bag_10") end
  hdr.title = hdr:CreateFontString(nil, "OVERLAY"); hdr.title:SetFont(font(), 13, "OUTLINE")
  hdr.title:SetPoint("LEFT", bag, "RIGHT", 6, 0); hdr.title:SetText("Loot")
  local close = headButton("X", "Hide", function() f:Hide() end)
  local clear = headButton("C", "Clear list", function() wipe(runs); render() end, close)
  local cfg = headButton("S", "Settings", openOptions, clear)
  local jrn = headButton("J", "Encounter Journal: current dungeon / last boss loot", function() MonLoot_OpenJournal() end, cfg)
  local test = headButton("T", "Test: add sample loot (Shift: own legendary, Ctrl: bonus loot)", function()
    if IsControlKeyDown() then addTestBonus() else addTest(IsShiftKeyDown()) end
  end, jrn)
  local plus = headButton("+", "Scale up", function() db.scale = math.min(2, math.floor((db.scale + 0.1) * 100 + 0.5) / 100); applyPos(); AceConfigRegistry:NotifyChange("MonLoot") end, test)
  headButton("-", "Scale down", function() db.scale = math.max(0.5, math.floor((db.scale - 0.1) * 100 + 0.5) / 100); applyPos(); AceConfigRegistry:NotifyChange("MonLoot") end, plus)

  scroll = CreateFrame("ScrollFrame", "MonLootScroll", f, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -HEAD)
  scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -26, 6)
  content = CreateFrame("Frame", nil, scroll); content:SetSize(ROWW, 10)
  scroll:SetScrollChild(content)
  if S and S.HandleScrollBar and _G.MonLootScrollScrollBar then S:HandleScrollBar(_G.MonLootScrollScrollBar) end
  scroll:HookScript("OnVerticalScroll", updateMore)
  scroll:HookScript("OnScrollRangeChanged", updateMore)

  f.empty = f:CreateFontString(nil, "OVERLAY"); f.empty:SetFont(font(), 11, "OUTLINE")
  f.empty:SetPoint("TOP", f, "TOP", 0, -HEAD - 2); f.empty:SetText("|cff888888No loot yet|r")
  f.more = f:CreateTexture(nil, "OVERLAY"); f.more:SetSize(20, 20); f.more:SetPoint("BOTTOM", f, "BOTTOM", -10, 4)
  f.more:SetTexture("Interface\\Buttons\\Arrow-Down-Up"); f.more:SetAlpha(0.9); f.more:Hide()
  f.anchorTex = f:CreateTexture(nil, "OVERLAY"); f.anchorTex:SetAllPoints(); f.anchorTex:SetColorTexture(0, 1, 0, 0.12); f.anchorTex:Hide()

  f:SetScript("OnMouseDown", function(self, btn)
    if (db.unlocked and btn == "LeftButton") or (btn == "RightButton" and IsControlKeyDown()) then self:StartMoving(); self.moving = true end
  end)
  f:SetScript("OnMouseUp", function(self)
    if self.moving then self:StopMovingOrSizing(); self.moving = false; savePos() end
  end)
  f:SetScript("OnUpdate", function(self)
    local now = GetTime()
    if self:IsMouseOver() or self.moving or db.unlocked or not db.hideTimeOn then
      self.lastActivity = (self:IsMouseOver() or self.moving or db.unlocked) and now or (self.lastActivity or now)
      if self:GetAlpha() < 1 then self:SetAlpha(1) end
      return
    end
    local idle = now - (self.lastActivity or now)
    if idle > db.hideTime then
      if db.fadeOn then
        local pr = (idle - db.hideTime) / db.fadeTime
        if pr >= 1 then self:Hide(); self:SetAlpha(1) else self:SetAlpha(1 - pr) end
      else self:Hide() end
    elseif self:GetAlpha() < 1 then self:SetAlpha(1) end
  end)
  f:SetScript("OnShow", function(self) self:SetAlpha(1); self.anchorTex:SetShown(db.unlocked) end)
end

---------------------------------------------------------------- loot capture
local function patternFrom(fmt)
  if not fmt then return nil end
  local p = fmt:gsub("([%(%)%.%[%]%+%-%*%?%^%$])", "%%%1")
  p = p:gsub("%%%d%$s", "(.+)"):gsub("%%%d%$d", "(%%d+)")
  p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
  return "^" .. p .. "$"
end
local PATTERNS = {}
local function buildPatterns()
  local list = {
    {"LOOT_ITEM_SELF_MULTIPLE", false}, {"LOOT_ITEM_PUSHED_SELF_MULTIPLE", false},
    {"LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE", false, true}, {"LOOT_ITEM_BONUS_ROLL_SELF", false, true},
    {"LOOT_ITEM_BONUS_ROLL_MULTIPLE", true, true}, {"LOOT_ITEM_BONUS_ROLL", true, true},
    {"LOOT_ITEM_SELF", false}, {"LOOT_ITEM_PUSHED_SELF", false},
    {"LOOT_ITEM_MULTIPLE", true}, {"LOOT_ITEM_PUSHED_MULTIPLE", true},
    {"LOOT_ITEM", true}, {"LOOT_ITEM_PUSHED", true},
  }
  for _, v in ipairs(list) do
    local p = patternFrom(_G[v[1]])
    if p then PATTERNS[#PATTERNS + 1] = {p, v[2], v[3]} end
  end
end

local function contextTitle()
  local name, itype, diff = GetInstanceInfo()
  local now = GetTime()
  local boss = lastBoss and now - lastBoss.t < 180 and lastBoss.name
  if diff == 8 then
    if lastKey and now - lastKey.t < 1800 then return "key", lastKey.title end
    local mapID = C_ChallengeMode.GetActiveChallengeMapID()
    local level = C_ChallengeMode.GetActiveKeystoneInfo()
    local mname = mapID and C_ChallengeMode.GetMapUIInfo(mapID) or name
    return "key", (mname or name) .. (level and level > 0 and (" +" .. level) or "")
  elseif itype == "raid" then return "raid", boss or name
  elseif itype == "party" then return "dungeon", boss or name end
  return "world", GetRealZoneText() or "World"
end

function MonLoot_Trim()
  local total = 0
  for i = #runs, 1, -1 do total = total + #runs[i].entries end
  while total > db.maxItems and #runs > 0 do
    local last = runs[#runs]
    table.remove(last.entries)
    total = total - 1
    if #last.entries == 0 then table.remove(runs) end
  end
end

local recentE = {}
local function addEntry(link, looter, class, fixed, bonus)
  if not db.enabled then return end
  local mode, title = contextTitle()
  if fixed then mode, title = "key", fixed.title end
  local q = linkQuality(link)
  local mine = looter == UnitName("player")
  local e = {link = link, looter = looter, class = class, mine = mine, q = q, bonus = bonus, ilvl = fixed and fixed.ilvl, stats = fixed and fixed.stats}
  if not fixed then
    -- equipment only, decided at once (no item cache needed)
    local _, _, _, loc, _, classID, subID = GetItemInfoInstant(link)
    if not loc or loc == "" or not (classID == 2 or classID == 4) then dprint("skip, not gear:", link); return end
    if not db[mode] then dprint("skip, mode off:", mode, link); return end
    if mine and not db.showSelf then dprint("skip, own loot hidden:", link); return end
    if q < db.minQuality then dprint("skip, quality", q, "<", db.minQuality, link); return end
    local key = link .. looter
    if recent[key] and GetTime() - recent[key] < 5 then   -- reported twice (chat + encounter event)
      dprint("skip, duplicate:", link, looter)
      local old = recentE[key]
      if bonus and old and not old.bonus then old.bonus = true; if old.mine then old.bflash = true end; render() end   -- the second report knows it is bonus loot
      return
    end
    recent[key] = GetTime(); recentE[key] = e
    local ilvl = itemIlvl(link)
    if ilvl and ilvl < db.minIlvl then dprint("skip, ilvl", ilvl, "<", db.minIlvl, link); return end
    if db.onlyUsable and classID == 4 and subID and subID >= 1 and subID <= 4 and loc ~= "INVTYPE_CLOAK" then
      local _, cls = UnitClass("player")
      if ARMOR_BY_CLASS[cls] ~= subID then dprint("skip, armor type I can't wear:", link); return end
    end
  end
  if not class then local _, c = UnitClass(mine and "player" or looter); e.class = c end
  if mine and bonus then e.bflash = true end
  if mine and q == 5 and db.legSelf then
    e.flashPending = true
    if SOUNDKIT and SOUNDKIT.UI_LEGENDARY_LOOT_TOAST then PlaySound(SOUNDKIT.UI_LEGENDARY_LOOT_TOAST) end
  end
  local run = runs[1]
  if not run or run.title ~= title or GetTime() - run.t > 900 then
    run = {title = title, t = GetTime(), entries = {}}
    table.insert(runs, 1, run)
  end
  run.t = GetTime()
  table.insert(run.entries, 1, e)
  MonLoot_Trim()
  if f:IsShown() then f.lastActivity = GetTime(); f:SetAlpha(1) end
  dprint("added:", link, looter, mode, title)
  retry = 0
  render()
  if db.autoShow then showWindow() end
end

---------------------------------------------------------------- test data (made-up names only)
local TEST_NAMES = {
  "Monsheri", "Sheridan", "Monshella", "Monshari", "Shariden", "Sherimon", "Monsherin", "Sharimon", "Mensheri", "Monsherra",
  "Sheridona", "Monshiri", "Shermonia", "Donsheri", "Monsheryl", "Shirimon", "Monsharu", "Sheriden", "Nomsheri", "Monshera",
  "Rishemon", "Monsherio", "Sharidon", "Monsheli", "Mersheni", "Shonmeri", "Monsherik", "Sheramon", "Orimshen", "Monshevi",
}
local TEST_CLASSES = {"MONK", "WARRIOR", "MAGE", "DRUID", "PRIEST", "ROGUE", "HUNTER", "PALADIN", "SHAMAN", "WARLOCK", "DEATHKNIGHT", "DEMONHUNTER"}
local TEST_ITEMS = {   -- real Legion items; name is hard-coded so the test works even if the item is not cached yet
  {137353, "Charskin Legguards", "a335ee"}, {137332, "Mantle of the Dark Sea", "a335ee"}, {134154, "Steelgazer Hide Mantle", "0070dd"},
  {134171, "Roggthread Cord", "0070dd"}, {134390, "Mardum Chain Vest", "0070dd"}, {134530, "Loop of Vitriolic Intent", "a335ee"},
  {134524, "Band of the Wyrm Matron", "a335ee"}, {141689, "Jewel of Victory", "a335ee"}, {134199, "Biornskin Belt", "0070dd"},
  {137327, "Relinquishing Grip of Helheim", "a335ee"},
}
local LEGENDARY = {133974, "Lana'thel's Lament", "ff8000"}
local ALL_STATS = {"ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_HASTE_RATING_SHORT", "ITEM_MOD_MASTERY_RATING_SHORT", "ITEM_MOD_VERSATILITY"}
local ALL_TER = {"ITEM_MOD_CR_LIFESTEAL_SHORT", "ITEM_MOD_CR_AVOIDANCE_SHORT", "ITEM_MOD_CR_SPEED_SHORT", "ITEM_MOD_CR_STURDINESS_SHORT"}
local function testLink(it) return "|cff" .. it[3] .. "|Hitem:" .. it[1] .. "::::::::110:::::::|h[" .. it[2] .. "]|h|r" end

function addTest(ownLegendary)
  local title = "Court of Stars +25  |cff00ff00timed (+2)|r"
  local me = UnitName("player")
  local function randomStats()
    local st = {}
    for _ = 1, 2 do st[ALL_STATS[math.random(4)]] = 1 end
    if math.random(2) == 1 then st[ALL_TER[math.random(4)]] = 1 end
    if math.random(3) == 1 then st.EMPTY_SOCKET_PRISMATIC = 1 end
    return st
  end
  if ownLegendary then
    local _, cls = UnitClass("player")
    addEntry(testLink(LEGENDARY), me, cls, {title = title, ilvl = 910, stats = {}})
  else
    local used = {}
    for _ = 1, 6 do
      local name
      repeat name = TEST_NAMES[math.random(#TEST_NAMES)] until not used[name]
      used[name] = true
      local isMe = (_ == 1)
      local it = TEST_ITEMS[math.random(#TEST_ITEMS)]
      addEntry(testLink(it), isMe and me or name, TEST_CLASSES[math.random(#TEST_CLASSES)], {title = title, ilvl = 830 + math.random(0, 12) * 5, stats = randomStats()})
    end
    addEntry(testLink(LEGENDARY), TEST_NAMES[math.random(#TEST_NAMES)], "DEATHKNIGHT", {title = title, ilvl = 910, stats = {}})
  end
  showWindow(); f.lastActivity = GetTime()
end

function addTestBonus()
  local title = "Court of Stars +25  |cff00ff00timed (+2)|r"
  local me = UnitName("player")
  local _, cls = UnitClass("player")
  addEntry(testLink(TEST_ITEMS[8]), me, cls, {title = title, ilvl = 850, stats = {ITEM_MOD_CRIT_RATING_SHORT = 1, ITEM_MOD_HASTE_RATING_SHORT = 1}}, true)
  addEntry(testLink(TEST_ITEMS[1]), TEST_NAMES[math.random(#TEST_NAMES)], "ROGUE", {title = title, ilvl = 845, stats = {ITEM_MOD_MASTERY_RATING_SHORT = 1, ITEM_MOD_VERSATILITY = 1, EMPTY_SOCKET_PRISMATIC = 1}}, true)
  showWindow(); f.lastActivity = GetTime()
end

function MonLoot_TestGold()
  if MoneyWonAlertSystem and MoneyWonAlertSystem.AddAlert then
    MoneyWonAlertSystem:AddAlert(1234567)
    print("|cff66ccffMonLoot:|r gold toast requested (123g 45s 67c). Hide option is " .. (db.hideBanner and "|cff00ff00ON|r: nothing should appear." or "|cffff4040OFF|r: the Blizzard toast should appear."))
  else print("|cff66ccffMonLoot:|r MoneyWonAlertSystem not found.") end
end

---------------------------------------------------------------- Encounter Journal
local ejBoss
function MonLoot_OpenJournal()
  if InCombatLockdown() then print("|cff66ccffMonLoot:|r Journal can't be opened in combat."); return end
  if not EncounterJournal_OpenJournal then LoadAddOn("Blizzard_EncounterJournal") end
  if not EncounterJournal_OpenJournal then print("|cff66ccffMonLoot:|r Encounter Journal not available."); return end
  local inst = EJ_GetCurrentInstance and EJ_GetCurrentInstance() or 0
  if (not inst or inst == 0) and ejBoss and ejBoss.inst and ejBoss.inst > 0 then inst = ejBoss.inst end
  if not inst or inst == 0 then pcall(EncounterJournal_OpenJournal); return end
  local _, _, diff = GetInstanceInfo()
  local encID
  EJ_SelectInstance(inst)
  if ejBoss and ejBoss.name and ejBoss.inst == inst then
    for i = 1, 40 do
      local n, _, id = EJ_GetEncounterInfoByIndex(i)
      if not n then break end
      if n == ejBoss.name or n:find(ejBoss.name, 1, true) or ejBoss.name:find(n, 1, true) then encID = id; break end
    end
  end
  local ejd = (diff == 8) and 23 or diff
  if ejd and EJ_IsValidInstanceDifficulty and not EJ_IsValidInstanceDifficulty(ejd) then ejd = nil end
  local ok, err = pcall(EncounterJournal_OpenJournal, ejd, inst, encID)
  if not ok then dprint("journal error:", err) end
  if ok and encID then pcall(function() EncounterJournal.encounter.info.lootTab:Click() end) end
end

---------------------------------------------------------------- options (AceConfig)
local function buildOptions()
  local sw, sh = math.floor(UIParent:GetWidth()), math.floor(UIParent:GetHeight())
  local function tog(key, name, desc, order, after)
    return {type = "toggle", name = name, desc = desc, order = order, width = (#name > 22) and "full" or nil,
            get = function() return db[key] end,
            set = function(_, v) db[key] = v; if after then after() end end}
  end
  local function rng(key, name, desc, order, min, max, step, after)
    return {type = "range", name = name, desc = desc, order = order, min = min, max = max, step = step, width = "double",
            get = function() return db[key] end,
            set = function(_, v) db[key] = v; if after then after() end end}
  end
  local opts = {
    type = "group", name = "Mon Loot  (by Monsheri)", childGroups = "tab",
    args = {
      general = {
        type = "group", name = "General", order = 1,
        args = {
          enabled = tog("enabled", "Enabled", nil, 1),
          autoShow = tog("autoShow", "Show window when loot drops", nil, 2),
          hideInCombat = tog("hideInCombat", "Hide window in combat (shows again after)", nil, 3),
          hideTimeOn = tog("hideTimeOn", "Hide Time", "Hide the window after a while without loot and without the mouse over it.", 4),
          hideTime = {type = "range", name = "Hide after (seconds)", order = 5, min = 5, max = 300, step = 1, width = "double",
                      disabled = function() return not db.hideTimeOn end,
                      get = function() return db.hideTime end, set = function(_, v) db.hideTime = v end},
          fadeOn = {type = "toggle", name = "Fade out", order = 5.2, desc = "Fade the window out smoothly instead of hiding it at once. Moving the mouse over it brings it back and restarts the timer.",
                    disabled = function() return not db.hideTimeOn end,
                    get = function() return db.fadeOn end, set = function(_, v) db.fadeOn = v end},
          fadeTime = {type = "range", name = "Fade time (seconds)", order = 5.4, min = 1, max = 10, step = 0.5, width = "double",
                      disabled = function() return not db.hideTimeOn or not db.fadeOn end,
                      get = function() return db.fadeTime end, set = function(_, v) db.fadeTime = v end},
          hideBanner = tog("hideBanner", "Hide Blizzard loot banner and toasts",
                           "Hides the boss loot banner with the bag, the gold toast ('You won ... gold') and the item toasts ('You received ...'). Gold and items still go to your bags. Chat lines are not touched.", 7, function() MonLoot_ApplyBanner() end),
          bindInfo = {type = "description", order = 7.5, name = "Hotkey: Key Bindings > AddOns > Mon Loot (default Ctrl+Shift+N). Commands: /monloot"},
          debug = tog("debug", "Debug: print loot events to chat", nil, 8),
        },
      },
      filter = {
        type = "group", name = "Loot", order = 2,
        args = {
          head1 = {type = "header", name = "Track loot from", order = 1},
          key = tog("key", "Mythic+ keys", nil, 2), raid = tog("raid", "Raids", nil, 3),
          dungeon = tog("dungeon", "Other dungeons", nil, 4), world = tog("world", "Open world", nil, 5),
          head2 = {type = "header", name = "Filters", order = 6},
          minQuality = rng("minQuality", "Minimum quality", "2 green, 3 blue, 4 epic, 5 legendary", 7, 2, 5, 1),
          minIlvl = rng("minIlvl", "Minimum item level", nil, 8, 0, 1000, 5),
          showSelf = tog("showSelf", "Show my own loot", nil, 9),
          onlyUsable = tog("onlyUsable", "Only armor type I can wear", nil, 10),
          showBonus = tog("showBonus", "Show bonus roll loot", "Loot from the Seal of Broken Fate. Other players' bonus loot is greyed out.", 10.5, render),
          maxItems = {type = "range", name = "Items to remember", desc = "How many loot entries are kept in the list.", order = 10.7, min = 20, max = 300, step = 10, width = "double",
                      get = function() return db.maxItems end, set = function(_, v) db.maxItems = v; MonLoot_Trim(); render() end},
          head3 = {type = "header", name = "Legendaries", order = 11},
          legOther = tog("legOther", "Show legendaries of other classes", "Independent of the filters above. Uses the 'Classes:' line of the item.", 12, render),
          legSelf = tog("legSelf", "My legendary: sound and flash", "Only for your own legendary. Other players' legendaries get no sound and no flash.", 13),
          legBorder = tog("legBorder", "Blizzard border for legendaries", "Orange Blizzard loot-toast border (and background for your own legendary).", 14, render),
        },
      },
      whisper = {
        type = "group", name = "Whisper", order = 3,
        args = {
          whisper = tog("whisper", "Show W button", "Not shown for legendary items.", 1, render),
          msg = {type = "input", name = "Message  (%item = link, %name = player)", order = 2, width = "full",
                 get = function() return db.msg end,
                 set = function(_, v) db.msg = v:sub(1, 200) end,
                 validate = function(_, v) if #v > 200 then return "Max 200 characters" end return true end},
          p1 = {type = "execute", name = "Preset 1", order = 3, func = function() db.msg = PRESETS[1] end},
          p2 = {type = "execute", name = "Preset 2", order = 4, func = function() db.msg = PRESETS[2] end},
          p3 = {type = "execute", name = "Preset 3", order = 5, func = function() db.msg = PRESETS[3] end},
        },
      },
      window = {
        type = "group", name = "Window", order = 4,
        args = {
          x = {type = "range", name = "X (left edge)", order = 1, min = 0, max = sw, step = 1, width = "double",
               get = function() return db.x end, set = function(_, v) db.x = v; applyPos() end},
          y = {type = "range", name = "Y (top edge)", order = 2, min = 0, max = sh, step = 1, width = "double",
               get = function() return db.y end, set = function(_, v) db.y = v; applyPos() end},
          scale = {type = "range", name = "Scale", order = 3, min = 0.5, max = 2, step = 0.05, width = "double",
                   get = function() return db.scale end, set = function(_, v) db.scale = v; applyPos() end},
          unlock = {type = "toggle", name = "Unlock anchor (drag with left mouse)", order = 4, width = "full",
                    get = function() return db.unlocked end,
                    set = function(_, v) db.unlocked = v; f.anchorTex:SetShown(v); if v then showWindow(); f.lastActivity = GetTime() end end},
          reset = {type = "execute", name = "Reset position", order = 5,
                   func = function() db.x, db.y, db.scale = DEFAULTS.x, math.floor(UIParent:GetHeight() - 150), 1; applyPos(); AceConfigRegistry:NotifyChange("MonLoot") end},
          tip = {type = "description", order = 6, name = "Tip: Ctrl + right mouse drag moves the window. Item icon: hover = tooltip, shift-click = link."},
          test = {type = "execute", name = "Test", order = 7, func = function() addTest(false) end},
          testleg = {type = "execute", name = "Test my legendary", order = 8, func = function() addTest(true) end},
          testbonus = {type = "execute", name = "Test bonus loot", order = 9, func = function() addTestBonus() end},
          testgold = {type = "execute", name = "Test gold toast", order = 10, desc = "Shows the Blizzard gold toast (or nothing, if hiding is on).", func = function() MonLoot_TestGold() end},
        },
      },
    },
  }
  return opts
end

local origAdd = {}
local function muteSystem(name, on)
  local sys = _G[name]
  if not sys then return end
  if on then
    if not origAdd[name] then origAdd[name] = sys.AddAlert end
    sys.AddAlert = function() end
  elseif origAdd[name] then
    sys.AddAlert = origAdd[name]; origAdd[name] = nil
  end
end
function MonLoot_ApplyBanner()
  if BossBanner then
    if db.hideBanner then BossBanner:UnregisterEvent("ENCOUNTER_LOOT_RECEIVED")
    else BossBanner:RegisterEvent("ENCOUNTER_LOOT_RECEIVED") end
  end
  muteSystem("MoneyWonAlertSystem", db.hideBanner)
  muteSystem("LootAlertSystem", db.hideBanner)
end

function MonLoot_Toggle()
  if f:IsShown() then f:Hide() else f.lastActivity = GetTime(); f:SetAlpha(1); f:Show() end
end

---------------------------------------------------------------- events
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
local DEBUG_EVENTS = {"LOOT_OPENED", "LOOT_CLOSED", "LOOT_READY", "SHOW_LOOT_TOAST", "CHALLENGE_MODE_COMPLETED", "ENCOUNTER_LOOT_RECEIVED",
                      "BOSS_KILL", "CHAT_MSG_LOOT", "CHALLENGE_MODE_START"}
ev:SetScript("OnEvent", function(self, event, ...)
  if event == "PLAYER_LOGIN" then
    MonLootDB = MonLootDB or {}
    db = MonLootDB
    if db.autoHide ~= nil then                       -- settings of v1
      db.hideTimeOn = db.autoHide > 0
      if db.autoHide > 0 then db.hideTime = db.autoHide end
      db.autoHide = nil
    end
    for k, v in pairs(DEFAULTS) do if db[k] == nil then db[k] = v end end
    if not db.y then db.y = math.floor(UIParent:GetHeight() - 150) end
    if not db.ver or db.ver < 22 then               -- v2.2 defaults: 30 s hide time, 100 remembered items
      if db.hideTime == 60 then db.hideTime = 30 end
      if db.maxItems == 40 then db.maxItems = 100 end
      db.hideGold = nil
      db.ver = 22
    end
    db.hideTime = math.max(5, math.min(300, tonumber(db.hideTime) or 30))
    db.fadeTime = math.max(1, math.min(10, tonumber(db.fadeTime) or 5))
    db.maxItems = math.max(20, math.min(300, tonumber(db.maxItems) or 100))
    if not db.bindDone then                          -- default hotkey, only if nothing is bound yet
      db.bindDone = true
      if not GetBindingKey("MONLOOT_TOGGLE") and (GetBindingAction("CTRL-SHIFT-N") or "") == "" then
        if SetBinding("CTRL-SHIFT-N", "MONLOOT_TOGGLE") and SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
      end
    end
    buildPatterns(); buildWindow(); applyPos(); render(); MonLoot_ApplyBanner()
    AceConfig:RegisterOptionsTable("MonLoot", buildOptions())
    panelFrame = AceConfigDialog:AddToBlizOptions("MonLoot", "Mon Loot")
    for _, e in ipairs(DEBUG_EVENTS) do self:RegisterEvent(e) end
    self:RegisterEvent("PLAYER_REGEN_DISABLED"); self:RegisterEvent("PLAYER_REGEN_ENABLED"); self:RegisterEvent("ENCOUNTER_END")
    return
  end
  if db.debug and event ~= "PLAYER_REGEN_DISABLED" and event ~= "PLAYER_REGEN_ENABLED" then dprint(event, ...) end
  if event == "CHAT_MSG_LOOT" then
    local text = ...
    for _, p in ipairs(PATTERNS) do
      local a, b = text:match(p[1])
      if a then
        local looter, link
        if p[2] then looter, link = a, b else looter, link = UnitName("player"), a end
        if link and link:find("|Hitem:") then
          link = link:match("(|c%x+|Hitem:.-|h%[.-%]|h|r)") or link
          addEntry(link, looter, nil, nil, p[3])
        end
        return
      end
    end
  elseif event == "ENCOUNTER_LOOT_RECEIVED" then
    local _, _, link, _, player, class = ...
    if link and player then addEntry(link, player, class) end
  elseif event == "CHALLENGE_MODE_COMPLETED" then
    local mapID, level, _, onTime, upgrade = C_ChallengeMode.GetCompletionInfo()
    local mname = mapID and C_ChallengeMode.GetMapUIInfo(mapID) or "Key"
    local res = onTime and ("|cff00ff00timed" .. ((upgrade and upgrade > 0) and (" (+" .. upgrade .. ")") or "") .. "|r") or "|cffff4040depleted|r"
    lastKey = {t = GetTime(), title = string.format("%s +%d  %s", mname, level or 0, res)}
  elseif event == "BOSS_KILL" then
    local _, name = ...
    lastBoss = {t = GetTime(), name = name}
    ejBoss = {name = name, inst = EJ_GetCurrentInstance and EJ_GetCurrentInstance() or 0}
  elseif event == "ENCOUNTER_END" then
    local _, name, _, _, success = ...
    if success == 1 then
      lastBoss = {t = GetTime(), name = name}
      ejBoss = {name = name, inst = EJ_GetCurrentInstance and EJ_GetCurrentInstance() or 0}
    end
  elseif event == "PLAYER_REGEN_DISABLED" then
    if db.hideInCombat and f:IsShown() then f:Hide(); pendingShow = true end
  elseif event == "PLAYER_REGEN_ENABLED" then
    if pendingShow and db.autoShow then pendingShow = false; f:Show(); f.lastActivity = GetTime() end
  end
end)

SLASH_MONLOOT1 = "/monloot"
SLASH_MONLOOT2 = "/mloot"
local HELP = {
  {"show", "show the loot window"}, {"hide", "hide the loot window"}, {"toggle", "show / hide (same as the hotkey)"},
  {"config", "open the settings"}, {"anchor", "unlock / lock the window for dragging with the left mouse"},
  {"clear", "clear the loot list"}, {"test", "add sample loot (fake names)"}, {"testleg", "test: my own legendary (sound, flash, border)"},
  {"testbonus", "test: my and another player's bonus roll loot"}, {"gold", "test: show the Blizzard gold toast"},
  {"journal", "open the Encounter Journal on the current dungeon / last boss"}, {"debug", "print loot events and skip reasons to chat"},
}
SlashCmdList["MONLOOT"] = function(msg)
  msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if msg == "show" then f.lastActivity = GetTime(); f:SetAlpha(1); f:Show()
  elseif msg == "hide" then f:Hide()
  elseif msg == "toggle" then MonLoot_Toggle()
  elseif msg == "test" then addTest(false)
  elseif msg == "testleg" then addTest(true)
  elseif msg == "testbonus" then addTestBonus()
  elseif msg == "gold" then MonLoot_TestGold()
  elseif msg == "journal" then MonLoot_OpenJournal()
  elseif msg == "config" or msg == "options" then openOptions()
  elseif msg == "clear" then wipe(runs); render()
  elseif msg == "anchor" then db.unlocked = not db.unlocked; f.anchorTex:SetShown(db.unlocked); f.lastActivity = GetTime(); f:SetAlpha(1); f:Show()
  elseif msg == "debug" then db.debug = not db.debug; print("MonLoot debug:", db.debug and "on" or "off")
  else
    print("|cff66ccffMon Loot|r commands (/monloot or /mloot):")
    for _, h in ipairs(HELP) do print("  |cffffd100/monloot " .. h[1] .. "|r - " .. h[2]) end
    print("  Hotkey: Key Bindings > AddOns > Mon Loot (default Ctrl+Shift+N)")
  end
end
