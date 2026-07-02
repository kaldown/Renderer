-- Shared headless WoW mock for ADDON specs. Builds a faked WoW global
-- environment and loads the addon (Serialize.lua + Renderer.lua) into it, so the
-- addon's pure logic (traversal, id scheme, candidate discovery, menu model) can
-- be exercised with no game client. Run specs from the repo root.

local M = {}

-- A mock frame/region: every getter reads a stored field.
function M.mockObj(def)
  local o = {
    _type = def.type or "Frame", _name = def.name, _pk = def.parentKey,
    _rect = def.rect, _scale = def.scale or 1,
    _shown = def.shown ~= false, _visible = def.visible ~= false, _alpha = def.alpha or 1,
    _children = def.children or {}, _regions = def.regions or {}, _props = def.props or {},
  }
  function o:GetObjectType() return self._type end
  function o:GetName() return self._name end
  function o:GetParentKey() return self._pk end
  function o:GetRect() if self._rect then return self._rect[1], self._rect[2], self._rect[3], self._rect[4] end end
  function o:GetEffectiveScale() return self._scale end
  function o:GetWidth() return self._rect and self._rect[3] end
  function o:GetHeight() return self._rect and self._rect[4] end
  function o:IsShown() return self._shown end
  function o:IsVisible() return self._visible end
  function o:GetAlpha() return self._alpha end
  function o:GetChildren() return unpack(self._children) end
  function o:GetRegions() return unpack(self._regions) end
  function o:GetFrameStrata() return self._props.strata end
  function o:GetFrameLevel() return self._props.level end
  function o:DoesClipChildren() return self._props.clipsChildren end
  function o:GetText() return self._props.text end
  function o:GetStringWidth() return self._props.stringWidth end
  function o:IsTruncated() return self._props.truncated end
  function o:GetJustifyH() return self._props.justifyH end
  function o:GetJustifyV() return self._props.justifyV end
  function o:GetFont() local f = self._props.font; if f then return f.path, f.size, f.flags end end
  function o:GetDrawLayer() return self._props.drawLayer, self._props.drawSubLevel end
  function o:GetBlendMode() return self._props.blendMode end
  function o:GetTexCoord()
    local tc = self._props.texCoord
    if tc then return unpack(tc) end            -- 8 values: ULx,ULy,LLx,LLy,URx,URy,LRx,LRy
    return 0, 0, 0, 1, 1, 0, 1, 1               -- WoW default (full texture)
  end
  function o:GetTexture() return self._props.texture end
  function o:GetAtlas() return self._props.atlas end
  function o:GetVertexColor() local c = self._props.vertexColor; if c then return c.r, c.g, c.b, c.a end end
  return o
end

-- A self-returning stub so the popup UI code (CreateFrame/CreateTexture/...) never crashes.
local function makeStub()
  local s = {}
  return setmetatable(s, { __index = function() return function() return s end end })
end

-- Build the faked WoW global environment and load the addon into it.
-- opts.uiParent lets a spec supply a UIParent mock with children.
-- Returns (env, ns): env is the fake globals, ns is the addon namespace table
-- (carrying the exposed logic functions).
function M.loadAddon(opts)
  opts = opts or {}
  local env = setmetatable({}, { __index = _G })
  env.print = function() end
  env.date = os.date
  env.GetBuildInfo = function() return "1.15.7", "58238", "Jul 1 2026", 11507 end
  env.GetPhysicalScreenSize = function() return 1920, 1080 end
  env.C_Texture = {
    GetAtlasInfo = function(name)
      if name == "mock-atlas" then
        return { file = 131139, leftTexCoord = 0.1, rightTexCoord = 0.9, topTexCoord = 0.2, bottomTexCoord = 0.8 }
      end
    end,
  }
  env.GetAddOnMetadata = function(_, key) return key == "Version" and "1.0.0" or nil end
  env.CreateFrame = function() return makeStub() end
  env.SlashCmdList = {}
  env.UIParent = opts.uiParent
    or M.mockObj({ type = "Frame", name = "UIParent", rect = { 0, 0, 500, 500 }, scale = 1 })
  env._G = env

  local ns = {}
  for _, path in ipairs({ "addon/Serialize.lua", "addon/Renderer.lua" }) do
    local fn = assert(loadfile(path), path .. " not found (run from repo root)")
    setfenv(fn, env)
    fn("Renderer", ns)
  end
  return env, ns
end

return M
