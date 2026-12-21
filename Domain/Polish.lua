local _, ns = ...

-- Whispers for your guild while it is free: Polish, on easy terms, no prices.
-- Each one can be edited under Whispers > Guild (Polish).

local Polish = {}
ns.Polish = Polish

Polish.WHISPERS = {
  quote = { "Siema mordo! {city} leci, już cię zapraszam." },
  ask = { "Siema byku! Gdzie lecisz? {cities} Już cię zapraszam." },
  quoteHeld = { "{city}, jasne mordo. Portal akurat stoi, zaproszę cię, jak się zamknie." },
  askHeld = { "Siema! Portal akurat stoi, zaproszę cię za chwilę. Gdzie lecisz? {cities}" },
  mineHeld = { "Ja cię zaproszę, mordo, żebym mógł przerzucić wszystkich. Portal akurat stoi, jesteś następny." },
  mine = { "Ja cię zaproszę, mordo, żebym mógł przerzucić wszystkich." },
  mineAsk = { "Siema mordo! Portal? Gdzie lecisz? {cities} Jak jesteście ekipą, to każdy wbija do mnie." },
  askPaid = { "Dzięki byku! Gdzie lecisz? {cities}" },
  unknown = { "Tam nie dam rady, mordo. Mogę: {cities}" },
  offer = { "Siema mordo! Mogę ci otworzyć portal do {city}. Szepnij 'inv', to cię zaproszę." },
  offerAny = { "Siema byku! Portale z {where}: {cities}. Szepnij, gdzie lecisz." },
  which = { "Który, wariacie - {options}?" },
  confirm = { "{city}, robi się!" },
  confirmPaid = { "{city}, robi się!" },
  groupDeal = { "{party} was? Wbijajcie wszyscy do mojej grupy, mordo, przerzucę każdego." },
  elsewhere = { "Jestem w {where}, stąd mogę tylko: {cities}" },
  thanksTip = { "Dzięki za napiwek, byku! {city} zaraz leci." },
  tipNote = { "Dzięki za napiwek, mordo!" },
  tipThanks = { "Dzięki za napiwek, mordo!" },
  busy = { "Jesteś w innej grupie, mordo. Wyjdź, to cię zaproszę." },
  busyAsk = { "Jesteś w innej grupie, byku. Wyjdź i szepnij, to cię zaproszę." },
  thanks = { "Dzięki mordo! {city} zaraz otwieram." },
  thanksOpen = { "{city} stoi, klikaj, byku!" },
  open = { "Portal do {city} stoi. Szerokiej drogi, byku!" },
  noRunes = { "Sorry mordo, skończyły mi się runy." },
  wrongCity = { "Jesteś w {zone}, a ja w {where}, stąd cię nie przerzucę. Wyjdź z grupy, mordo." },
  comeHere = { "Jestem w {where}. Podejdź do mnie, to cię przerzucę." },
  pickupComing = { "Lecę po ciebie, mordo. Czekaj w karczmie!" },
  supplyQuote = { "Jasne, mordo! {goods}. Daj trade i wjeżdża." },
  supplyAdded = { "Dorzucam {goods}, wszystko w jednym trade." },
  supplyOffer = { "Siema byku! Mam dla ciebie {goods}. Daj trade i wjeżdża." },
  supplyAsk = { "Siema mordo! Ile ci dać {kinds}?" },
  supplyThanks = { "Smacznego, byku!" },
  guildAd = {
    "Stoję w {where}: woda, żarcie i portale ({cities}) dla gildii za darmo. Wpadajcie albo szepnijcie!",
    "Gildia, jestem w {where}. Darmowa woda, żarcie i portale - wystarczy szepnąć.",
    "Kto potrzebuje wody, żarcia albo portalu ({cities}), jestem w {where}. Dla was za free.",
  },
  wuFree = { "Siema mordo! Woda, żarcie czy mix? Ile stacków?" },
  waterPortal = { "Spoko mordo, tym razem luz. Na przyszłość: woda i portal to osobne sprawy." },
  wuAuto = { "Leci {goods}, mordo. Wolisz żarcie albo mix? Napisz." },
  wuAsk = { "Siema mordo! Woda czy żarcie? Ile stacków ci dać?" },
  wuReady = { "Leci {goods}, klikaj accept, byku!" },
  conjureWait = { "Chwila, mordo, zaraz dorobię." },
  helloWater = { "Siema mordo!" },
  helloFood = { "Siema byku!" },
  helloBoth = { "Siema wariacie!" },
  askMoreAny = { "Ile jeszcze, mordo? Woda czy żarcie?" },
  askMore = { "Ile jeszcze stacków {kind}, wariacie?" },
  askKindTotal = { "{count} stacków czego, byku? Woda czy żarcie?" },
  askWhat = { "Woda, żarcie czy to i to? I ile, mordo?" },
  askSplit = { "Ile z tych {count} wody, a ile żarcia? Np. \"{half} water {rest} food\"." },
  askBoth = { "Ile wody, a ile żarcia, byku? Np. \"2 water 1 food\"." },
  askOneOther = { "Ile stacków {kind}? Dorzucić też {other}?" },
  askOne = { "Ile stacków {kind}, byku?" },
  orderOffer = { "Siema mordo! Mam {goods}. Daj trade i wjeżdża." },
  orderSure = { "Jasne, {goods}. Daj trade i wjeżdża, mordo." },
  noThanksTip = { "Spoko, dzięki byku!" },
  gotStacks = { "Jasne, {stacks}. Woda, żarcie czy mix?" },
  tradeMore = { "Dorzucić jeszcze {stacks}? Woda czy żarcie, mordo?" },
  quickWhere = { "Gdzie lecisz, mordo? {cities}" },
  quickPrice = { "Siema byku! Gdzie lecisz? {cities}" },
}

-- "2 stacki wody", "5 stacków żarcia", "1 stack wody + 6 szt."
local KINDS = { water = "wody", food = "żarcia" }

function Polish.Stacks(count)
  if count == 1 then return "1 stack" end
  local last, tens = count % 10, count % 100
  if last >= 2 and last <= 4 and (tens < 10 or tens >= 20) then return count .. " stacki" end
  return count .. " stacków"
end

function Polish.Kind(kind)
  return KINDS[kind] or kind
end

function Polish.Goods(water, food, extra)
  extra = extra or {}
  local parts = {}
  for _, item in ipairs({ { "water", water }, { "food", food } }) do
    local kind, count = item[1], item[2] or 0
    local more = extra[kind] or 0
    if count > 0 then
      parts[#parts + 1] = Polish.Stacks(count) .. " " .. KINDS[kind] .. (more > 0 and (" + " .. more .. " szt.") or "")
    elseif more > 0 then
      parts[#parts + 1] = more .. " szt. " .. KINDS[kind]
    end
  end
  return table.concat(parts, " i ")
end

-- Polish letters to plain ones, so "wodę", "pić" and "żarcie" read as words.
local LETTERS = {
  ["ą"] = "a", ["ć"] = "c", ["ę"] = "e", ["ł"] = "l", ["ń"] = "n", ["ó"] = "o", ["ś"] = "s", ["ź"] = "z", ["ż"] = "z",
  ["Ą"] = "a", ["Ć"] = "c", ["Ę"] = "e", ["Ł"] = "l", ["Ń"] = "n", ["Ó"] = "o", ["Ś"] = "s", ["Ź"] = "z", ["Ż"] = "z",
}
function Polish.Ascii(text)
  if type(text) ~= "string" then return text end
  for from, to in pairs(LETTERS) do text = string.gsub(text, from, to) end
  return text
end
