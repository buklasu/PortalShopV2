local _, ns = ...

local Russian = {}
ns.Russian = Russian

local SPLIT = 160
local SHIFT = 32

local function group(target, list)
  local out = {}
  for word in string.gmatch(list, "%S+") do out[word] = target end
  return out
end

local function merge(into, more)
  for word, target in pairs(more) do into[word] = target end
end

local WORDS = {}
for _, entry in ipairs({
  { "port", "порт порта порту порты портал портала порталы порталов "
    .. "порталом пт тп телепорт портани портануть портаните "
    .. "портните портнуть кинь кинет кинете киньте кинуть кинешь "
    .. "закинь закинет закиньте закинуть откроет откроешь "
    .. "открыть открой откройте откроете" },
  { "mage", "маг мага маги магов магу магом маге мажик мажика" },
  { "wtb", "куплю купить покупаю" },
  { "need", "нужен нужна нужно нужны надо можно" },
  { "looking", "ищу ищем" },
  { "anyone", "кто" },
  { "any", "есть" },
  { "can", "может сможет могу" },
  { "pls", "плз плиз пж пжл пжлст пожалуйста пожалуста плс" },
  { "pay", "заплачу плачу оплачу" },
  { "how much", "сколько почем" },
  { "is", "стоит" },
  { "selling", "продаю продам продаем продает продаешь продажа" },
  { "wts", "кому" },
  { "services", "услуги" },
  { "pst", "пишите пиши пм лс шепни шепните" },
  { "free", "бесплатно бесплатный бесплатные фри" },
  { "cheap", "дешево" },
  { "opening", "" },
  { "appreciated", "приветствуются" },
  { "invite", "инв инви инвайт инвайтни инвайтните пригласи "
    .. "пригласите приглос приглашение" },
  { "yes", "да ага угу конечно го давай" },
  { "ok", "ок окей" },
  { "thanks", "спасибо спс пасиб пасибо благодарю сенкс" },
  { "summon", "саммон самон суммон сумон призыв призвать призовет "
    .. "призовите" },
  { "lfm", "лфм" },
  { "lfg", "лфг" },
  { "tank", "танк танка" },
  { "heal", "хил хила хилер хилл" },
  { "dps", "дд дпс" },
  { "raid", "рейд" },
  { "group", "пати группа группу гр" },
  { "guild", "ги гильдия гильдию" },
  { "farm", "фарм" },
  { "boost", "буст" },
  { "dungeon", "подземелье данж" },
  { "lockbox", "сундук сундуки ящик сейф" },
  { "lockpick", "отмычка взлом вскрыть вскрою" },
  { "rogue", "рога разбойник" },
  { "enchant", "чант энчант зачар зачарование" },
  { "trainer", "тренер трен" },
  { "zep", "дирижабль зеп цеп" },
  { "boat", "корабль лодка" },
  { "rune", "руна руны рун" },
  { "reagents", "реагенты" },
  { "lol", "лол" },
  { "haha", "ахах хаха" },
  { "why", "почему" },
  { "where", "где" },
  { "when", "когда" },
  { "was", "был была были" },
  { "yesterday", "вчера" },
  { "tomorrow", "завтра" },
  { "to", "в во на до к ко" },
  { "from", "из с" },
  { "for", "для за" },
  { "me", "мне меня" },
  { "water", "вода воды воду водичка водички водичку напитки" },
  { "food", "еда еды еду хлеб хлеба хавка хавки жрачка жрачки булки" },
  { "stack", "стак стаки стака стаков" },
  { "lvl", "лвл лвла уровень ур" },
  { "stormwind", "штормград штормграда штормграде штормграду шторм "
    .. "шторма шторме шторму сторм сторма сторме сторму штормик "
    .. "штормика штормике штормвинд штормвинда штормвинде" },
  { "sw", "св" },
  { "ironforge", "стальгорн стальгорна стальгорне стальгорну айрон "
    .. "айрона айроне айрону айронфордж айронфорджа айронфордже" },
  { "if", "иф" },
  { "darnassus", "дарнас дарнаса дарнасе дарнасу дарнасс дарнасса "
    .. "дарнассе дарнассу дарна дарну дарны дарне" },
  { "exodar", "экзодар экзодара экзодаре экзодару" },
  { "exo", "экзо" },
  { "theramore", "терамор терамора тераморе терамору" },
  { "orgrimmar", "оргриммар оргриммара оргриммаре оргриммару "
    .. "оргримар оргримара оргримаре огри оргри огрик огрика "
    .. "огрике огрику орг орга орге оргу" },
  { "undercity", "подгород подгорода подгороде подгороду андер "
    .. "андера андере андеру ундер ундера ундере ундеру "
    .. "ундерсити андерсити" },
  { "thunderbluff", "утес утеса утесе утесу коровник коровника "
    .. "коровнике коровнику коровы коров коровам коровах" },
  { "tb", "тб" },
  -- Only next to "port" or as the whole answer: "под" is also just "under".
  { "ud", "под подг подгор" },
  { "tbb", "гром громовой" },
  { "silvermoon", "луносвет луносвета луносвете луносвету" },
  { "stonard", "каменор каменора каменоре каменору" },
  { "stocks", "стоки" },
  { "rfc", "рфц" },
  { "wc", "вц" },
  { "dm", "дм" },
  { "sfk", "сфк" },
  { "bfd", "бфд" },
  { "gnomer", "гномер гномреган" },
  { "rfk", "рфк" },
  { "sm", "см" },
  { "rfd", "рфд" },
  { "ulda", "ульда ульдаман" },
  { "zf", "зф" },
  { "mara", "мара" },
  { "brd", "брд" },
  { "lbrs", "лбрс" },
  { "ubrs", "убрс" },
  { "strat", "страт стратхольм" },
  { "scholo", "шоло некроситет" },
  { "ony", "ониксия оня" },
  { "mc", "мк" },
  { "bwl", "бвл" },
  { "zg", "зг" },
  { "aq", "ак" },
  { "naxx", "накс" },
  { "tips", "чаевые" },
  { "offering", "открою открываю кину кидаю" },
  { "not", "не нет" },
  { "except", "кроме" },
  { "without", "без" },
  { "instead of", "вместо" },
  { "actually", "вернее" },
  { "sorry", "сорри сорян извини" },
  { "changed", "передумал" },
  { "shattrath", "шаттрат шаттрата шаттрате шаттрату шатт шат" },
  { "dalaran", "даларан даларана даларане даларану дала" },
}) do
  merge(WORDS, group(entry[1], entry[2]))
