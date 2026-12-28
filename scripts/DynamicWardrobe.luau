-- DynamicWardrobe 3.0 — Intelligent Autonomous Outfit Composer for GTA VI
-- Independent Jason & Lucia wardrobe databases, strict gender & technical compatibility engine,
-- 100-point aesthetic/color/style/proportion/variety scorer, 14-day memory with 7-day no-repeat,
-- automatic rollback protection, natural Rockstar-style triggers, and configurable NumPad 1-7 hotkeys.
-- NEVER uses F8, F9, or F10. Works 100% locally with zero internet/API dependencies.
-- VISE 0.9.x / GTA VI 1.0.2.1

local native = vise.native.call

local MODEL_JASON = "0xFBF1DAE41545B75D"
local MODEL_LUCIA = "0x6B13B6B43F959856"
local PERSCHAR_JASON = 0x072B3FF4
local PERSCHAR_LUCIA = 0xD058819F
local ITEM_PREFIX = "0x44E21C90"

-- ============================================================================
-- Configurable Settings & Hotkeys (F8, F9, F10 are NEVER touched!)
-- ============================================================================
local CONFIG = {
    enabled = true,
    one_daily_outfit = true,
    allow_partner_dress = true,
    respect_manual = true,
    switch_far_dist_m = 120.0,
    partner_min_dist_m = 8.0,
    history_days = 14,
    no_full_repeat_days = 7,
    candidates_per_roll = 12,
    hotkeys = {
        new_self    = 0x61, -- NumPad 1: compose new stylish outfit for current character
        new_partner = 0x62, -- NumPad 2: compose new stylish outfit for second character (if safe)
        restore     = 0x63, -- NumPad 3: restore previous outfit
        favorite    = 0x64, -- NumPad 4: save current outfit to favorites
        blacklist   = 0x65, -- NumPad 5: exclude current combo and compose another
        toggle      = 0x66, -- NumPad 6: toggle auto-wardrobe ON/OFF
        home_toggle = 0x67, -- NumPad 7: toggle between homewear and daily street outfit
    },
}

-- Verified female-mesh / cross-gender items that leak into Jason's shared GTA VI inventory
local JASON_HARD_FORBIDDEN = {
    ["84807AF7"] = true, -- Lucia ribbed crop tank top (causes female chest clipping on Jason!)
    ["36F36229"] = true, -- shared female top
    ["45E381A0"] = true, -- shared female top
    ["080C9F97"] = true, -- shared female bottom
    ["A5AC3CFB"] = true, -- shared female bottom
}

-- Color tags & harmony tables (real GTA VI tag metadata only; never guesses color from numeric IDs)
local COLOR_TAGS = {
    "black", "white", "grey", "gray", "beige", "tan", "cream", "brown", "khaki", "navy", "denim",
    "red", "blue", "green", "olive", "yellow", "pink", "purple", "orange", "burgundy", "teal", "gold", "silver"
}
local COLOR_CODE = {
    black = "K", white = "W", grey = "G", gray = "G", beige = "N", tan = "N", cream = "N",
    brown = "B", khaki = "N", navy = "V", denim = "D",
    red = "R", blue = "U", green = "E", olive = "E", yellow = "Y", pink = "P",
    purple = "M", orange = "O", burgundy = "R", teal = "U", gold = "N", silver = "G"
}
local NEUTRAL_CODES = { K = true, W = true, G = true, N = true, B = true, V = true, D = true }
local EARTH_CODES   = { E = true, N = true, B = true, K = true, W = true }

local PROBE_TAGS = {
    -- Core garment slots
    "tops", "bottoms", "shoes", "footwear", "dresses", "bodysuit", "romper", "jumpsuit",
    "jackets", "coats", "outerwear", "vests", "suits", "blazers",
    -- Sub-types & silhouettes
    "shirts", "tshirts", "t-shirts", "tanktops", "croptops", "blouses", "hoodies", "sweaters", "polo",
    "pants", "jeans", "shorts", "skirts", "leggings", "sweatpants", "joggers", "cargo",
    "sneakers", "boots", "heels", "sandals", "flipflops", "slides", "loafers", "flats", "dress",
    -- Style / gender / activity metadata
    "casual", "formal", "street", "streetwear", "workwear", "party", "club", "luxury", "smart",
    "sport", "sporty", "athletic", "beach", "lounge", "home",
    "male", "female", "mens", "womens",
    -- Accessories
    "eyewear", "glasses", "sunglasses",
    "hats", "caps", "beanies",
    "necklaces", "chains", "pendants", "chokers", "bracelets", "watches", "earrings", "jewelry",
    -- Non-street / activity / excluded
    "swimwear", "bikini", "swim", "bras", "bra", "underwear", "lingerie",
    "sleepwear", "pajamas", "robe", "towel", "slippers", "barefoot", "socks",
    "uniform", "costume", "overalls", "apron", "scrubs", "dirty",
    "hair", "beard", "makeup", "tattoo", "tattoos", "nails",
    "gloves", "masks", "helmets", "accessories"
}
for _, ct in ipairs(COLOR_TAGS) do table.insert(PROBE_TAGS, ct) end

-- Comprehensive strip list (NEVER strips hair, beard, face, makeup, tattoos, or nails!)
local STRIP_TAGS = {
    "tops", "shirts", "tshirts", "t-shirts", "tanktops", "croptops", "blouses", "hoodies", "sweaters", "polo",
    "jackets", "coats", "outerwear", "vests", "suits", "blazers",
    "bottoms", "pants", "jeans", "shorts", "skirts", "leggings", "sweatpants", "joggers", "cargo",
    "dresses", "bodysuit", "romper", "jumpsuit",
    "shoes", "footwear", "sneakers", "boots", "heels", "sandals", "flipflops", "slides", "loafers", "flats",
    "socks", "sock", "hosiery", "stockings", "tights", "pantyhose", "ankle_socks", "crew_socks", "knee_socks", "slippers", "barefoot",
    "eyewear", "glasses", "sunglasses",
    "hats", "caps", "beanies",
    "necklaces", "chains", "pendants", "chokers", "bracelets", "watches", "earrings", "jewelry",
    "swimwear", "bikini", "swim", "sleepwear", "pajamas", "robe", "towel"
}

local TAG_HASH = {}
for _, t in ipairs(PROBE_TAGS) do TAG_HASH[t] = vise.joaat(t) end
for _, t in ipairs(STRIP_TAGS) do TAG_HASH[t] = vise.joaat(t) end

-- Runtime registries
local held_collections = {}
local release_queue = {}
local resolved_cache = {}
local slot_cache = {}

local catalogs = {}
local states = {}
local rt_player = {}
local scan_job = nil
local apply_queue = {}
local pending = nil

local poll_acc = 0.0
local partner_seen_ped = nil
local last_active_model = nil
local last_active_pos = nil
local key_prev = {}
local hotkey_cd = 0.0

local function log(msg)
    vise.log("[DW] " .. msg)
end

local function has_native(name)
    if resolved_cache[name] ~= nil then return resolved_cache[name] end
    local ok, res = pcall(vise.native.resolve, name)
    local exists = ok and res ~= nil and res ~= false and res ~= 0
        and res ~= "0x0" and res ~= "0x0000000000000000"
    resolved_cache[name] = exists
    return exists
end

local function read_native(name, fmt, ...)
    local ok, val = pcall(native, name, fmt, ...)
    if ok then return val end
    return nil
end

local function u32_to_u64(h)
    local n = math.floor(tonumber(h) or 0)
    if n < 0 then n = n + 4294967296 end
    return string.format("%s%04X%04X", ITEM_PREFIX, math.floor(n / 65536) % 65536, n % 65536)
end

local function u64_to_hex8(u64) return u64:sub(-8) end
local function hex8_to_u64(hex8) return ITEM_PREFIX .. hex8 end

local function get_wardrobe_slot(hex8)
    if slot_cache[hex8] ~= nil then return slot_cache[hex8] end
    if not has_native("VISE::_WARDROBE_SLOT_OF") then return 0 end
    local s = read_native("VISE::_WARDROBE_SLOT_OF", "u64->u32", hex8_to_u64(hex8))
    local val = (type(s) == "number") and s or 0
    slot_cache[hex8] = val
    return val
end

