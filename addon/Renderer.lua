-- Renderer — producer half. Runs inside the WoW client.
-- /uidump <FrameName> walks that frame's subtree and serializes each region's
-- engine-resolved geometry to a `return {…}` Lua table (schema 1), shown in a
-- copy box and stored in RendererDB. Bare /uidump opens a picker popup listing
-- every dumpable frame (plus a type-any field). The standalone tools/render.lua
-- consumes the dump.
--
-- Version-agnostic by design: every version-risky API call is pcall-guarded, so
-- a missing method yields nil rather than erroring. Classic Era 1.15.x first.

local ADDON, ns = ...

local SCHEMA = 1
local MAX_DEPTH = 40
local MAX_REGIONS = 4000

local copyFrame -- forward decl (created lazily; also skipped during traversal)
local menuFrame -- forward decl (the picker popup; also skipped during traversal)

-- Deterministic, loadstring-able serialization lives in Serialize.lua (pure Lua,
-- unit-tested outside the client) and is shared via the addon namespace.
local serializeDump = ns.serializeDump

--------------------------------------------------------------------------------
-- Guarded WoW-API access helpers.
--------------------------------------------------------------------------------

-- Call obj:method(...) safely; returns nil on a missing method or an error.
local function guard(obj, method, ...)
  local fn = obj[method]
  if not fn then return nil end
  local ok, a, b, c, d, e, f, g, h = pcall(fn, obj, ...)
  if not ok then return nil end
  return a, b, c, d, e, f, g, h
end

local function getName(obj)
  local ok, n = pcall(function() return obj.GetName and obj:GetName() end)
  if ok then return n end
  return nil
end

local function objType(obj)
  local t = guard(obj, "GetObjectType")
  return t or "Object"
end

-- The key under which `obj` is reachable on its parent, if any.
local function parentKeyOf(obj, parentObj)
  local k = guard(obj, "GetParentKey")
  if type(k) == "string" and k ~= "" then return k end
  if type(parentObj) == "table" then
    local ok, res = pcall(function()
      for key, val in pairs(parentObj) do
        if val == obj and type(key) == "string" then return key end
      end
    end)
    if ok and res then return res end
  end
  return nil
end

-- Engine-resolved rect, normalized to UIParent coordinate space.
local function normRect(obj)
  if not obj.GetRect then return nil end
  local ok, l, b, w, h = pcall(obj.GetRect, obj)
  if not ok or type(l) ~= "number" or type(w) ~= "number" then return nil end
  local scale = 1
  local os1, s1 = pcall(function() return obj:GetEffectiveScale() end)
  local os2, s2 = pcall(function() return UIParent:GetEffectiveScale() end)
  if os1 and os2 and type(s1) == "number" and type(s2) == "number" and s2 ~= 0 then
    scale = s1 / s2
  end
  return l * scale, b * scale, w * scale, h * scale
end

--------------------------------------------------------------------------------
-- Record + traversal.
--------------------------------------------------------------------------------

