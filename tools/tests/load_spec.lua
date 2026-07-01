local H = require("tests.harness")
local load = require("lib.load")

local VALID = [[
return {
  meta = { schema = 1, root = "R", screen = { w = 100, h = 100 }, uiParent = { w = 100, h = 100 } },
  regions = {
    { id = "R",       type = "Frame",   parent = nil, x = 0, y = 0, w = 10, h = 10, shown = true, visible = true },
    { id = "R.Child", type = "Texture", parent = "R", x = 1, y = 1, w = 2,  h = 2,  shown = true, visible = true },
  },
}
]]

H.test("load.parse builds an indexed model from a valid dump", function(t)
  local model, err = load.parse(VALID)
  t.ok(model, "expected a model, got error: " .. tostring(err))
  t.eq(model.meta.root, "R")
  t.eq(model.byId["R"].w, 10)
  t.eq(model.root.id, "R")
  t.eq(#model.childrenOf["R"], 1)
  t.eq(model.childrenOf["R"][1].id, "R.Child")
end)

H.test("load.parse rejects a non-table chunk", function(t)
  local model, err = load.parse("return 5")
  t.falsy(model)
  t.contains(err, "table")
end)

H.test("load.parse rejects an unsupported schema", function(t)
  local model, err = load.parse("return { meta = { schema = 99 }, regions = {} }")
  t.falsy(model)
  t.contains(err, "schema")
end)

H.test("load.parse requires a regions array", function(t)
  local model, err = load.parse("return { meta = { schema = 1 } }")
  t.falsy(model)
  t.contains(err, "regions")
end)

H.test("load.parse surfaces syntax errors", function(t)
  local model, err = load.parse("return {{{ not valid lua")
  t.falsy(model)
  t.ok(err ~= nil, "expected an error message")
end)

H.test("load.parse accepts the SavedVariables assignment form", function(t)
  local text = 'RendererDB = { lastDump = { meta = { schema = 1, root = "R" },'
    .. ' regions = { { id = "R", x = 0, y = 0, w = 1, h = 1, shown = true, visible = true } } } }'
  local model, err = load.parse(text)
  t.ok(model, "expected a model, got error: " .. tostring(err))
  t.eq(model.meta.root, "R")
end)
