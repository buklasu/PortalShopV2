local _, ns = ...

ns.PORTALS = {
  {
    key = "stormwind", spell = 10059, teleport = 3561, name = "Stormwind", short = "SW",
    around = "Elwynn Forest", words = { "stormwind", "stormwin", "sw" },
  },
  {
    key = "ironforge", spell = 11416, teleport = 3562, name = "Ironforge", short = "IF",
    around = "Dun Morogh", words = { "ironforge", "ironforg", "forge" }, weak = { "if" },
  },
  {
    key = "darnassus", spell = 11419, teleport = 3565, name = "Darnassus", short = "Darn",
    around = "Teldrassil", words = { "darnassus", "darnasus", "darna", "darn" },
  },
  {
    key = "exodar", spell = 32266, teleport = 32271, name = "Exodar", short = "Exo",
    around = "Azuremyst Isle", words = { "exodar", "exo" },
  },
  {
    key = "theramore", spell = 49360, teleport = 49359, name = "Theramore", short = "Thera",
    words = { "theramore", "thera" },
  },
  {
    key = "orgrimmar", spell = 11417, teleport = 3567, name = "Orgrimmar", short = "Org",
    around = "Durotar", words = { "orgrimmar", "orgrimar", "ogrimmar", "orgri", "ogri", "ogrim", "org", "ogg", "og", "ogr", "orgr",
      "orgi", "orgrimmer", "ogrimar" },
  },
  {
    key = "undercity", spell = 11418, teleport = 3563, name = "Undercity", short = "UC",
    around = "Tirisfal Glades", words = { "undercity", "uc", "under", "undercit", "udercity", "undacity" }, near = { "ud", "und", "unde", "uv", "ux", "ucc", "uuc", "uvc", "ucu", "undi", "undy" },
  },
  {
    key = "thunderbluff", spell = 11420, teleport = 3566, name = "Thunder Bluff", short = "TB",
    around = "Mulgore", words = { "thunderbluff", "thunder", "bluff", "tb" },
    near = { "tbb", "ttb", "tn", "tv", "thb", "thund", "bluf" },
  },
  {
    key = "silvermoon", spell = 32267, teleport = 32272, name = "Silvermoon", short = "SMC",
    around = "Eversong Woods", words = { "silvermoon", "silvermon", "smc" },
  },
  { key = "stonard", spell = 49361, teleport = 49358, name = "Stonard", words = { "stonard" } },
  {
    key = "shattrath", spell = 33691, teleport = 33690, name = "Shattrath", short = "Shatt",
    around = "Terokkar Forest", words = { "shattrath", "shattra", "shatt", "shat" },
  },
  { key = "shattrath", spell = 35717, teleport = 35715, name = "Shattrath", short = "Shatt", words = {} },
  {
    key = "dalaran", spell = 53142, teleport = 53140, name = "Dalaran", short = "Dala",
    around = "Crystalsong Forest", words = { "dalaran", "dala", "dal" },
  },
}

local byKey = {}
for _, portal in ipairs(ns.PORTALS) do
  byKey[portal.key] = byKey[portal.key] or portal
end

function ns.PortalByKey(key)
  return key and byKey[key] or nil
end

function ns.CityKey(zone)
  if not zone then return nil end
  local lower = string.lower(zone)
  for _, portal in ipairs(ns.PORTALS) do
    if string.find(lower, string.lower(portal.name), 1, true) then return portal.key end
  end
  return nil
end

function ns.PortalBySpell(spell)
  for _, portal in ipairs(ns.PORTALS) do
    if portal.spell == spell then return portal end
  end
  return nil
end