local function recordFor(obj, id, parentId, parentKey)
  local ot = objType(obj)
  local rec = { id = id, type = ot, parent = parentId, parentKey = parentKey, name = getName(obj) }

  local x, y, w, h = normRect(obj)
  rec.x, rec.y, rec.w, rec.h = x, y, w, h

  rec.shown = guard(obj, "IsShown") and true or false
  rec.visible = guard(obj, "IsVisible") and true or false
  local alpha = guard(obj, "GetAlpha"); if type(alpha) == "number" then rec.alpha = alpha end

  if ot == "FontString" then
    local text = guard(obj, "GetText"); if text ~= nil then rec.text = text end
    local sw = guard(obj, "GetStringWidth"); if type(sw) == "number" then rec.stringWidth = sw end
    local tr = guard(obj, "IsTruncated"); if tr ~= nil then rec.truncated = tr and true or false end
    local jh = guard(obj, "GetJustifyH"); if jh then rec.justifyH = jh end
    local jv = guard(obj, "GetJustifyV"); if jv then rec.justifyV = jv end
    local fp, fs, ff = guard(obj, "GetFont"); if fp then rec.font = { path = fp, size = fs, flags = ff } end
    local dl = guard(obj, "GetDrawLayer"); if dl then rec.drawLayer = dl end
  elseif ot == "Texture" then
    local tex = guard(obj, "GetTexture"); if tex ~= nil then rec.texture = tex end
    local atlas = guard(obj, "GetAtlas")
    if atlas then
      rec.atlas = atlas
      if C_Texture and C_Texture.GetAtlasInfo then
        local ok, info = pcall(C_Texture.GetAtlasInfo, atlas)
        if ok and type(info) == "table" then
          rec.atlasInfo = { file = info.file, l = info.leftTexCoord, r = info.rightTexCoord,
                            t = info.topTexCoord, b = info.bottomTexCoord }
        end
      end
    end
    local r, g, b, a = guard(obj, "GetVertexColor")
    if type(r) == "number" then rec.vertexColor = { r = r, g = g, b = b, a = a } end
    local dl, sub = guard(obj, "GetDrawLayer")
    if dl then rec.drawLayer = dl end
    if type(sub) == "number" then rec.drawSubLevel = sub end
    local bm = guard(obj, "GetBlendMode"); if bm then rec.blendMode = bm end
    local ULx, ULy, LLx, LLy, URx, URy, LRx, LRy = guard(obj, "GetTexCoord")
    if type(ULx) == "number" and type(LRy) == "number" then
      local axisAligned = ULx == LLx and URx == LRx and ULy == URy and LLy == LRy
      if axisAligned then
        -- omit the identity (full texture) to keep dumps small; absent means "whole file"
        if not (ULx == 0 and URx == 1 and ULy == 0 and LLy == 1) then
          rec.texCoord = { l = ULx, r = URx, t = ULy, b = LLy }
        end
      else
        rec.texCoord = { ULx, ULy, LLx, LLy, URx, URy, LRx, LRy }
      end
    end
  else
    -- frame-like
    local strata = guard(obj, "GetFrameStrata"); if strata then rec.strata = strata end
    local level = guard(obj, "GetFrameLevel"); if type(level) == "number" then rec.level = level end
    local clips = guard(obj, "DoesClipChildren"); if clips ~= nil then rec.clipsChildren = clips and true or false end
  end

  return rec
end