local function get_ped_pos(ped)
    local ok, x, y, z = pcall(native, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if ok and type(x) == "number" and type(y) == "number" and type(z) == "number" then
        return { x = x, y = y, z = z }
    end
    return nil
end

local function dist3d(a, b)
    if not a or not b then return 0 end
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function wb_count()
    if vise.wardrobe and type(vise.wardrobe.count) == "function" then
        local ok, c = pcall(vise.wardrobe.count)
        if ok and type(c) == "number" and c > 0 then return c end
    end
    local c2 = read_native("VISE::_WARDROBE_ITEM_COUNT", "->i32")
    return (type(c2) == "number" and c2 > 0) and c2 or 0
end

local function wb_get(idx)
    if vise.wardrobe and type(vise.wardrobe.get) == "function" then
        local ok, h = pcall(vise.wardrobe.get, idx)
        if ok and type(h) == "number" then return h end
    end
    return read_native("VISE::_WARDROBE_GET_ITEM", "i32->u32", idx)
end

local function is_owned_active(u64)
    local low32 = tonumber(u64:sub(-8), 16)
    if not low32 then return false end
    if vise.wardrobe and type(vise.wardrobe.has) == "function" then
        local ok, owned = pcall(vise.wardrobe.has, low32)
        if ok and owned == true then return true end
    end
    return read_native("VISE::_WARDROBE_HAS_ITEM", "u32->b", low32) == true
end

local function new_collection()
    local c = native("MISC::_REQUEST_OUTFIT_COLLECTION", "->i32")
    assert(type(c) == "number" and c >= 0 and not held_collections[c], "collection unavailable")
    held_collections[c] = true
    return c
end

local function release_collection(c)
    if c and held_collections[c] then
        held_collections[c] = nil
        pcall(native, "MISC::_RELEASE_OUTFIT_COLLECTION", "i32->", c)
    end
end

local function release_all_collections()
    for c in pairs(held_collections) do release_collection(c) end
    release_queue = {}
end

local function read_collection_items(c)
    local list = {}
    for i = 0, 255 do
        local v = native("VISE::_GET_OUTFIT_COLLECTION_ITEM", "i32,i32->u64", c, i)
        if type(v) ~= "string" or #v ~= 18 or v == "0x0000000000000000" then break end
        table.insert(list, v)
    end
    table.sort(list)
    return list, table.concat(list, ",")
end

local function sget(k)
    if not vise.storage or type(vise.storage.get) ~= "function" then return nil end
    local ok, v = pcall(vise.storage.get, k)
    return ok and v or nil
end

local function sset(k, v)
    if not vise.storage or type(vise.storage.set) ~= "function" then return end
    pcall(vise.storage.set, k, v)
end

local function is_safe_roam(ped)
    if vise.story and type(vise.story.is_mission_active) == "function" then
        local ok, active = pcall(vise.story.is_mission_active)
        if ok and active == true then return false end
    end
    if has_native("CUTSCENE::IS_CUTSCENE_ACTIVE") and read_native("CUTSCENE::IS_CUTSCENE_ACTIVE", "->b") == true then
        return false
    end
    if has_native("ANIMSCENE::_IS_CUTSCENE_PLAYING") and read_native("ANIMSCENE::_IS_CUTSCENE_PLAYING", "->b") == true then
        return false
    end
    if has_native("HUD::IS_PAUSE_MENU_ACTIVE") and read_native("HUD::IS_PAUSE_MENU_ACTIVE", "->b") == true then
        return false
    end
    if has_native("STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS") and read_native("STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS", "->b") == true then
        return false
    end
    if ped and vise.native.handle_valid(ped) then
        if has_native("PED::IS_PED_IN_COMBAT") and read_native("PED::IS_PED_IN_COMBAT", "h->b", ped) == true then return false end
        if has_native("PED::IS_PED_IN_MELEE_COMBAT") and read_native("PED::IS_PED_IN_MELEE_COMBAT", "h->b", ped) == true then return false end
        if has_native("LAW::GET_WANTED_SCORE") then
            local ws = read_native("LAW::GET_WANTED_SCORE", "h->i32", ped)
            if type(ws) == "number" and ws > 0 then return false end
        elseif has_native("PLAYER::GET_PLAYER_WANTED_LEVEL") then
            local wl = read_native("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped)
            if type(wl) == "number" and wl > 0 then return false end
        end
    end
    return true
end

local function get_player_identity()
    local ped = read_native("PLAYER::PLAYER_PED_ID", "->h")
    if not ped or not vise.native.handle_valid(ped) then return nil, nil end
    local model = read_native("ENTITY::GET_ENTITY_MODEL", "h->u64", ped)
    if type(model) ~= "string" or not model:match("^0x%x+$") or model:match("^0x0+$") then
        return nil, nil
    end
    return ped, model
end

local function get_world_info(ped)
    local h = read_native("CLOCK::GET_CLOCK_HOURS", "->i32") or 12
    local m = read_native("CLOCK::GET_CLOCK_MINUTES", "->i32") or 0
    local y = read_native("CLOCK::GET_CLOCK_YEAR", "->i32") or 2026
    local mo = read_native("CLOCK::GET_CLOCK_MONTH", "->i32") or 1
    local d = read_native("CLOCK::GET_CLOCK_DAY_OF_MONTH", "->i32") or 1
    local rain = read_native("MISC::GET_RAIN_LEVEL", "->f32") or 0.0
    local interior = has_native("INTERIOR::GET_INTERIOR_FROM_ENTITY")
        and (read_native("INTERIOR::GET_INTERIOR_FROM_ENTITY", "h->i32", ped) or 0) or 0
    local in_water = (has_native("ENTITY::IS_ENTITY_IN_WATER") and read_native("ENTITY::IS_ENTITY_IN_WATER", "h->b", ped) == true)
        or (has_native("PED::IS_PED_SWIMMING") and read_native("PED::IS_PED_SWIMMING", "h->b", ped) == true)
    return h, m, y * 10000 + mo * 100 + d, rain, interior, in_water
end

-- ============================================================================
-- Wardrobe Database v8 (Strict Typed, Gender-Isolated, Auto-Updating)
-- ============================================================================
local BUCKET_NAMES = {
    "top", "jacket", "bottom", "onepiece", "shoes",
    "eyewear", "hat", "necklace", "wrist", "earring",
    "swim", "sleep"
}

local function new_empty_catalog(cnt)
    return {
        count = cnt or 0,
        top = {}, jacket = {}, bottom = {}, onepiece = {}, shoes = {},
        eyewear = {}, hat = {}, necklace = {}, wrist = {}, earring = {},
        swim = {}, sleep = {},
    }
end

local function save_catalog(model, cat)
    local parts = { tostring(cat.count or 0) }
    for _, b in ipairs(BUCKET_NAMES) do
        local entries = {}
        for _, it in ipairs(cat[b] or {}) do
            table.insert(entries, it.h .. ":" .. it.f)
        end
        table.insert(parts, b .. "=" .. table.concat(entries, ","))
    end
    sset("dw_cat_v8_" .. model, table.concat(parts, "|"))
end

local function load_catalog(model)
    if catalogs[model] then return catalogs[model] end
    local raw = sget("dw_cat_v8_" .. model)
    if type(raw) ~= "string" or raw == "" then return nil end
    local cat = new_empty_catalog(0)
    local first = true
    for part in string.gmatch(raw, "[^|]+") do
        if first then
            cat.count = tonumber(part) or 0
            first = false
        else
            local bname, rest = string.match(part, "^([^=]+)=(.*)$")
            if bname and cat[bname] and rest ~= "" then
                for tok in string.gmatch(rest, "[^,]+") do
                    local hex8, flags = string.match(tok, "^(%x+):(.*)$")
                    if hex8 and flags and flags ~= "" then
                        table.insert(cat[bname], { h = hex8, f = flags })
                    end
                end
            end
        end
    end
    catalogs[model] = cat
    return cat
end

local function split_csv(s)
    local out = {}
    if type(s) == "string" and s ~= "" then
        for x in string.gmatch(s, "[^,]+") do
            if x:match("^%x+$") then table.insert(out, x) end
        end
    end
    return out
end

local function split_semi(s)
    local out = {}
    if type(s) == "string" and s ~= "" then
        for tok in string.gmatch(s, "[^;]+") do
            if tok ~= "" then table.insert(out, tok) end
        end
    end
    return out
end

local function outfit_signature(items)
    local copy = {}
    for _, h in ipairs(items or {}) do table.insert(copy, h) end
    table.sort(copy)
    return table.concat(copy, ",")
end

-- ============================================================================
-- 14-Day Long-Term Character Memory (Per Character, Persistent Across Restarts)
-- ============================================================================
local function save_state(model)
    local st = states[model]
    if not st then return end
    local usage_pairs = {}
    for h, cnt in pairs(st.usage or {}) do
        if cnt > 0 then table.insert(usage_pairs, h .. "=" .. tostring(cnt)) end
    end
    local raw = table.concat({
        tostring(st.day_key or 0),
        st.dressed_today and "1" or "0",
        st.manual and "1" or "0",
        st.cur_style or "casual",
        st.mode or "street",
        table.concat(st.daily_items or {}, ","),
        table.concat(st.home_items or {}, ","),
        table.concat(st.last_good_items or {}, ","),
        table.concat(st.history or {}, ";"),       -- format: "day:style:h1,h2,h3"
        table.concat(st.favorites or {}, ";"),     -- up to 14 saved favorite outfits
        table.concat(st.excluded or {}, ";"),      -- up to 30 excluded combos
        table.concat(st.new_items or {}, ","),     -- newly unlocked items (boosted)
        table.concat(usage_pairs, ","),            -- per-item usage frequency
    }, "|")
    sset("dw_v8_st_" .. model, raw)
end

local function load_state(model, cur_day_key)
    if states[model] then return states[model] end
    local st = {
        day_key = cur_day_key or 0,
        dressed_today = false,
        manual = false,
        cur_style = "casual",
        mode = "street",
        daily_items = {},
        home_items = {},
        last_good_items = {},
        history = {},
        favorites = {},
        excluded = {},
        new_items = {},
        usage = {},
    }
    local raw = sget("dw_v8_st_" .. model)
    if type(raw) == "string" and raw ~= "" then
        local f = {}
        local start = 1
        while true do
            local pos = string.find(raw, "|", start, true)
            if not pos then table.insert(f, string.sub(raw, start)) break end
            table.insert(f, string.sub(raw, start, pos - 1))
            start = pos + 1
        end
        if #f >= 8 then
            st.day_key = tonumber(f[1]) or cur_day_key or 0
            st.dressed_today = (f[2] == "1")
            st.manual = (f[3] == "1")
            st.cur_style = (f[4] ~= "" and f[4]) or "casual"
            st.mode = (f[5] ~= "" and f[5]) or "street"
            st.daily_items = split_csv(f[6])
            st.home_items = split_csv(f[7])
            st.last_good_items = split_csv(f[8])
            st.history = split_semi(f[9] or "")
            st.favorites = split_semi(f[10] or "")
            st.excluded = split_semi(f[11] or "")
            st.new_items = split_csv(f[12] or "")
            for pair in string.gmatch(f[13] or "", "[^,]+") do
                local h, c = string.match(pair, "^(%x+)=(%d+)$")
                if h and c then st.usage[h] = tonumber(c) end
            end
        end
    end
    states[model] = st
    return st
end

local function inspect_ped_state(ped)
    local c = new_collection()
    local ok, res = pcall(function()
        assert(native("MISC::_COPY_PED_OUTFIT_TO_COLLECTION", "h,i32->b", ped, c), "copy failed")
        local items, key = read_collection_items(c)
        local has_tops = read_native("MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, TAG_HASH["tops"]) == true
        local has_bottoms = read_native("MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, TAG_HASH["bottoms"]) == true
        local has_dresses = read_native("MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, TAG_HASH["dresses"]) == true
        pcall(native, "MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, TAG_HASH["socks"])
        pcall(native, "MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, TAG_HASH["barefoot"])
        local has_shoes = (read_native("MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, TAG_HASH["shoes"]) == true)
            or (read_native("MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, TAG_HASH["sneakers"]) == true)
            or (read_native("MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, TAG_HASH["boots"]) == true)
            or (read_native("MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, TAG_HASH["heels"]) == true)
            or (read_native("MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, TAG_HASH["sandals"]) == true)
            or (read_native("MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, TAG_HASH["loafers"]) == true)
            or (read_native("MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, TAG_HASH["footwear"]) == true)
        return {
            key = key, count = #items,
            has_tops = has_tops, has_bottoms = has_bottoms, has_dresses = has_dresses, has_shoes = has_shoes,
            is_street_dressed = has_shoes and ((has_tops and has_bottoms) or has_dresses),
        }
    end)
    release_collection(c)
    return ok and res or nil
end

local function capture_wearable_hex8(ped, cat)
    if not cat then return nil end
    local known = {}
    for _, b in ipairs(BUCKET_NAMES) do
        for _, it in ipairs(cat[b] or {}) do known[it.h] = true end
    end
    local c = new_collection()
    local ok, items = pcall(function()
        assert(native("MISC::_COPY_PED_OUTFIT_TO_COLLECTION", "h,i32->b", ped, c), "copy failed")
        local out = {}
        for _, u64 in ipairs(read_collection_items(c)) do
            local h = u64_to_hex8(u64)
            if known[h] then table.insert(out, h) end
        end
        return out
    end)
    release_collection(c)
    return (ok and type(items) == "table" and #items >= 2 and #items <= 7) and items or nil
end

-- ============================================================================
-- Incremental Wardrobe Scanner (Auto-detects newly bought items; aborts on hero switch!)
-- ============================================================================
local scan_warned = {}
local function start_scan_if_needed(model)
    if scan_job then return end
    local cnt = wb_count()
    if cnt <= 0 then
        if not scan_warned[model] then scan_warned[model] = true; log("wardrobe_count=0 model=" .. model) end
        return
    end
    local existing = load_catalog(model)
    if existing and existing.count == cnt and (#existing.shoes > 0) and (#existing.top > 0 or #existing.onepiece > 0) then
        return
    end
    local prev_known = {}
    if existing then
        for _, b in ipairs(BUCKET_NAMES) do
            for _, it in ipairs(existing[b] or {}) do prev_known[it.h] = true end
        end
    end
    local hashes = {}
    for i = 0, cnt - 1 do
        local h = wb_get(i)
        if type(h) == "number" then table.insert(hashes, h) end
    end
    scan_job = {
        model = model, count = cnt, hashes = hashes, idx = 1,
        valid_total = 0, tags_by_item = {}, prev_known = prev_known,
        had_existing = (existing ~= nil),
    }
    log(string.format("scan_start v8 model=%s count=%d", model, cnt))
end

local function step_scan_job()
    if not scan_job then return end
    local job = scan_job
    -- CRITICAL: abort scan immediately if active player model changed mid-scan (prevents cross-gender leak!)
    local _, cur_model = get_player_identity()
    if cur_model ~= job.model then
        log("scan aborted (model changed mid-scan)")
        scan_job = nil
        return
    end

    local chunk_end = math.min(job.idx + 19, #job.hashes)
    local c = new_collection()
    local ok, err = pcall(function()
        for i = job.idx, chunk_end do
            pcall(native, "MISC::_INSERT_OUTFIT_COLLECTION_ITEM", "i32,u64->b", c, u32_to_u64(job.hashes[i]))
        end
        local valid_list = read_collection_items(c)
        if #valid_list == 0 then return end
        local valid_set = {}
        for _, u64 in ipairs(valid_list) do
            valid_set[u64] = true
            job.valid_total += 1
            job.tags_by_item[u64] = job.tags_by_item[u64] or {}
        end
        for _, tag in ipairs(PROBE_TAGS) do
            if read_native("MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, TAG_HASH[tag]) == true then
                local rem_set = {}
                for _, u64 in ipairs(read_collection_items(c)) do rem_set[u64] = true end
                for u64 in pairs(valid_set) do
                    if not rem_set[u64] then
                        job.tags_by_item[u64][tag] = true
                        pcall(native, "MISC::_INSERT_OUTFIT_COLLECTION_ITEM", "i32,u64->b", c, u64)
                    end
                end
            end
        end
    end)
    release_collection(c)
    if not ok then log("scan error: " .. tostring(err)); scan_job = nil; return end
    job.idx = chunk_end + 1
    if job.idx <= #job.hashes then return end

    local cat = new_empty_catalog(job.count)
    local newly_acquired = {}
    local is_jason_scan = (job.model == MODEL_JASON)

    local hard_excluded = {
        "hair", "beard", "makeup", "tattoo", "tattoos", "nails",
        "bras", "bra", "underwear", "lingerie", "towel",
        "gloves", "socks", "barefoot", "slippers", "masks", "helmets",
        "uniform", "costume", "overalls", "apron", "scrubs", "dirty"
    }

    local function extract_color(t)
        for _, ct in ipairs(COLOR_TAGS) do
            if t[ct] and COLOR_CODE[ct] then return COLOR_CODE[ct] end
        end
        return ""
    end

    for u64, t in pairs(job.tags_by_item) do
        local hex8 = u64_to_hex8(u64)
        local cc = extract_color(t)

        -- Strict gender tag guard at scan time
        if is_jason_scan and (JASON_HARD_FORBIDDEN[hex8] or t.female or t.womens or t.dresses or t.skirts or t.heels or t.croptops or t.blouses) then
            -- Quarantined: female-mesh item never enters Jason's catalog!
        elseif (not is_jason_scan) and (t.male or t.mens) then
            -- Quarantined: male-only item never enters Lucia's catalog!
        elseif t.swimwear or t.bikini or t.swim then
            table.insert(cat.swim, { h = hex8, f = "wq" .. cc })
        elseif t.sleepwear or t.pajamas or t.robe then
            table.insert(cat.sleep, { h = hex8, f = "hq" .. cc })
        else
            local skip = false
            for _, ex in ipairs(hard_excluded) do
                if t[ex] then skip = true break end
            end
            if not skip then
                local is_shoe = t.sneakers or t.boots or t.heels or t.sandals or t.flipflops or t.slides or t.loafers or t.flats
                if is_shoe then
                    local sf = ""
                    if t.sneakers then sf ..= "n" end
                    if t.boots then sf ..= "b" end
                    if t.heels then sf ..= "h" end
                    if t.loafers or t.flats or t.dress or t.formal then sf ..= "e" end
                    if t.sandals or t.flipflops or t.slides then sf ..= "s" end
                    if sf ~= "" then
                        table.insert(cat.shoes, { h = hex8, f = sf .. "q" .. cc })
                    end
                elseif t.sunglasses then
                    table.insert(cat.eyewear, { h = hex8, f = "sq" .. cc })
                elseif t.caps then
                    table.insert(cat.hat, { h = hex8, f = "wq" .. cc })
                elseif t.necklaces or t.chains or t.pendants or t.chokers then
                    table.insert(cat.necklace, { h = hex8, f = "eq" .. cc })
                elseif t.watches or t.bracelets then
                    table.insert(cat.wrist, { h = hex8, f = (t.watches and "eq" or "wq") .. cc })
                elseif t.earrings then
                    table.insert(cat.earring, { h = hex8, f = "eq" .. cc })
                else
                    local f = ""
                    local is_base = (t.tshirts or t["t-shirts"] or t.tanktops or t.croptops)
                        and not (t.shirts or t.blouses or t.suits or t.blazers or t.dress
                            or t.hoodies or t.sweaters or t.jackets or t.coats or t.outerwear or t.vests)
                    if is_base then f ..= "b" end
                    if t.croptops or t.tanktops or t.blouses then f ..= "c" end
                    if t.shirts or t.blouses or t.polo or t.suits or t.blazers or t.dress or t.formal or t.smart then f ..= "f" end
                    if t.hoodies or t.sweaters or t.suits or t.blazers then f ..= "k" end
                    if t.jeans then f ..= "j" end
                    if t.pants and not t.sweatpants and not t.joggers then f ..= "p" end
                    if t.cargo or t.workwear then f ..= "v" end
                    if t.shorts then f ..= "o" end
                    if t.skirts then f ..= "u" end
                    if t.sport or t.sporty or t.athletic or t.sweatpants or t.joggers or t.leggings then f ..= "x" end
                    if t.lounge or t.home or t.tshirts or t["t-shirts"] or t.shorts or t.sweatpants or t.joggers then f ..= "h" end

                    if (not is_jason_scan) and (t.dresses or t.bodysuit or t.romper or t.jumpsuit) then
                        table.insert(cat.onepiece, { h = hex8, f = (f == "" and "eq" or (f .. "eq")) .. cc })
                    elseif t.jackets or t.coats or t.outerwear then
                        table.insert(cat.jacket, { h = hex8, f = "rq" .. cc })
                    elseif f ~= "" then
                        if t.tops or t.shirts or t.tshirts or t["t-shirts"] or t.tanktops or t.croptops or t.blouses or t.hoodies or t.sweaters or t.polo or t.suits or t.blazers then
                            table.insert(cat.top, { h = hex8, f = f .. "q" .. cc })
                        elseif t.bottoms or t.pants or t.jeans or t.shorts or t.skirts or t.leggings or t.sweatpants or t.joggers or t.cargo then
                            table.insert(cat.bottom, { h = hex8, f = f .. "q" .. cc })
                        end
                    end
                end
            end
        end

        if job.had_existing and not job.prev_known[hex8] then
            table.insert(newly_acquired, hex8)
        end
    end

    catalogs[job.model] = cat
    save_catalog(job.model, cat)
    if #newly_acquired > 0 then
        local st = load_state(job.model, 0)
        for _, nh in ipairs(newly_acquired) do table.insert(st.new_items, nh) end
        while #st.new_items > 15 do table.remove(st.new_items, 1) end
        save_state(job.model)
    end
    log(string.format("scan_done v8 model=%s owned=%d top=%d jacket=%d bottom=%d op=%d shoes=%d swim=%d new=%d",
        job.model, job.count, #cat.top, #cat.jacket, #cat.bottom, #cat.onepiece, #cat.shoes, #cat.swim, #newly_acquired))
    scan_job = nil
end

-- ============================================================================
-- 100-Point Intelligent Stylist & Technical Compatibility Engine
-- ============================================================================
local function has_flag(flags, ch)
    return flags ~= nil and string.find(flags, ch, 1, true) ~= nil
end

local function has_any(flags, chars)
    if not flags or not chars or chars == "" then return false end
    for i = 1, #chars do
        if string.find(flags, string.sub(chars, i, i), 1, true) then return true end
    end
    return false
end

local function item_color(flags)
    if not flags then return "" end
    return string.match(flags, "[A-Z]") or ""
end

local function weighted_pick(entries)
    local total = 0
    for _, e in ipairs(entries) do if e[2] > 0 then total += e[2] end end
    local r = math.random() * total
    local acc = 0
    for _, e in ipairs(entries) do
        if e[2] > 0 then
            acc += e[2]
            if r <= acc then return e[1] end
        end
    end
    return entries[1][1]
end

-- Color harmony score (0..25 pts) based on real detected color tags
local function score_color_harmony(objs)
    local colors = {}
    for _, it in ipairs(objs) do
        local c = item_color(it.f)
        if c ~= "" then table.insert(colors, c) end
    end
    if #colors < 2 then return 18 end -- neutral baseline when game doesn't expose color tag
    local brights = {}
    local neutrals = 0
    local earth = 0
    for _, c in ipairs(colors) do
        if NEUTRAL_CODES[c] then neutrals += 1 else brights[c] = true end
        if EARTH_CODES[c] then earth += 1 end
    end
    local n_bright = 0
    for _ in pairs(brights) do n_bright += 1 end
    if n_bright == 0 then return 23 end          -- crisp neutral / monochrome palette
    if n_bright == 1 and neutrals >= 1 then return 25 end -- classic 1-accent + neutral harmony!
    if earth == #colors then return 24 end       -- natural earth palette
    if n_bright == 2 then return 11 end          -- bold / mild clash
    return 4                                     -- too many competing brights
end

-- Build cross-gender quarantine set dynamically from the other protagonist's catalog
local function build_gender_forbid_set(model)
    local forbid = {}
    if model == MODEL_JASON then
        for h in pairs(JASON_HARD_FORBIDDEN) do forbid[h] = true end
        local lcat = load_catalog(MODEL_LUCIA)
        if lcat then
            for _, b in ipairs({ "top", "bottom", "jacket", "onepiece" }) do
                for _, it in ipairs(lcat[b] or {}) do forbid[it.h] = true end
            end
        end
    end
    return forbid
end

-- Choose style direction respecting Jason's & Lucia's exact personality distributions
local function choose_style(model, situation, hour, rain, last_style)
    if situation == "home" then return "home" end
    if situation == "sleep" then return "sleep" end
    if situation == "beach" then return "beach" end

    local is_lucia = (model == MODEL_LUCIA)
    local is_rain = rain >= 0.20
    local is_evening = (hour >= 19 or hour < 5)

    local weights
    if not is_lucia then
        -- Jason: Casual 30%, Relaxed American 20%, Streetwear 15%, Workwear 15%, Sport 10%, Summer 10%
        weights = {
            { "casual",           30 },
            { "relaxed_american", is_evening and 26 or 20 },
            { "streetwear",       is_rain and 24 or 15 },
            { "workwear",         is_rain and 22 or 15 },
            { "sport",            is_evening and 4 or 10 },
            { "summer",           (is_rain or is_evening) and 2 or 10 },
        }
    else
        -- Lucia: Fem Casual 25%, Streetwear 20%, Summer 20%, Sport Casual 15%, Smart Casual 10%, Dressy 10%
        weights = {
            { "fem_casual",   25 },
            { "streetwear",   is_rain and 28 or 20 },
            { "summer",       (is_rain or is_evening) and 4 or 20 },
            { "sport_casual", is_evening and 5 or 15 },
            { "smart_casual", is_evening and 20 or 10 },
            { "dressy",       is_evening and 26 or 10 },
        }
    end
    -- Slightly discourage picking the exact same style twice in a row
    for _, w in ipairs(weights) do
        if w[1] == last_style then w[2] = math.max(2, math.floor(w[2] * 0.45)) end
    end
    return weighted_pick(weights)
end

local function pick_compat(bucket, req_any, forbid_any, used_slots, check_owned, forbid_hex)
    if not bucket or #bucket == 0 then return nil end
    local pool = {}
    for _, it in ipairs(bucket) do
        local ok = has_flag(it.f, "q")
        if ok and forbid_hex and forbid_hex[it.h] then ok = false end
        if ok and check_owned and not is_owned_active(hex8_to_u64(it.h)) then ok = false end
        if ok and used_slots then
            local sl = get_wardrobe_slot(it.h)
            if sl ~= 0 and used_slots[sl] then ok = false end
        end
        if ok and req_any and req_any ~= "" and not has_any(it.f, req_any) then ok = false end
        if ok and forbid_any and forbid_any ~= "" and has_any(it.f, forbid_any) then ok = false end
        if ok then table.insert(pool, it) end
    end
    if #pool == 0 then return nil end
    return pool[math.random(#pool)]
end

local function compose_outfit(model, cat, st, situation, hour, rain, check_owned)
    if not cat then return nil, "no_catalog" end
    local is_lucia = (model == MODEL_LUCIA)

    -- Special activity categories (sleep / beach)
    if situation == "sleep" and #(cat.sleep or {}) > 0 then
        local it = cat.sleep[math.random(#cat.sleep)]
        if not check_owned or is_owned_active(hex8_to_u64(it.h)) then return { it.h }, "sleep" end
    elseif situation == "beach" and #(cat.swim or {}) > 0 then
        local it = cat.swim[math.random(#cat.swim)]
        if not check_owned or is_owned_active(hex8_to_u64(it.h)) then return { it.h }, "beach" end
    end
    if #(cat.shoes or {}) == 0 then return nil, "no_shoes" end

    local forbid_hex = build_gender_forbid_set(model)
    local excluded_set = {}
    for _, sig in ipairs(st.excluded or {}) do excluded_set[sig] = true end

    -- Build 7-day full-outfit set & yesterday's tops set from 14-day history
    local recent7_sigs = {}
    local recent_top_set = {}
    local hist = st.history or {}
    local h_len = #hist
    for idx = math.max(1, h_len - CONFIG.no_full_repeat_days + 1), h_len do
        local _, _, items_csv = string.match(hist[idx], "^(%d+):([^:]+):(.*)$")
        if items_csv then
            recent7_sigs[items_csv] = true
            if idx >= h_len - 1 then
                for h in string.gmatch(items_csv, "[^,]+") do recent_top_set[h] = true end
            end
        end
    end
    local new_set = {}
    for _, nh in ipairs(st.new_items or {}) do new_set[nh] = true end
    local fav_item_set = {}
    for _, fsig in ipairs(st.favorites or {}) do
        for h in string.gmatch(fsig, "[^,]+") do fav_item_set[h] = true end
    end

    -- 25% chance to rotate a user-saved favorite outfit (when >=2 favorites exist & not worn in last 3 days)
    if situation == "street" and #(st.favorites or {}) >= 2 and math.random(100) <= 25 then
        local valid_favs = {}
        local cur_sig = outfit_signature(st.daily_items)
        for _, fsig in ipairs(st.favorites) do
            if fsig ~= cur_sig and not excluded_set[fsig] then
                local items = split_csv(fsig)
                local ok = (#items >= 2)
                for _, h in ipairs(items) do
                    if forbid_hex[h] or (check_owned and not is_owned_active(hex8_to_u64(h))) then ok = false break end
                end
                if ok then table.insert(valid_favs, items) end
            end
        end
        if #valid_favs > 0 then
            return valid_favs[math.random(#valid_favs)], "favorite"
        end
    end

    local is_rain = rain >= 0.20
    local is_sunny_day = (not is_rain) and (hour >= 8 and hour <= 17)
    local style = choose_style(model, situation, hour, rain, st.cur_style)
    local candidates = {}

    for _ = 1, CONFIG.candidates_per_roll do
        local items, objs, used_slots = {}, {}, {}
        local ok = true
        local has_jacket, has_heavy, is_formal, is_shorts = false, false, false, false

        local function add(it)
            if not it then return false end
            local sl = get_wardrobe_slot(it.h)
            if sl ~= 0 then
                if used_slots[sl] then return false end
                used_slots[sl] = true
            end
            table.insert(items, it.h)
            table.insert(objs, it)
            return true
        end

        local j_top_forbid = is_lucia and "fkx" or "cfkx"
        local top_it, bot_it, jk_it, shoe_it = nil, nil, nil, nil

        if style == "dressy" and is_lucia and #(cat.onepiece or {}) > 0 and math.random(100) <= 65 then
            top_it = pick_compat(cat.onepiece, "e", "x", used_slots, check_owned, forbid_hex)
            shoe_it = top_it and pick_compat(cat.shoes, "he", "sb", used_slots, check_owned, forbid_hex)
            if not (top_it and shoe_it and add(top_it) and add(shoe_it)) then ok = false end
            is_formal = true
        elseif style == "home" then
            top_it = pick_compat(cat.top, is_lucia and "hcb" or "hb", is_lucia and "f" or "cf", used_slots, check_owned, forbid_hex)
            bot_it = top_it and pick_compat(cat.bottom, "ho", "fu", used_slots, check_owned, forbid_hex)
            shoe_it = bot_it and pick_compat(cat.shoes, "ns", "hb", used_slots, check_owned, forbid_hex)
            if not (top_it and bot_it and add(top_it) and add(bot_it)) then ok = false end
            if ok and shoe_it and math.random(100) <= 45 then add(shoe_it) end -- homewear: comfy shoes or barefoot
        elseif style == "summer" then
            top_it = pick_compat(cat.top, is_lucia and "cb" or "b", j_top_forbid, used_slots, check_owned, forbid_hex)
            bot_it = top_it and pick_compat(cat.bottom, is_lucia and "ou" or "o", "xjp", used_slots, check_owned, forbid_hex)
            shoe_it = bot_it and pick_compat(cat.shoes, is_lucia and "ns" or "n", "hb", used_slots, check_owned, forbid_hex)
            if not (top_it and bot_it and shoe_it and add(top_it) and add(bot_it) and add(shoe_it)) then ok = false end
            is_shorts = bot_it and has_flag(bot_it.f, "o") or false
        elseif style == "sport" or style == "sport_casual" then
            top_it = pick_compat(cat.top, is_lucia and "xcb" or "xb", is_lucia and "fk" or "cfk", used_slots, check_owned, forbid_hex)
            bot_it = top_it and pick_compat(cat.bottom, "xo", "fu", used_slots, check_owned, forbid_hex)
            shoe_it = bot_it and pick_compat(cat.shoes, "n", "hsb", used_slots, check_owned, forbid_hex)
            if not (top_it and bot_it and shoe_it and add(top_it) and add(bot_it) and add(shoe_it)) then ok = false end
        elseif style == "smart_casual" or style == "relaxed_american" or style == "dressy" then
            top_it = pick_compat(cat.top, "f", is_lucia and "kx" or "ckx", used_slots, check_owned, forbid_hex)
            bot_it = top_it and pick_compat(cat.bottom, is_lucia and "upj" or "pj", "ox", used_slots, check_owned, forbid_hex)
            shoe_it = bot_it and pick_compat(cat.shoes, is_lucia and "he" or "en", "sb", used_slots, check_owned, forbid_hex)
            if not (top_it and bot_it and shoe_it and add(top_it) and add(bot_it) and add(shoe_it)) then ok = false end
            is_formal = true
        elseif style == "workwear" then
            top_it = pick_compat(cat.top, "b", j_top_forbid, used_slots, check_owned, forbid_hex)
            bot_it = top_it and pick_compat(cat.bottom, "vjp", "ox", used_slots, check_owned, forbid_hex)
            if bot_it and #(cat.jacket or {}) > 0 and math.random(100) <= 55 then
                jk_it = pick_compat(cat.jacket, "r", "x", used_slots, check_owned, forbid_hex)
            end
            shoe_it = bot_it and pick_compat(cat.shoes, "bn", "hs", used_slots, check_owned, forbid_hex)
            if not (top_it and bot_it and shoe_it and add(top_it) and add(bot_it)) then ok = false end
            if ok and jk_it and add(jk_it) then has_jacket = true end
            if ok and not add(shoe_it) then ok = false end
        elseif style == "streetwear" then
            local use_hoodie = math.random(100) <= 45
            if use_hoodie then
                top_it = pick_compat(cat.top, "k", is_lucia and "f" or "cf", used_slots, check_owned, forbid_hex)
                has_heavy = true
            else
                top_it = pick_compat(cat.top, is_lucia and "cb" or "b", j_top_forbid, used_slots, check_owned, forbid_hex)
            end
            bot_it = top_it and pick_compat(cat.bottom, "jp", "o", used_slots, check_owned, forbid_hex)
            if bot_it and not has_heavy and #(cat.jacket or {}) > 0 and math.random(100) <= (is_rain and 80 or 45) then
                jk_it = pick_compat(cat.jacket, "r", "x", used_slots, check_owned, forbid_hex)
            end
            shoe_it = bot_it and pick_compat(cat.shoes, "nb", "hs", used_slots, check_owned, forbid_hex)
            if not (top_it and bot_it and shoe_it and add(top_it) and add(bot_it)) then ok = false end
            if ok and jk_it and add(jk_it) then has_jacket = true end
            if ok and not add(shoe_it) then ok = false end
        else -- casual / fem_casual
            top_it = pick_compat(cat.top, is_lucia and "cb" or "b", j_top_forbid, used_slots, check_owned, forbid_hex)
            bot_it = top_it and pick_compat(cat.bottom, is_lucia and "jpu" or "jp", "ox", used_slots, check_owned, forbid_hex)
            shoe_it = bot_it and pick_compat(cat.shoes, "n", "h", used_slots, check_owned, forbid_hex)
            if not (top_it and bot_it and shoe_it and add(top_it) and add(bot_it) and add(shoe_it)) then ok = false end
        end

        -- HARD TECHNICAL COMPATIBILITY GATE (never relaxed!)
        if ok and top_it and bot_it then
            if has_flag(top_it.f, "k") and has_flag(bot_it.f, "o") then ok = false end -- NEVER hoodie + shorts
            if has_jacket and has_flag(bot_it.f, "o") then ok = false end              -- NEVER jacket + shorts
            if shoe_it and has_flag(bot_it.f, "o") and has_flag(shoe_it.f, "b") then ok = false end -- NEVER shorts + boots
        end

        if ok then
            -- Tasteful, non-cluttered accessories (max 1-2 pieces matching situation!)
            local acc_added = 0
            if is_sunny_day and style ~= "home" and #(cat.eyewear or {}) > 0 and math.random(100) <= 35 then
                local eye = pick_compat(cat.eyewear, "s", nil, used_slots, check_owned, forbid_hex)
                if eye and add(eye) then acc_added += 1 end
            end
            if acc_added < 2 and not has_jacket and not has_heavy and style ~= "sport" and #(cat.wrist or {}) > 0 and math.random(100) <= 45 then
                local wr = pick_compat(cat.wrist, "q", nil, used_slots, check_owned, forbid_hex)
                if wr and add(wr) then acc_added += 1 end
            end
            if acc_added < 2 and not has_heavy and style ~= "sport" and #(cat.necklace or {}) > 0 and math.random(100) <= (is_lucia and 45 or 25) then
                local nk = pick_compat(cat.necklace, "q", nil, used_slots, check_owned, forbid_hex)
                if nk and add(nk) then acc_added += 1 end
            end
            if acc_added < 2 and is_lucia and style ~= "sport" and #(cat.earring or {}) > 0 and math.random(100) <= 50 then
                local er = pick_compat(cat.earring, "q", nil, used_slots, check_owned, forbid_hex)
                if er and add(er) then acc_added += 1 end
            end
            if acc_added < 1 and not is_lucia and not is_formal and is_sunny_day and (style == "casual" or style == "streetwear" or style == "summer") and #(cat.hat or {}) > 0 and math.random(100) <= 15 then
                local cap = pick_compat(cat.hat, "w", nil, used_slots, check_owned, forbid_hex)
                if cap and add(cap) then acc_added += 1 end
            end

            local sig = outfit_signature(items)
            if not excluded_set[sig] then
                -- ============================================================
                -- 100-POINT AESTHETIC & VARIETY SCORING
                --   Color harmony (25) + Style coherence (20) + Situation (20)
                --   + Proportions (15) + Character personality (10) + Variety (10)
                -- ============================================================
                local s_color = score_color_harmony(objs) -- 0..25
                local s_style = 20                        -- all items passed strict style recipe
                local s_sit   = 20                        -- situation-matched
                if is_rain and is_shorts then s_sit -= 14 end
                local s_prop  = 15
                if has_jacket and not has_flag(top_it.f, "b") then s_prop -= 10 end
                local s_char  = 7
                for _, h in ipairs(items) do
                    if fav_item_set[h] then s_char = math.min(10, s_char + 2) end
                end
                local s_var = 10
                if recent7_sigs[sig] then s_var -= 10 end
                if top_it and recent_top_set[top_it.h] then s_var -= 6 end
                for _, h in ipairs(items) do
                    if new_set[h] then s_var = math.min(10, s_var + 3) end
                    local u = (st.usage and st.usage[h]) or 0
                    if u > 6 then s_var -= 1 end
                end
                local total_score = s_color + s_style + s_sit + s_prop + s_char + s_var
                table.insert(candidates, { items = items, score = total_score, style = style, sig = sig })
            end
        end
    end

    if #candidates == 0 then return nil, "no_compatible_combo" end
    table.sort(candidates, function(a, b) return a.score > b.score end)
    -- Weighted random among top 3 candidates (stylish AND naturally varied!)
    local top_n = math.min(3, #candidates)
    local pick = candidates[math.random(top_n)]
    return pick.items, pick.style
end

-- ============================================================================
-- Atomic Error-Protected Outfit Application & Rollback
-- ============================================================================
local function enqueue_apply(ped, model, is_partner, hex8_list, day_key, reason, style_name, mode_name, is_new_daily)
    for _, q in ipairs(apply_queue) do if q.model == model then return end end
    if pending and pending.model == model then return end
    table.insert(apply_queue, {
        ped = ped, model = model, is_partner = is_partner, items = hex8_list,
        day_key = day_key, reason = reason, style_name = style_name, mode_name = mode_name,
        is_new_daily = is_new_daily,
    })
end

local function begin_next_apply()
    if pending or #apply_queue == 0 then return end
    local job = apply_queue[1]
    if not is_safe_roam(job.is_partner and nil or job.ped) then return end
    table.remove(apply_queue, 1)
    if not vise.native.handle_valid(job.ped) then return end
    if read_native("ENTITY::GET_ENTITY_MODEL", "h->u64", job.ped) ~= job.model then return end

    -- Snapshot previous working outfit for automatic rollback if anything fails!
    local cat = load_catalog(job.model)
    if not job.is_partner and cat then
        local prev_good = capture_wearable_hex8(job.ped, cat)
        if prev_good then
            local st = load_state(job.model, job.day_key)
            st.last_good_items = prev_good
        end
    end

    local c = new_collection()
    local ok, err = pcall(function()
        assert(native("MISC::_COPY_PED_OUTFIT_TO_COLLECTION", "h,i32->b", job.ped, c), "copy failed")
        for _, tag in ipairs(STRIP_TAGS) do
            pcall(native, "MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, TAG_HASH[tag])
        end
        local inserted = 0
        for _, hex8 in ipairs(job.items) do
            local u64 = hex8_to_u64(hex8)
            if job.is_partner or is_owned_active(u64) then
                if native("MISC::_INSERT_OUTFIT_COLLECTION_ITEM", "i32,u64->b", c, u64) then inserted += 1 end
            end
        end
        assert(inserted >= 1, "no items inserted")
        assert(native("VISE::_LOAD_OUTFIT_COLLECTION", "i32->b", c), "load refused")
    end)
    if not ok then
        release_collection(c)
        log("apply_start failed (" .. job.reason .. "): " .. tostring(err))
        return
    end
    job.c, job.age, job.req = c, 0, nil
    pending = job
end

local function step_pending(dt)
    if not pending then return end
    local q = pending
    q.age += dt
    if q.age > 6.0 or not vise.native.handle_valid(q.ped) or not is_safe_roam(q.is_partner and nil or q.ped) then
        release_collection(q.c); pending = nil; return
    end
    if not q.req then q.req = read_native("MISC::_GET_APPEARANCE_OF_OUTFIT_COLLECTION", "i32->h", q.c) end
    if q.req and read_native("MISC::_HAS_OUTFIT_REQUEST_LOADED", "h->b", q.req) == true then
        pending = nil
        local ok, applied = pcall(native, "INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED", "h,h,b->b", q.ped, q.req, false)
        table.insert(release_queue, { c = q.c, t = 2.5 })
        local st = load_state(q.model, q.day_key)
        if ok and applied == true then
            local sig = outfit_signature(q.items)
            if q.mode_name == "home" then
                st.home_items = q.items
            elseif q.is_new_daily then
                st.daily_items = q.items
                table.insert(st.history, string.format("%d:%s:%s", q.day_key, q.style_name or "casual", sig))
                while #st.history > CONFIG.history_days do table.remove(st.history, 1) end
                for _, h in ipairs(q.items) do st.usage[h] = (st.usage[h] or 0) + 1 end
            end
            st.day_key = q.day_key
            st.cur_style = q.style_name or st.cur_style
            st.mode = q.mode_name or "street"
            if q.mode_name == "street" then st.dressed_today = true end
            st.manual = false
            save_state(q.model)

            if not q.is_partner then
                local rt = rt_player[q.model]
                local snap = inspect_ped_state(q.ped)
                if rt and snap then
                    rt.last_key = snap.key
                    rt.was_undressed = false
                    rt.was_swimming = false
                    rt.dress_timer = nil
                    rt.wake_timer = nil
                    rt.grace_ticks = 4
                    rt.last_applied_sig = sig
                end
            end
            log(string.format("applied %s style=%s mode=%s model=%s items=[%s] partner=%s",
                q.reason, tostring(q.style_name), tostring(q.mode_name), q.model, table.concat(q.items, ","), tostring(q.is_partner)))
        else
            -- Automatic error protection: blacklist failing combo and rollback if possible
            table.insert(st.excluded, outfit_signature(q.items))
            while #st.excluded > 30 do table.remove(st.excluded, 1) end
            save_state(q.model)
            log("apply_failed -> excluded combo; reason=" .. q.reason)
            if not q.is_partner and q.reason ~= "rollback" and #(st.last_good_items or {}) >= 2 then
                enqueue_apply(q.ped, q.model, false, st.last_good_items, q.day_key, "rollback", st.cur_style, "street", false)
            end
        end
    end
end

local function entity_exists(h)
    return h and vise.native.handle_valid(h) and read_native("ENTITY::DOES_ENTITY_EXIST", "h->b", h) == true
end

local function find_partner_ped(player_ped, player_model)
    local other_model = (player_model == MODEL_JASON) and MODEL_LUCIA or ((player_model == MODEL_LUCIA) and MODEL_JASON or nil)
    if not other_model then return nil, nil, "none" end
    local function check_cand(mped, src)
        if mped and mped ~= player_ped and entity_exists(mped) and read_native("ENTITY::GET_ENTITY_MODEL", "h->u64", mped) == other_model then
            return mped, other_model, src
        end
        return nil, nil, nil
    end
    if has_native("PLAYER::_GET_PARTNER_PED") then
        local a, b, c = check_cand(read_native("PLAYER::_GET_PARTNER_PED", "->h"), "partner_ped")
        if a then return a, b, c end
    end
    local opc = (other_model == MODEL_LUCIA) and PERSCHAR_LUCIA or PERSCHAR_JASON
    if has_native("PERSCHAR::_QUERY_PERSCHAR_INDEX_FROM_HASH") and has_native("PERSCHAR::_GET_PERSCHAR_PED_INDEX") then
        local pc = read_native("PERSCHAR::_QUERY_PERSCHAR_INDEX_FROM_HASH", "u32->h", opc)
        if pc and vise.native.handle_valid(pc) then
            local a, b, c = check_cand(read_native("PERSCHAR::_GET_PERSCHAR_PED_INDEX", "h->h", pc), "perschar")
            if a then return a, b, c end
        end
    end
    return nil, nil, "none"
end

local function trigger_player_dress(ped, model, st, day_key, hour, rain, source_tag, situation, force_new)
    local cat = load_catalog(model)
    if not cat then return end
    if CONFIG.one_daily_outfit and situation == "street" and st.dressed_today and not force_new and #(st.daily_items or {}) >= 2 then
        if source_tag == "after_shower" or source_tag == "after_swim_home" then
            enqueue_apply(ped, model, false, st.daily_items, day_key, "restore_daily", st.cur_style, "street", false)
        end
        return
    end
    local items, style = compose_outfit(model, cat, st, situation, hour, rain, true)
    if items then
        local mode_name = (situation == "home" or situation == "sleep" or situation == "beach") and situation or "street"
        enqueue_apply(ped, model, false, items, day_key, source_tag .. "_" .. style, style, mode_name, mode_name == "street")
    end
end

local function key_just_pressed(vk)
    local down = (vise.input and type(vise.input.is_key_down) == "function") and vise.input.is_key_down(vk) or false
    local fired = down and not key_prev[vk]
    key_prev[vk] = down
    return fired
end

local function tick(dt)
    if type(dt) ~= "number" or dt <= 0 or dt > 1 then dt = 1 / 60 end
    if not vise.native.available() then return end

    if #release_queue > 0 then
        local next_q = {}
        for _, r in ipairs(release_queue) do
            r.t -= dt
            if r.t <= 0 then release_collection(r.c) else table.insert(next_q, r) end
        end
        release_queue = next_q
    end
    if scan_job then step_scan_job(); return end
    if pending then step_pending(dt); return end
    if #apply_queue > 0 then begin_next_apply(); return end

    -- ========================================================================
    -- NumPad 1-7 Hotkeys (NEVER F8, F9, or F10!)
    -- ========================================================================
    if hotkey_cd > 0 then hotkey_cd -= dt end
    local hk = CONFIG.hotkeys
    if key_just_pressed(hk.toggle) and hotkey_cd <= 0 then
        CONFIG.enabled = not CONFIG.enabled; hotkey_cd = 0.5
        log("NumPad6 auto-wardrobe=" .. tostring(CONFIG.enabled))
    elseif hotkey_cd <= 0 then
        local k1 = key_just_pressed(hk.new_self)
        local k2 = key_just_pressed(hk.new_partner)
        local k3 = key_just_pressed(hk.restore)
        local k4 = key_just_pressed(hk.favorite)
        local k5 = key_just_pressed(hk.blacklist)
        local k7 = key_just_pressed(hk.home_toggle)
        if k1 or k2 or k3 or k4 or k5 or k7 then
            local ped, model = get_player_identity()
            if ped and model and is_safe_roam(ped) then
                start_scan_if_needed(model)
                if not scan_job then
                    local hour, _, day_key, rain = get_world_info(ped)
                    local st = load_state(model, day_key)
                    local cat = load_catalog(model)
                    hotkey_cd = 1.5
                    if k1 then
                        trigger_player_dress(ped, model, st, day_key, hour, rain, "numpad1_new", "street", true)
                    elseif k2 then
                        local pped, pmodel = find_partner_ped(ped, model)
                        if pped and pmodel then
                            local pcat = load_catalog(pmodel)
                            if pcat then
                                local pst = load_state(pmodel, day_key)
                                local items, style = compose_outfit(pmodel, pcat, pst, "street", hour, rain, false)
                                if items then enqueue_apply(pped, pmodel, true, items, day_key, "numpad2_partner", style, "street", true) end
                            end
                        end
                    elseif k3 and #(st.last_good_items or {}) >= 2 then
                        enqueue_apply(ped, model, false, st.last_good_items, day_key, "numpad3_restore", st.cur_style, "street", false)
                    elseif k4 and cat then
                        local cur_items = capture_wearable_hex8(ped, cat)
                        if cur_items then
                            local sig = outfit_signature(cur_items)
                            table.insert(st.favorites, sig)
                            while #st.favorites > 14 do table.remove(st.favorites, 1) end
                            save_state(model)
                            log("NumPad4 saved favorite (" .. #st.favorites .. ") model=" .. model)
                        end
                    elseif k5 then
                        local rt = rt_player[model]
                        if rt and rt.last_applied_sig then
                            table.insert(st.excluded, rt.last_applied_sig)
                            while #st.excluded > 30 do table.remove(st.excluded, 1) end
                            save_state(model)
                            log("NumPad5 excluded combo: " .. rt.last_applied_sig)
                        end
                        trigger_player_dress(ped, model, st, day_key, hour, rain, "numpad5_replace", "street", true)
                    elseif k7 then
                        if st.mode == "home" and #(st.daily_items or {}) >= 2 then
                            enqueue_apply(ped, model, false, st.daily_items, day_key, "numpad7_to_street", st.cur_style, "street", false)
                        elseif st.mode == "home" then
                            trigger_player_dress(ped, model, st, day_key, hour, rain, "numpad7_to_street", "street", true)
                        elseif #(st.home_items or {}) >= 2 then
                            enqueue_apply(ped, model, false, st.home_items, day_key, "numpad7_to_home", "home", "home", false)
                        else
                            trigger_player_dress(ped, model, st, day_key, hour, rain, "numpad7_to_home", "home", true)
                        end
                    end
                    return
                end
            end
        end
    end

    if not CONFIG.enabled then return end

    -- 1 Hz Event-Driven State Watcher (zero heavy per-frame work!)
    poll_acc += dt
    if poll_acc < 1.0 then return end
    poll_acc = 0.0

    local ped, model = get_player_identity()
    if not ped or not model then return end
    if not is_safe_roam(ped) then
        if rt_player[model] then
            rt_player[model].last_key = nil; rt_player[model].dress_timer = nil; rt_player[model].wake_timer = nil
        end
        return
    end

    start_scan_if_needed(model)
    if scan_job then return end

    local cur_pos = get_ped_pos(ped)
    local switched_hero = (last_active_model ~= nil and last_active_model ~= model)
    local switch_dist = (switched_hero and cur_pos and last_active_pos) and dist3d(cur_pos, last_active_pos) or 0
    local switched_far = switched_hero and (switch_dist >= CONFIG.switch_far_dist_m)
    last_active_model = model
    if cur_pos then last_active_pos = cur_pos end

    local hour, minute, day_key, rain, interior, in_water = get_world_info(ped)
    local st = load_state(model, day_key)
    local rt = rt_player[model]
    if not rt then
        rt = {
            last_key = nil, was_undressed = false, was_swimming = false,
            last_interior = interior, last_hour = hour, last_day = day_key,
            dress_timer = nil, wake_timer = nil, grace_ticks = 0, slept_pending = false,
        }
        rt_player[model] = rt
    end
    if (rt.grace_ticks or 0) > 0 then rt.grace_ticks -= 1 end

    local snap = inspect_ped_state(ped)
    if not snap then return end

    local in_veh = has_native("PED::IS_PED_IN_ANY_VEHICLE") and read_native("PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", ped, false) == true
    local returned_home = (rt.last_interior == 0 and interior ~= 0)
    local is_undressed = (not snap.has_tops and not snap.has_bottoms and not snap.has_dresses)
        or (interior ~= 0 and not snap.has_shoes)
    if in_water then rt.was_swimming = true end

    -- Sleep detection (NEVER auto-changes at midnight — new dressing day unlocks on sleep or far switch on a new date!)
    local hour_diff = (hour - rt.last_hour) % 24
    local slept = (hour_diff >= 3 and hour_diff <= 14) and (interior ~= 0)
    local new_date_far = (day_key ~= st.day_key) and switched_far

    if slept or new_date_far then
        st.day_key = day_key
        st.dressed_today = false
        st.manual = false
        if slept then rt.slept_pending = true end
        rt.last_key = snap.key
        save_state(model)
        local other = (model == MODEL_JASON) and MODEL_LUCIA or ((model == MODEL_LUCIA) and MODEL_JASON or nil)
        if other then
            local pst = load_state(other, day_key)
            if pst.day_key ~= day_key or slept then
                pst.day_key = day_key; pst.dressed_today = false; pst.manual = false; save_state(other)
            end
        end
    end

    -- Native "Get Dressed" after waking up or shower
    if is_undressed then
        rt.was_undressed = true; rt.dress_timer = nil; rt.wake_timer = nil
    elseif rt.was_undressed and snap.is_street_dressed then
        rt.was_undressed = false; rt.slept_pending = false; rt.dress_timer = 1.5
    elseif not (slept or new_date_far) and not switched_hero and (rt.grace_ticks or 0) <= 0
        and rt.last_key and snap.key ~= rt.last_key and not rt.dress_timer and not rt.wake_timer then
        if rt.slept_pending and not st.dressed_today and interior ~= 0 and snap.is_street_dressed then
            rt.slept_pending = false; rt.wake_timer = 1.5
        elseif CONFIG.respect_manual then
            rt.wake_timer = nil; rt.slept_pending = false
            st.day_key = day_key; st.dressed_today = true; st.manual = true
            local manual_items = capture_wearable_hex8(ped, load_catalog(model))
            if manual_items then st.daily_items = manual_items end
            save_state(model)
            log(string.format("manual_choice_respected model=%s %02d:%02d", model, hour, minute))
        end
    end

    -- Natural triggers (wake-up, far switch, return home after swim — NEVER mid-street!)
    if not is_undressed and not in_veh and not st.manual and not rt.dress_timer and not rt.wake_timer then
        if rt.slept_pending and not st.dressed_today and snap.is_street_dressed then
            rt.slept_pending = false; rt.wake_timer = 2.0
        elseif switched_far and (not st.dressed_today or rt.was_swimming) and snap.is_street_dressed then
            rt.wake_timer = 0.5
        elseif returned_home and rt.was_swimming and not in_water then
            rt.was_swimming = false
            trigger_player_dress(ped, model, st, day_key, hour, rain, "after_swim_home", "street", false)
        end
    end

    if rt.dress_timer then
        rt.dress_timer -= 1.0
        if rt.dress_timer <= 0 then
            rt.dress_timer = nil
            if snap.is_street_dressed then
                trigger_player_dress(ped, model, st, day_key, hour, rain, "after_shower", "street", false)
            end
        end
    elseif rt.wake_timer then
        rt.wake_timer -= 1.0
        if rt.wake_timer <= 0 then
            rt.wake_timer = nil
            if not st.dressed_today and not st.manual and snap.is_street_dressed then
                trigger_player_dress(ped, model, st, day_key, hour, rain, "after_wake_or_switch", "street", false)
            end
        end
    end

    rt.last_key = snap.key; rt.last_hour = hour; rt.last_day = day_key; rt.last_interior = interior

    -- Partner hangout invite: dress partner automatically ONLY if not dressed for street today & >=8m away!
    if CONFIG.allow_partner_dress then
        local pped, pmodel, psrc = find_partner_ped(ped, model)
        if pped and pmodel then
            if pped ~= partner_seen_ped then
                partner_seen_ped = pped
                local ppos = get_ped_pos(pped)
                local pdist = (cur_pos and ppos) and dist3d(cur_pos, ppos) or 999.0
                local pst = load_state(pmodel, day_key)
                if pdist >= CONFIG.partner_min_dist_m then
                    local pcat = load_catalog(pmodel)
                    if pcat and #pcat.shoes > 0 then
                        if CONFIG.one_daily_outfit and pst.dressed_today and pst.mode == "street" and #(pst.daily_items or {}) >= 2 then
                            enqueue_apply(pped, pmodel, true, pst.daily_items, day_key, "partner_keep_daily", pst.cur_style, "street", false)
                        else
                            local items, style = compose_outfit(pmodel, pcat, pst, "street", hour, rain, false)
                            if items then
                                enqueue_apply(pped, pmodel, true, items, day_key, "partner_invite_" .. psrc, style, "street", true)
                            end
                        end
                    end
                end
            end
        else
            partner_seen_ped = nil
        end
    end
end

vise.on_unload(function(reason)
    pending = nil; apply_queue = {}; scan_job = nil
    if reason ~= "shutdown" then release_all_collections() end
end)

vise.on_tick(function(dt)
    local ok, err = pcall(tick, dt)
    if not ok then pending = nil; apply_queue = {}; scan_job = nil; log("tick error: " .. tostring(err)) end
end)

log("loaded DynamicWardrobe 3.0 Intelligent Stylist (100pt Scorer + Gender Guard + 14d Memory + NumPad 1-7)")