end

local PHRASES = {
  { " я в ", " i in " },
  { " я во ", " i in " },
  { " я на ", " i in " },
  { " я могу ", " i can " },
  { " кто to нибудь ", " anyone " },
  { " кто to то ", " anyone " },
  { " на чай ", " tip " },
  { " куда надо ", " anywhere " },
  { " громовой утес ", " thunderbluff " },
  { " громового утеса ", " thunderbluff " },
  { " громовом утесе ", " thunderbluff " },
  { " громовому утесу ", " thunderbluff " },
}

local NAMES = {
  stormwind = "Штормград", ironforge = "Стальгорн", darnassus = "Дарнас",
  exodar = "Экзодар", theramore = "Терамор", orgrimmar = "Оргриммар",
  undercity = "Подгород", thunderbluff = "Громовой Утёс", silvermoon = "Луносвет",
  stonard = "Каменор", shattrath = "Шаттрат", dalaran = "Даларан",
}

local COINS = { ["с"] = "s", ["з"] = "g", ["г"] = "g" }

local function translated(word)
  if WORDS[word] then return WORDS[word] end
  local amount, coin = string.match(word, "^(%d+)(..)$")
  if amount and COINS[coin] then return amount .. COINS[coin] end
  return nil
end

function Russian.Has(text)
  return type(text) == "string" and string.find(text, "[\208\209][\128-\191]") ~= nil
end

local function lowerLetter(letter)
  local byte = string.byte(letter)
  if byte < SPLIT then return "\208" .. string.char(byte + SHIFT) end
  return "\209" .. string.char(byte - SHIFT)
end

function Russian.Lower(text)
  text = string.gsub(text, "\208([\144-\175])", lowerLetter)
  text = string.gsub(text, "\208\129", "\208\181")
  return (string.gsub(text, "\209\145", "\208\181"))
end

local function keepLetter(char)
  if string.find(char, "^[\208\209][\128-\191]$") then return char end
  return " "
end

function Russian.Letters(text)
  return (string.gsub(text, "[\192-\255][\128-\191]*", keepLetter))
end

function Russian.Translate(text)
  if not Russian.Has(text) then return text end
  for _, pair in ipairs(PHRASES) do text = string.gsub(text, pair[1], pair[2]) end
  return (string.gsub(text, "%S+", translated))
end

function Russian.Name(key)
  return NAMES[key]
end