-- DFS pre-order from `root`. Returns (regions, truncated).
local function walk(root, rootId)
  local regions, visited, truncated = {}, {}, false

  local function visit(obj, id, parentKey, parentId, depth)
    if #regions >= MAX_REGIONS then truncated = true; return end
    if type(obj) ~= "table" or visited[obj] or obj == copyFrame or obj == menuFrame then return end
    visited[obj] = true

    regions[#regions + 1] = recordFor(obj, id, parentId, parentKey)
    if depth >= MAX_DEPTH then truncated = true; return end

    local counters = {} -- per-parent, per-type counters for anonymous ids
    local function processChild(child)
      if type(child) ~= "table" or child == copyFrame or child == menuFrame then return end
      local cname = getName(child)
      local ckey = parentKeyOf(child, obj)
      local cid
      if cname and cname ~= "" then
        cid = cname
      elseif ckey then
        cid = id .. "." .. ckey
      else
        local ct = objType(child)
        counters[ct] = (counters[ct] or 0) + 1
        cid = id .. "." .. ct .. "#" .. counters[ct]
      end
      visit(child, cid, ckey, id, depth + 1)
    end

    if obj.GetRegions then
      local ok, list = pcall(function() return { obj:GetRegions() } end)
      if ok and list then for _, r in ipairs(list) do processChild(r) end end
    end
    if obj.GetChildren then
      local ok, list = pcall(function() return { obj:GetChildren() } end)
      if ok and list then for _, c in ipairs(list) do processChild(c) end end
    end
  end

  visit(root, rootId, nil, nil, 0)
  return regions, truncated
end

--------------------------------------------------------------------------------
-- Header / meta.
--------------------------------------------------------------------------------

local function addonVersion()
  if GetAddOnMetadata then
    local ok, v = pcall(GetAddOnMetadata, ADDON, "Version"); if ok and v then return v end
  end
  if C_AddOns and C_AddOns.GetAddOnMetadata then
    local ok, v = pcall(C_AddOns.GetAddOnMetadata, ADDON, "Version"); if ok and v then return v end
  end
  return nil
end

local function metaFor(rootId, truncated)
  local meta = {
    schema = SCHEMA,
    root = rootId,
    addon = { name = "Renderer", version = addonVersion() },
    caps = { maxDepth = MAX_DEPTH, maxRegions = MAX_REGIONS, truncated = truncated and true or false },
  }

  local okd, d = pcall(function() return date("%Y-%m-%d %H:%M:%S") end)
  meta.generatedAt = okd and d or nil

  local okb, ver, build, _, iface = pcall(GetBuildInfo)
  if okb then meta.build = { version = ver, build = build, interface = iface } end

  local okp, sw, sh = pcall(function() return GetPhysicalScreenSize() end)
  if okp and type(sw) == "number" then
    meta.screen = { w = sw, h = sh }
  else
    local okw, gw = pcall(function() return GetScreenWidth() end)
    local okh, gh = pcall(function() return GetScreenHeight() end)
    if okw and okh then meta.screen = { w = gw, h = gh } end
  end

  local oks, s = pcall(function() return UIParent:GetEffectiveScale() end)
  if oks then meta.uiParentScale = s end
  local okuw, uw = pcall(function() return UIParent:GetWidth() end)
  local okuh, uh = pcall(function() return UIParent:GetHeight() end)
  if okuw and okuh then meta.uiParent = { w = uw, h = uh } end

  return meta
end

--------------------------------------------------------------------------------
-- Copy box UI.
--------------------------------------------------------------------------------

local function showCopyBox(text)
  if not copyFrame then
    local f = CreateFrame("Frame", "RendererCopyFrame", UIParent)
    f:SetSize(720, 460)
    f:SetPoint("CENTER")
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)

    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    if bg.SetColorTexture then bg:SetColorTexture(0, 0, 0, 0.9) else bg:SetTexture(0, 0, 0, 0.9) end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -12)
    title:SetText("Renderer dump  —  Ctrl-A, Ctrl-C, then paste to the assistant")

    local scroll = CreateFrame("ScrollFrame", "RendererCopyScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -40)
    scroll:SetPoint("BOTTOMRIGHT", -34, 44)

    local edit = CreateFrame("EditBox", "RendererCopyEdit", scroll)
    edit:SetMultiLine(true)
    edit:SetFontObject(ChatFontNormal)
    edit:SetAutoFocus(false)
    edit:SetWidth(660)
    edit:SetScript("OnEscapePressed", function() f:Hide() end)
    scroll:SetScrollChild(edit)
    f.edit = edit

    local close = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    close:SetSize(90, 22)
    close:SetPoint("BOTTOMRIGHT", -14, 14)
    close:SetText("Close")
    close:SetScript("OnClick", function() f:Hide() end)

    copyFrame = f
  end

  copyFrame.edit:SetText(text)
  copyFrame:Show()
  copyFrame.edit:SetFocus()
  copyFrame.edit:HighlightText()
end

--------------------------------------------------------------------------------
-- Dump action.
--------------------------------------------------------------------------------

local function msg(text) print("|cff66ccffRenderer:|r " .. text) end

-- Above this size the in-game EditBox is impractical (slow, hard to select all),
-- so we steer to the SavedVariables file instead of pasting.
local COPYBOX_MAX = 100 * 1024

-- Dump the frame named `name`. This is the single shared action for BOTH the
-- slash command (`/uidump <name>`) and every popup-menu click, so clicking an
-- option is byte-for-byte the same as typing the command.
local function dumpFrame(name)
  local root = _G[name]
  if type(root) ~= "table" or not root.GetObjectType then
    msg("no frame named '" .. tostring(name) .. "'. Run /uidump with no argument to pick from a list.")
    return
  end
  local rootId = getName(root) or name
  local regions, truncated = walk(root, rootId)
  local dump = { meta = metaFor(rootId, truncated), regions = regions }
  local text = "return " .. serializeDump(dump)

  -- Primary, robust delivery: RendererDB is written to
  -- WTF/Account/<ACCOUNT>/SavedVariables/Renderer.lua on /reload or logout, and
  -- the consumer reads that file directly (no copy/paste). We store only the
  -- table (not the text) to keep the saved file small.
  RendererDB = RendererDB or {}
  RendererDB.lastDump = dump

  msg(string.format("dumped %d regions from '%s'%s.", #regions, rootId,
    truncated and " |cffff6060(TRUNCATED — raise the cap or dump a sub-frame)|r" or ""))
  msg("Run |cffffff00/reload|r to flush SavedVariables, then copy " ..
    "SavedVariables/Renderer.lua into your repo's exchange/ folder.")

  if #text > COPYBOX_MAX then
    showCopyBox(string.format(
      "Dump is %.0f KB - too large to copy from this box reliably.\n\n" ..
      "Use the file instead (robust, no copy/paste):\n" ..
      "  1. /reload                       (flushes SavedVariables to disk)\n" ..
      "  2. copy  WTF/Account/<ACCOUNT>/SavedVariables/Renderer.lua\n" ..
      "     into  <repo>/exchange/ui-dump.lua\n\n" ..
      "The consumer loads that file directly.", #text / 1024))
  else
    showCopyBox(text)
  end
end

--------------------------------------------------------------------------------
-- Picker popup (bare /uidump). Lists every dumpable frame + a type-any field.
--------------------------------------------------------------------------------

-- Visible, named, top-level children of UIParent (our own frames excluded),
-- sorted. These are the point-and-click "options".
local function collectCandidates()
  local names = {}
  local ok, kids = pcall(function() return { UIParent:GetChildren() } end)
  if ok and kids then
    for _, c in ipairs(kids) do
      local n = getName(c)
      local shown = guard(c, "IsShown")
      if n and n ~= "" and shown and not n:match("^Renderer") then
        names[#names + 1] = n
      end
    end
  end
  table.sort(names)
  return names
end

-- The popup's row model: "UIParent — everything" first, then each candidate.
-- Each row = { label = <button text>, name = <frame name passed to dumpFrame> }.
local function buildMenuModel()
  local rows = {}
  if UIParent then
    rows[#rows + 1] = { label = "UIParent  —  everything on screen", name = "UIParent" }
  end
  for _, n in ipairs(collectCandidates()) do
    rows[#rows + 1] = { label = n, name = n }
  end
  return rows
end

local function showMenu()
  if not menuFrame then
    local f = CreateFrame("Frame", "RendererMenuFrame", UIParent)
    f:SetSize(360, 460)
    f:SetPoint("CENTER")
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)

    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    if bg.SetColorTexture then bg:SetColorTexture(0, 0, 0, 0.9) else bg:SetTexture(0, 0, 0, 0.9) end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -12)
    title:SetText("Renderer  —  pick a frame to /uidump")

    -- Type-any field: dump any frame by name (nested/hidden frames included).
    local box = CreateFrame("EditBox", "RendererMenuInput", f, "InputBoxTemplate")
    box:SetSize(228, 22)
    box:SetPoint("TOPLEFT", 22, -42)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function() f:Hide() end)
    f.input = box

    local function submit()
      local name = tostring(box:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
      if name ~= "" then f:Hide(); dumpFrame(name) end
    end

    local go = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    go:SetSize(70, 22)
    go:SetPoint("LEFT", box, "RIGHT", 10, 0)
    go:SetText("Dump")
    go:SetScript("OnClick", submit)
    box:SetScript("OnEnterPressed", submit)

    -- Scrollable list of discovered options.
    local scroll = CreateFrame("ScrollFrame", "RendererMenuScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -74)
    scroll:SetPoint("BOTTOMRIGHT", -34, 44)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(300, 10)
    scroll:SetScrollChild(content)
    f.list = content
    f.buttons = {}

    local close = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    close:SetSize(90, 22)
    close:SetPoint("BOTTOMRIGHT", -14, 14)
    close:SetText("Close")
    close:SetScript("OnClick", function() f:Hide() end)

    menuFrame = f
  end

  -- Rebuild the option list every time we open (on-screen frames change).
  local rows = buildMenuModel()
  local buttons = menuFrame.buttons
  for _, b in ipairs(buttons) do b:Hide() end
  local y = -4
  for i, row in ipairs(rows) do
    local b = buttons[i]
    if not b then
      b = CreateFrame("Button", nil, menuFrame.list, "UIPanelButtonTemplate")
      b:SetSize(288, 20)
      buttons[i] = b
    end
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 4, y)
    b:SetText(row.label)
    local name = row.name
    b:SetScript("OnClick", function() menuFrame:Hide(); dumpFrame(name) end)
    b:Show()
    y = y - 22
  end
  menuFrame.list:SetHeight(math.max(10, -y + 4))

  menuFrame:Show()
end

--------------------------------------------------------------------------------
-- Namespace exposure + slash command.
--------------------------------------------------------------------------------

ns.collectCandidates = collectCandidates
ns.buildMenuModel = buildMenuModel
ns.dumpFrame = dumpFrame
ns.showMenu = showMenu
_G.Renderer = ns

SLASH_UIDUMP1 = "/uidump"
SlashCmdList["UIDUMP"] = function(input)
  local name = tostring(input or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then
    showMenu()
  else
    dumpFrame(name)
  end
end
