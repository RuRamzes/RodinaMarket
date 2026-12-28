script_name("RMarket Mobile")
script_version("2.8")

require 'lib.moonloader'
require 'RakLua'
local Dependencies = {
    imgui = require 'mimgui',
    ffi = require 'ffi',
    encoding = require 'encoding',
    fa = require 'fAwesome6',
    lfs = require 'lfs',
    cjson = require 'cjson',
    raknet = require 'lib.samp.raknet',
    events = require 'lib.samp.events',
    bit = require 'bit',
    effil = require 'effil'
}
Dependencies.encoding.default = 'CP1251'
Dependencies.u8 = Dependencies.encoding.UTF8

local Settings = {
    auto_name = false,
    shop_name = "Rodina Market",
    api_key = "",
    api_region = "nl",
    theme = "dark",
    auto_pr = { active = false, items = {} },
    win_w_percent = 0.90,
    win_h_percent = 0.90,
    ui_scale = 1.0
}

local State = {
    update = { available = false, version = "", url = "", text = "" },
    stats_requested = false,
    silent_stats = false,
    pending_nickname_bind_check = false,
    pending_test_tg = nil,
    auto_pr = {
        global_cooldown = 0,
        last_vr_time = 0,
        vr_cooldown = 301,
        vr_cursor = 1,
        other_cursor = 1,
        pending_vr_response = false,
        vr_stage = 0,
        last_vr_idx = nil,
        last_vr_item = nil,
        last_vr_prev_next_send = 0,
        last_vr_prev_cursor = 1,
        last_vr_attempt_time = 0
    },
    inventory_scan = { active = false, stage = "" },
    selling = { active = false, stage = "", current_idx = 1, total = 0, current_item = nil, available_items = {}, last_packet_time = 0 },
    buying = { active = false, stage = "", current_idx = 1, total = 0, current_item = nil },
    recent_transactions = {},
    shop_copy = { active = false, kind = "buy", target_type = 10, slots = {}, max_slot = nil, last_packet_at = 0, opened = false, owner = "", started_at = 0, closed_after_data = false },
    notify_queue = {},
    notify_sending = false,
    show_db_modal = false,
    pending_scan_after_db = false,
    is_downloading_db = false,
    is_downloading_prices = false,
    is_terminating = false,
    last_inventory_scan_time = 0,
    last_disconnect_notif_time = 0,
    last_gamestate = -1,
    is_currently_disconnected = false,
    last_manual_buy_seller = nil,
    payday = { active = false, timer = 0, data = {} }
}
local ApiState = {
    key_valid = false,
    key_checked = false,
    token_state = "missing",
    checking = false,
    vip_checking_in_progress = false,
    vip_check_attempts = 0,
    last_check = 0,
    is_vip = false,
    server_vip_verified = false,
    vip_verified_nick = nil,
    vip_validated_at = 0,
    vip_days = 0,
    vip_months = 1,
    vip_expire = 0,
    vip_users_cache = {},
    authenticated_loads_started = false,
    pending_manual_price_download = false
}
local StateMarket = {
    is_loading = false,
    shops_list = {},
    selected_shop = nil,
    gps_active = false,
    gps_target = nil,
    current_server_id = "Unknown",
    server_filter_idx = 0,
    category_filter = 1,
    shop_items_filter = 1,
    search_cache_key = nil,
    request_id = 0,
    loaded_snapshot_id = 0,
    loaded_snapshot_time = 0,
    loaded_snapshot_epoch = "",
    request_started_at = 0,
    loading_started_at = 0,
    loading_stage = "idle",
    loading_response_bytes = 0,
    request_silent = true,
    last_error = nil,
    refresh_failures = 0,
    next_auto_refresh_at = 0,
    last_fetch = 0,
    online_count = 0
}
local StateArbitrage = {
    is_loading = false,
    list = {},
    last_fetch = 0,
    last_error = nil,
    sub_tab = 1,
    tax_pct = 8,
    sort_mode = 1,
    blacklist = {},
    search_buf = Dependencies.ffi.new('char[128]')
}
local Marketplace = {
    enabled = false,
    owner_name = nil,
    current_shop_owner = nil,
    current_shop_id = -1,
    waiting_for_owner_id = false,
    last_updated_type = nil,
    last_packet_time = 0,
    remote_shop_items = {},
    username = "",
    server_id = "Unknown",
    session_token = "",
    lavka_uid = 0,
    sell = {},
    buy = {},
    sell_seen = false,
    buy_seen = false,
    is_cleared = true,
    publish_sell = false,
    publish_buy = false,
    dirty = false,
    sync_queued_at = 0,
    last_sync = 0,
    last_ping = 0,
    sync_interval = 45,
    ping_interval = 45,
    sync_in_progress = false,
    clear_pending = nil,
    clear_in_progress = false,
    clear_retry_at = 0,
    pending_cef = {}
}
local CloudSync = {
    needs_push = false,
    is_syncing = false,
    last_push = 0,
    status = "synced"
}
local Tasks = {
    list = {}
}
local cfg_modal = {
    active = false,
    item = nil,
    index = nil,
    is_sell = false,
    target_table = nil,
    buf_price = Dependencies.ffi.new('char[32]'),
    buf_amount = Dependencies.ffi.new('char[32]')
}
local touch_state = {
    start_pos = Dependencies.imgui.ImVec2(0, 0),
    is_dragging = false,
    col = 0,
    threshold = 10.0
}
local ui_cache_sell = { query = nil, items = {}, index = nil }
local ui_cache_buy = { query = nil, items = {}, index = nil }
local LogsState = {
    cached_income = 0,
    cached_expense = 0,
    today = { earned = 0, spent = 0, trades = 0, date = "" },
    logs_dates_cache = {},
    logs_current_date_idx = 0,
    current_view_logs = {}
}
local log_filters = {
    show_sales = Dependencies.imgui.new.bool(true),
    show_purchases = Dependencies.imgui.new.bool(true)
}
local THEMES = {
    light = {
        bg_main          = Dependencies.imgui.ImVec4(0.945, 0.961, 0.976, 1.00),
        bg_secondary     = Dependencies.imgui.ImVec4(1.000, 1.000, 1.000, 1.00),
        bg_tertiary      = Dependencies.imgui.ImVec4(0.902, 0.925, 0.953, 1.00),
        bg_card_alt      = Dependencies.imgui.ImVec4(0.973, 0.980, 0.988, 1.00),
        accent_primary   = Dependencies.imgui.ImVec4(0.145, 0.388, 0.922, 1.00),
        accent_success   = Dependencies.imgui.ImVec4(0.086, 0.639, 0.290, 1.00),
        accent_danger    = Dependencies.imgui.ImVec4(0.863, 0.149, 0.149, 1.00),
        accent_warning   = Dependencies.imgui.ImVec4(0.851, 0.467, 0.024, 1.00),
        text_primary     = Dependencies.imgui.ImVec4(0.059, 0.090, 0.165, 1.00),
        text_secondary   = Dependencies.imgui.ImVec4(0.392, 0.455, 0.545, 1.00),
        text_hint        = Dependencies.imgui.ImVec4(0.580, 0.639, 0.722, 1.00),
        text_on_accent   = Dependencies.imgui.ImVec4(1.000, 1.000, 1.000, 1.00),
        border           = Dependencies.imgui.ImVec4(0.796, 0.835, 0.882, 0.90),
        badge_sell_bg    = Dependencies.imgui.ImVec4(0.996, 0.886, 0.886, 1.00),
        badge_buy_bg     = Dependencies.imgui.ImVec4(0.863, 0.988, 0.906, 1.00),
        badge_info_bg    = Dependencies.imgui.ImVec4(0.859, 0.918, 0.996, 1.00)
    },
    dark = {
        bg_main          = Dependencies.imgui.ImVec4(0.059, 0.078, 0.098, 1.00),
        bg_secondary     = Dependencies.imgui.ImVec4(0.090, 0.122, 0.149, 1.00),
        bg_tertiary      = Dependencies.imgui.ImVec4(0.129, 0.173, 0.212, 1.00),
        bg_card_alt      = Dependencies.imgui.ImVec4(0.110, 0.145, 0.180, 1.00),
        accent_primary   = Dependencies.imgui.ImVec4(0.231, 0.510, 0.965, 1.00),
        accent_success   = Dependencies.imgui.ImVec4(0.133, 0.773, 0.369, 1.00),
        accent_danger    = Dependencies.imgui.ImVec4(0.937, 0.267, 0.267, 1.00),
        accent_warning   = Dependencies.imgui.ImVec4(0.961, 0.620, 0.043, 1.00),
        text_primary     = Dependencies.imgui.ImVec4(0.945, 0.961, 0.976, 1.00),
        text_secondary   = Dependencies.imgui.ImVec4(0.580, 0.639, 0.722, 1.00),
        text_hint        = Dependencies.imgui.ImVec4(0.392, 0.455, 0.545, 1.00),
        text_on_accent   = Dependencies.imgui.ImVec4(1.000, 1.000, 1.000, 1.00),
        border           = Dependencies.imgui.ImVec4(0.720, 0.840, 0.830, 0.16),
        badge_sell_bg    = Dependencies.imgui.ImVec4(0.937, 0.267, 0.267, 0.18),
        badge_buy_bg     = Dependencies.imgui.ImVec4(0.133, 0.773, 0.369, 0.18),
        badge_info_bg    = Dependencies.imgui.ImVec4(0.231, 0.510, 0.965, 0.18)
    }
}
local THEME = {}
local function syncThemePalette(update_style)
    local palette = THEMES[Settings.theme == "light" and "light" or "dark"]
    for k, v in pairs(palette) do THEME[k] = v end
    if update_style then
        local style = Dependencies.imgui.GetStyle()
        style.Colors[Dependencies.imgui.Col.WindowBg]             = THEME.bg_main
        style.Colors[Dependencies.imgui.Col.ChildBg]              = THEME.bg_secondary
        style.Colors[Dependencies.imgui.Col.PopupBg]              = THEME.bg_secondary
        style.Colors[Dependencies.imgui.Col.Text]                 = THEME.text_primary
        style.Colors[Dependencies.imgui.Col.TextDisabled]         = THEME.text_secondary
        style.Colors[Dependencies.imgui.Col.Border]               = THEME.border
        style.Colors[Dependencies.imgui.Col.ScrollbarBg]          = Dependencies.imgui.ImVec4(0, 0, 0, 0)
        style.Colors[Dependencies.imgui.Col.ScrollbarGrab]        = THEME.bg_tertiary
        style.Colors[Dependencies.imgui.Col.ScrollbarGrabHovered] = THEME.accent_primary
        style.Colors[Dependencies.imgui.Col.ScrollbarGrabActive]  = THEME.accent_primary
        style.Colors[Dependencies.imgui.Col.FrameBg]              = THEME.bg_tertiary
        style.Colors[Dependencies.imgui.Col.FrameBgHovered]       = THEME.bg_tertiary
        style.Colors[Dependencies.imgui.Col.FrameBgActive]        = THEME.bg_tertiary
        style.Colors[Dependencies.imgui.Col.CheckMark]            = THEME.accent_primary
    end
end
syncThemePalette(false)
local SmartSearch = {}
local UI = {
    force_alt_sync_frames = 0,
    scale = 1.0,
    win_state = Dependencies.imgui.new.bool(false),
    active_tab = 1,
    active_sub_tab = 1,
    player_nickname = "",
    show_update_window = Dependencies.imgui.new.bool(false),
    pr_buffers = {},
    pr_delay_buffers = {},
    search_buf_sell = Dependencies.ffi.new('char[128]'),
    search_buf_buy = Dependencies.ffi.new('char[128]'),
    search_buf_market = Dependencies.ffi.new('char[128]'),
    search_focus_requested = false,
    unknown_server_warning_shown = false,
    undo_stack = {},
    undo_timer = 0,
    font_main = nil,
    font_fa = nil,
    font_fa_large = nil,
    inv_items = {},
    db_items = {},
    item_names = {},
    config_sell = nil,
    config_buy = nil,
    average_prices = nil,
    loaded_sets = nil,
    b_auto_name = nil,
    b_show_hud = nil,
    b_show_float = nil,
    buf_shop_name = nil,
    buf_api_key = nil,
    sl_delay = nil,
    is_checking_remote = false,
    LOWERCASE_MAP = {},
    hud_anim = { e = 0, s = 0 },
    hud_expanded = false,
    hud_dragged = false,
    float_btn_dragged = false,
    player_nickname_rus = "",
    account_id = 0,
    item_names_reversed = {},
    average_prices_by_id = {},
    daily_prices = {},
    market_search_results_buy = {},
    market_search_results_sell = {},
    ROOT_DIR = getWorkingDirectory() .. '/RMarket/',
    UPDATE_MANIFEST_URL = "https://raw.githubusercontent.com/RuRamzes/RodinaMarket/refs/heads/main/update.json",
    ITEM_PREFIXES = {
    "Улучшение оружия", "Унив. тюнинг", "Виз. тюнинг", "Тех. тюнинг", "Авто. номер",
    "Аксессуар", "Сертификат", "Приманка", "Саженец", "Улучшение",
    "Винила", "Объект", "Одежда", "Телефон", "Урожай", "Чертёж",
    "Предмет", "Актер", "Ларец", "Рыба", "Семя", "Туша", "Шкура", "Ящик"
    },
    RODINA_SERVERS_DATA = {
    { id = "Central",   name = "Центральный", ip = "185.169.134.163", port = "7777", domain = "central.rodina-rp.com" },
    { id = "Southern",  name = "Южный",       ip = "185.169.134.60",  port = "8904", domain = "southern.rodina-rp.com" },
    { id = "Northern",  name = "Северный",    ip = "185.169.134.62",  port = "8904", domain = "northern.rodina-rp.com" },
    { id = "Eastern",   name = "Восточный",   ip = "185.169.134.108", port = "7777", domain = "eastern.rodina-rp.com" },
    { id = "Western",   name = "Западный",    ip = "80.66.71.85",     port = "7777", domain = "western.rodina-rp.com" },
    { id = "Primorsky", name = "Приморский",  ip = "80.66.82.58",     port = "7777", domain = "primorsky.rodina-rp.com" },
    { id = "Federal",   name = "Федеральный", ip = "80.66.82.55",     port = "7777", domain = "federal.rodina-rp.com" },
    { id = "Moscow",    name = "Москва",      ip = "80.66.82.25",     port = "7777", domain = "moscow.rodina-rp.com" },
    { id = "SPB",       name = "Санкт-Петербург", ip = "80.66.82.213", port = "7777", domain = "spb.rodina-rp.com" }
    },
    LAYOUT_MAP = {
    ["q"]="й", ["w"]="ц", ["e"]="у", ["r"]="к", ["t"]="е", ["y"]="н", ["u"]="г", ["i"]="ш", ["o"]="щ", ["p"]="з", ["["]="х", ["]"]="ъ",
    ["a"]="ф", ["s"]="ы", ["d"]="в", ["f"]="а", ["g"]="п", ["h"]="р", ["j"]="о", ["k"]="л", ["l"]="д", [";"]="ж", ["'"]="э",
    ["z"]="я", ["x"]="ч", ["c"]="с", ["v"]="м", ["b"]="и", ["n"]="т", ["m"]="ь", [","]="б", ["."]="ю", ["`"]="ё"
    }
}
local function D(value)
    return value * UI.scale
end
local function Touch(value)
    return D(math.max(48.0, value))
end
UI.PATH_INV = UI.ROOT_DIR .. 'mobile_inv.json'
UI.PATH_CEF_CACHE = UI.ROOT_DIR .. 'cef_slots_cache.json'
UI.PATH_DB = UI.ROOT_DIR .. 'mobile_buyable.json'
UI.PATH_NAMES = UI.ROOT_DIR .. 'data/items_db.json'
UI.PATH_CFG_SELL = UI.ROOT_DIR .. 'config_sell.json'
UI.PATH_CFG_BUY = UI.ROOT_DIR .. 'config_buy.json'
UI.PATH_SETTINGS = UI.ROOT_DIR .. 'settings.json'
UI.PATH_LOGS = UI.ROOT_DIR .. 'logs/'
UI.PATH_PRICES = UI.ROOT_DIR .. 'average_prices.json'
UI.PATH_DAILY_PRICES = UI.ROOT_DIR .. 'daily_prices.json'
UI.PATH_PRICE_META = UI.ROOT_DIR .. 'price_update_meta.json'
UI.PATH_SESSION = UI.ROOT_DIR .. 'session.json'
UI.PATH_LIVE_SHOP = UI.ROOT_DIR .. 'live_shop_state.json'
UI.PATH_VIP_CACHE = UI.ROOT_DIR .. 'vips.json'
UI.PATH_ARB_BLACKLIST = UI.ROOT_DIR .. 'arb_blacklist.json'

function Tasks.add(name, code, wait_time)
    local cur_time = os.clock() * 1000
    local w_time = tonumber(wait_time) or 0
    for i = 1, #Tasks.list do
        local t = Tasks.list[i]
        if t.name == name then
            t.code = code
            t.start_time = cur_time
            t.wait_time = w_time
            t.dead = false
            return
        end
    end
    table.insert(Tasks.list, {
        name = name,
        code = code,
        start_time = cur_time,
        wait_time = w_time,
        dead = false
    })
end

function Tasks.remove_by_name(name)
    for i = 1, #Tasks.list do
        if Tasks.list[i].name == name then
            Tasks.list[i].dead = true
            return
        end
    end
end

function Tasks.process()
    if #Tasks.list == 0 then return end
    local current_time = os.clock() * 1000
    local i = 1
    while i <= #Tasks.list do
        local task = Tasks.list[i]
        if task.dead then
            table.remove(Tasks.list, i)
        elseif current_time >= (task.start_time + task.wait_time) then
            table.remove(Tasks.list, i)
            pcall(task.code)
        else
            i = i + 1
        end
    end
end

local MarketConfig = {
    HOST = "https://103.102.228.105",
    RU_HOST = "https://185.233.200.58"
}

local SHA256_K = {
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
}

local function sha256_raw(msg)
    local bit = Dependencies.bit
    msg = tostring(msg or "")
    local len = #msg
    local bit_len = len * 8
    local pad_len = 64 - ((len + 9) % 64)
    if pad_len == 64 then pad_len = 0 end
    local hi = math.floor(bit_len / 4294967296)
    local lo = bit_len % 4294967296
    local padded = msg .. "\128" .. string.rep("\0", pad_len) .. string.char(
        bit.band(bit.rshift(hi, 24), 255), bit.band(bit.rshift(hi, 16), 255),
        bit.band(bit.rshift(hi, 8), 255), bit.band(hi, 255),
        bit.band(bit.rshift(lo, 24), 255), bit.band(bit.rshift(lo, 16), 255),
        bit.band(bit.rshift(lo, 8), 255), bit.band(lo, 255)
    )
    local h1, h2, h3, h4, h5, h6, h7, h8 =
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
        0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
    local w = {}
    for offset = 1, #padded, 64 do
        for i = 1, 16 do
            local b = offset + (i - 1) * 4
            local b1, b2, b3, b4 = padded:byte(b, b + 3)
            w[i] = ((b1 * 16777216) + (b2 * 65536) + (b3 * 256) + b4) % 4294967296
        end
        for i = 17, 64 do
            local w15 = w[i - 15]
            local w2 = w[i - 2]
            local s0 = bit.bxor(bit.ror(w15, 7), bit.ror(w15, 18), bit.rshift(w15, 3)) % 4294967296
            local s1 = bit.bxor(bit.ror(w2, 17), bit.ror(w2, 19), bit.rshift(w2, 10)) % 4294967296
            w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % 4294967296
        end
        local a, b, c, d, e, f, g, h = h1, h2, h3, h4, h5, h6, h7, h8
        for i = 1, 64 do
            local s1 = bit.bxor(bit.ror(e, 6), bit.ror(e, 11), bit.ror(e, 25)) % 4294967296
            local ch = bit.bxor(bit.band(e, f), bit.band(bit.bnot(e), g)) % 4294967296
            local t1 = (h + s1 + ch + SHA256_K[i] + w[i]) % 4294967296
            local s0 = bit.bxor(bit.ror(a, 2), bit.ror(a, 13), bit.ror(a, 22)) % 4294967296
            local maj = bit.bxor(bit.band(a, b), bit.band(a, c), bit.band(b, c)) % 4294967296
            local t2 = (s0 + maj) % 4294967296
            h = g
            g = f
            f = e
            e = (d + t1) % 4294967296
            d = c
            c = b
            b = a
            a = (t1 + t2) % 4294967296
        end
        h1 = (h1 + a) % 4294967296
        h2 = (h2 + b) % 4294967296
        h3 = (h3 + c) % 4294967296
        h4 = (h4 + d) % 4294967296
        h5 = (h5 + e) % 4294967296
        h6 = (h6 + f) % 4294967296
        h7 = (h7 + g) % 4294967296
        h8 = (h8 + h) % 4294967296
    end
    local out = {}
    local hs = { h1, h2, h3, h4, h5, h6, h7, h8 }
    for i = 1, 8 do
        local v = hs[i]
        out[i] = string.char(
            bit.band(bit.rshift(v, 24), 255),
            bit.band(bit.rshift(v, 16), 255),
            bit.band(bit.rshift(v, 8), 255),
            bit.band(v, 255)
        )
    end
    return table.concat(out)
end

local function hmac_sha256(key, msg)
    local bit = Dependencies.bit
    key = tostring(key or "")
    msg = tostring(msg or "")
    if #key > 64 then key = sha256_raw(key) end
    if #key < 64 then key = key .. string.rep("\0", 64 - #key) end
    local ipad, opad = {}, {}
    for i = 1, 64 do
        local kb = key:byte(i)
        ipad[i] = string.char(bit.bxor(kb, 0x36))
        opad[i] = string.char(bit.bxor(kb, 0x5c))
    end
    local inner = sha256_raw(table.concat(ipad) .. msg)
    local outer = sha256_raw(table.concat(opad) .. inner)
    local hex = {}
    for i = 1, #outer do
        hex[i] = string.format("%02x", outer:byte(i))
    end
    return table.concat(hex)
end

local HttpManager = {
    _threads = {},
    _queue = {},
    _request_counter = 0,
    _max_parallel = 5,
    _max_regular_parallel = 4,
    _max_queue_size = 32,
    _poll_interval_ms = 50,
    _default_timeout_s = 10,
    _hosts = {
        { base = MarketConfig.HOST, header = "103.102.228.105", region = "nl" },
        { base = MarketConfig.RU_HOST, header = "185.233.200.58", region = "ru" }
    },
    _region_status = {nl = {}, ru = {}},
    _region_pending = nil,
    _fail_streak = { [1] = 0, [2] = 0 },
    _cooldown_until = { [1] = 0, [2] = 0 }
}

local function _httpWorker(method, full_url, req_data, headers_packed, timeout_s, verify_ssl, pkg_path, pkg_cpath)
    if pkg_path and pkg_path ~= '' then package.path = pkg_path end
    if pkg_cpath and pkg_cpath ~= '' then package.cpath = pkg_cpath end
    local headers = {}
    if type(headers_packed) == 'string' and headers_packed ~= '' then
        for entry in headers_packed:gmatch("([^\2]+)") do
            local k, v = entry:match("^([^\1]+)\1(.*)$")
            if k then headers[k] = v end
        end
    end
    local req_args = {
        headers = headers,
        timeout = tonumber(timeout_s) or 15
    }
    req_args.verify = verify_ssl == true
    if type(req_data) == 'string' and req_data ~= '' then
        req_args.data = req_data
    end
    local ok_load, requests = pcall(require, 'requests')
    if ok_load and requests and type(requests.request) == 'function' then
        local ok_call, response = pcall(requests.request, method, full_url, req_args)
        if ok_call and type(response) == 'table' and tonumber(response.status_code) and tonumber(response.status_code) > 0 then
            return true, {
                status_code = tonumber(response.status_code) or 0,
                text = tostring(response.text or '')
            }
        end
    end
    if verify_ssl then return false, 'verified_https_request_failed' end
    local is_https = tostring(full_url):sub(1, 8):lower() == "https://"
    local ok_ltn12, ltn12 = pcall(require, 'ltn12')
    local ok_proto, proto = pcall(require, is_https and 'ssl.https' or 'socket.http')
    if ok_ltn12 and ltn12 and ok_proto and proto then
        proto.TIMEOUT = tonumber(timeout_s) or 15
        local resp_chunks = {}
        local req_tbl = {
            url = full_url,
            method = method,
            headers = headers,
            sink = ltn12.sink.table(resp_chunks)
        }
        if is_https then
            req_tbl.verify = verify_ssl and "peer" or "none"
        end
        if type(req_data) == 'string' and req_data ~= '' then
            req_tbl.headers["Content-Length"] = tostring(#req_data)
            req_tbl.source = ltn12.source.string(req_data)
        end
        local ok_req, res_ok, code = pcall(proto.request, req_tbl)
        if ok_req and res_ok and tonumber(code) then
            return true, {
                status_code = tonumber(code) or 0,
                text = table.concat(resp_chunks)
            }
        end
        return false, tostring(code or res_ok or 'http_request_failed')
    end
    return false, 'requests_module_unavailable'
end

function HttpManager._buildUrl(raw_url, host_index, external)
    if external then return tostring(raw_url or '') end
    local path = tostring(raw_url or '')
    if path:match("^https?://") then
        path = path:gsub("^https?://[^/]+", "")
    end
    if path == "" then path = "/" end
    if path:sub(1, 1) ~= "/" then path = "/" .. path end
    local host = HttpManager._hosts[tonumber(host_index) or 1] or HttpManager._hosts[1]
    local pathname = path:match("^[^?]*") or path
    if pathname == "/data" or pathname:sub(1, 6) == "/data/"
        or (host_index == 2 and pathname == "/readyz") then
        return host.base .. path
    end
    if pathname ~= "/node-api" and pathname:sub(1, 10) ~= "/node-api/" then
        path = "/node-api" .. path
    end
    return host.base .. path
end

function HttpManager._countActive()
    local count = 0
    for _ in pairs(HttpManager._threads) do count = count + 1 end
    return count
end

function HttpManager._releaseSlot(request_id, reason)
    local entry = HttpManager._threads[request_id]
    if not entry then return end
    HttpManager._threads[request_id] = nil
    if entry.thread then
        pcall(function() entry.thread:cancel(0) end)
    end
    if reason and entry.reject then
        pcall(entry.reject, reason)
    end
end

function HttpManager._drainQueue()
    if #HttpManager._queue == 0 then return end
    local active_count = HttpManager._countActive()
    local next_req = HttpManager._queue[1]
    if active_count >= HttpManager._max_parallel then return end
    if next_req and not next_req.priority and active_count >= HttpManager._max_regular_parallel then return end
    next_req = table.remove(HttpManager._queue, 1)
    if next_req then
        HttpManager._spawn(next_req)
    end
end

function HttpManager.getPreferredHostIndex()
    local preferred = Settings.api_region == "ru" and 2 or 1
    local alternate = preferred == 1 and 2 or 1
    local now = os.time()
    if now < (HttpManager._cooldown_until[preferred] or 0)
        and now >= (HttpManager._cooldown_until[alternate] or 0) then
        return alternate
    end
    return preferred
end

function HttpManager.applyAutoRegionSwitch(new_region)
    if new_region ~= "nl" and new_region ~= "ru" then return end
    if Settings.api_region == new_region or HttpManager._region_pending then return end
    local previous = Settings.api_region
    Settings.api_region = new_region
    if not State.is_terminating then
        saveJsonFile(UI.PATH_SETTINGS, Settings)
    end
    print("[RMarketAPI] auto-switch route=" .. tostring(previous) .. " -> " .. tostring(new_region))
    if isTokenPresent() and not ApiState.key_valid then
        ensureKeyVerified(true)
    end
end

function HttpManager.evaluateAutoRegion()
    if HttpManager._region_pending then return end
    local cur = Settings.api_region == "ru" and "ru" or "nl"
    local alt = cur == "ru" and "nl" or "ru"
    local cur_st = HttpManager._region_status[cur]
    local alt_st = HttpManager._region_status[alt]
    local now = os.time()
    if cur_st.ok == false and alt_st.ok == true
        and (now - (cur_st.checked_at or 0)) < 90
        and (now - (alt_st.checked_at or 0)) < 90 then
        HttpManager.applyAutoRegionSwitch(alt)
    end
end

function HttpManager._onHostSuccess(host_index, req)
    local idx = tonumber(host_index)
    if not idx or (idx ~= 1 and idx ~= 2) then return end
    if req and req.external then return end
    local region = idx == 2 and "ru" or "nl"
    HttpManager._fail_streak[idx] = 0
    HttpManager._cooldown_until[idx] = 0
    HttpManager._region_status[region].ok = true
    HttpManager._region_status[region].message = "OK"
    HttpManager._region_status[region].checked_at = os.time()
    if req and not req.region_probe then
        local other_idx = idx == 1 and 2 or 1
        local now = os.time()
        if req.failover_tried or (Settings.api_region ~= region and now < (HttpManager._cooldown_until[other_idx] or 0)) then
            HttpManager.applyAutoRegionSwitch(region)
        end
    end
end

function HttpManager._onHostFailure(host_index, req, reason)
    local idx = tonumber(host_index)
    if not idx or (idx ~= 1 and idx ~= 2) then return end
    if req and req.external then return end
    local region = idx == 2 and "ru" or "nl"
    HttpManager._fail_streak[idx] = (HttpManager._fail_streak[idx] or 0) + 1
    if HttpManager._fail_streak[idx] >= 2 or (req and not req.region_probe) then
        HttpManager._cooldown_until[idx] = os.time() + 120
    end
    HttpManager._region_status[region].ok = false
    if reason and reason ~= "" then
        HttpManager._region_status[region].message = tostring(reason)
    end
    HttpManager._region_status[region].checked_at = os.time()
end

function HttpManager._fallbackRequest(req, request_id, reason)
    if not req or req.external or req.region_probe or req.failover_tried then
        return false
    end
    local failed_host = tonumber(req.host_index) or HttpManager.getPreferredHostIndex()
    local next_host = failed_host == 1 and 2 or 1
    req.failover_tried = true
    req.host_index = next_host
    if req.priority then
        table.insert(HttpManager._queue, 1, req)
    else
        table.insert(HttpManager._queue, req)
    end
    return true
end

function HttpManager._spawn(req)
    HttpManager._request_counter = HttpManager._request_counter + 1
    local request_id = "req_" .. HttpManager._request_counter
    local host_index = tonumber(req.host_index) or 1
    local host = HttpManager._hosts[host_index] or HttpManager._hosts[1]
    local full_url = HttpManager._buildUrl(req.url, host_index, req.external)

    local req_args = {}
    for key, value in pairs(req.args or {}) do
        req_args[key] = value
    end
    local request_headers = {}
    for key, value in pairs(req_args.headers or {}) do
        request_headers[key] = value
    end
    if not req.external then
        for key in pairs(request_headers) do
            if type(key) == "string" and key:lower() == "host" then request_headers[key] = nil end
        end
        request_headers["Host"] = host.header
    end
    local verify_ssl = not req.external or req_args.verify == true
    local timeout_s = tonumber(req_args.timeout) or HttpManager._default_timeout_s
    local hard_timeout_s = tonumber(req_args.hard_timeout) or (timeout_s + 6)
    local req_data = req_args.data ~= nil and tostring(req_args.data) or ""
    local header_pairs = {}
    for key, value in pairs(request_headers) do
        header_pairs[#header_pairs + 1] = tostring(key) .. "\1" .. tostring(value)
    end
    local headers_packed = table.concat(header_pairs, "\2")

    local ok_spawn, thread = pcall(function()
        return Dependencies.effil.thread(_httpWorker)(req.method, full_url, req_data, headers_packed, timeout_s, verify_ssl, package.path, package.cpath)
    end)

    if not ok_spawn or not thread then
        HttpManager._onHostFailure(host_index, req, "thread_spawn_error")
        local retrying = HttpManager._fallbackRequest(req, request_id, "thread_spawn_error")
        if not retrying and req.reject then pcall(req.reject, "thread_spawn_error") end
        if #HttpManager._queue > 0 then
            Tasks.add("http_drain_retry", HttpManager._drainQueue, 500)
        end
        return
    end

    HttpManager._threads[request_id] = {
        thread = thread,
        method = req.method,
        started_at = os.time(),
        hard_timeout = hard_timeout_s,
        req = req,
        host_index = host_index,
        request_id = request_id,
        resolve = req.resolve,
        reject = req.reject
    }

    Tasks.add("http_poll_" .. request_id, function()
        HttpManager._poll(request_id)
    end, HttpManager._poll_interval_ms)
end

function HttpManager._fallback(entry, reason)
    if not entry or not entry.req then return false end
    return HttpManager._fallbackRequest(entry.req, entry.request_id, reason)
end

function HttpManager._poll(request_id)
    local entry = HttpManager._threads[request_id]
    if not entry then return end

    if State.is_terminating then
        HttpManager._releaseSlot(request_id, "shutdown")
        HttpManager._drainQueue()
        return
    end

    local ok_status, status, err = pcall(function()
        return entry.thread:status()
    end)

    if not ok_status or err then
        local reason = tostring(err or "thread_error")
        HttpManager._onHostFailure(entry.host_index, entry.req, reason)
        HttpManager._releaseSlot(request_id)
        if not HttpManager._fallback(entry, reason) then
            if entry.reject then pcall(entry.reject, reason) end
        end
        HttpManager._drainQueue()
        return
    end

    if status == 'completed' then
        HttpManager._threads[request_id] = nil
        local ok_get, success, result = pcall(function()
            local a, b = entry.thread:get()
            return a, b
        end)
        if not ok_get then
            HttpManager._onHostFailure(entry.host_index, entry.req, "deserialize_error")
            if not HttpManager._fallback(entry, "deserialize_error") then
                if entry.reject then pcall(entry.reject, "deserialize_error") end
            end
        elseif success then
            local status_code = tonumber(result.status_code) or 0
            if status_code == 0 or status_code >= 500 then
                local http_reason = "HTTP " .. tostring(status_code)
                HttpManager._onHostFailure(entry.host_index, entry.req, http_reason)
                if not HttpManager._fallback(entry, http_reason) then
                    if entry.resolve then
                        local callback_ok = pcall(entry.resolve, result)
                        if not callback_ok and entry.reject then
                            pcall(entry.reject, "response_callback_failed")
                        end
                    end
                end
            else
                HttpManager._onHostSuccess(entry.host_index, entry.req)
                if entry.resolve then
                    local callback_ok = pcall(entry.resolve, result)
                    if not callback_ok and entry.reject then
                        pcall(entry.reject, "response_callback_failed")
                    end
                end
            end
        else
            local fail_reason = tostring(result or "request_failed")
            HttpManager._onHostFailure(entry.host_index, entry.req, fail_reason)
            if not HttpManager._fallback(entry, fail_reason) then
                if entry.reject then pcall(entry.reject, result or "request_failed") end
            end
        end
        HttpManager._drainQueue()
        return
    end

    if status == 'canceled' then
        HttpManager._onHostFailure(entry.host_index, entry.req, "canceled")
        HttpManager._releaseSlot(request_id)
        if not HttpManager._fallback(entry, "canceled") then
            if entry.reject then pcall(entry.reject, "canceled") end
        end
        HttpManager._drainQueue()
        return
    end

    if status ~= 'running' and status ~= 'paused' then
        local reason = "thread_status_" .. tostring(status)
        HttpManager._onHostFailure(entry.host_index, entry.req, reason)
        HttpManager._releaseSlot(request_id)
        if not HttpManager._fallback(entry, reason) then
            if entry.reject then pcall(entry.reject, reason) end
        end
        HttpManager._drainQueue()
        return
    end

    if os.time() - entry.started_at > entry.hard_timeout then
        HttpManager._onHostFailure(entry.host_index, entry.req, "timeout")
        HttpManager._releaseSlot(request_id)
        if not HttpManager._fallback(entry, "timeout") then
            if entry.reject then pcall(entry.reject, "timeout") end
        end
        HttpManager._drainQueue()
        return
    end

    Tasks.add("http_poll_" .. request_id, function()
        HttpManager._poll(request_id)
    end, HttpManager._poll_interval_ms)
end

function HttpManager.request(method, url, args, resolve, reject, priority, host_index, external)
    if not url or url == "" then
        if reject then pcall(reject, "empty_url") end
        return
    end
    if State.is_terminating then return end

    local is_external = external == true or (args and args.external == true) or false
    local probe = not is_external and args and args.region_probe == true
    local selected = HttpManager.getPreferredHostIndex()
    if probe and (host_index == 1 or host_index == 2) then selected = host_index end
    local req = {
        method = method or "GET",
        url = url,
        args = args or {},
        resolve = resolve or function() end,
        reject = reject or function() end,
        priority = priority == true,
        host_index = selected,
        external = is_external,
        region_probe = probe == true,
        failover_tried = false
    }

    local active_count = HttpManager._countActive()
    if active_count < HttpManager._max_parallel and (req.priority or active_count < HttpManager._max_regular_parallel) then
        HttpManager._spawn(req)
    else
        if #HttpManager._queue >= HttpManager._max_queue_size then
            pcall(req.reject, "queue_overflow")
            return
        end
        if req.priority then
            table.insert(HttpManager._queue, 1, req)
        else
            table.insert(HttpManager._queue, req)
        end
    end
end

function HttpManager.shutdown()
    for _, entry in pairs(HttpManager._threads) do
        if entry.thread then
            pcall(function() entry.thread:cancel(0) end)
        end
    end
    HttpManager._threads = {}
    HttpManager._queue = {}
end

local function isUTF8(str)
    if type(str) ~= 'string' then return false end
    if not str:find("[\128-\255]") then return false end
    local i, len = 1, #str
    local has_multibyte = false
    while i <= len do
        local b = str:byte(i)
        if b >= 0x80 then
            has_multibyte = true
            if b >= 0xC2 and b <= 0xDF then
                if i + 1 > len then return false end
                local b2 = str:byte(i + 1)
                if b2 < 0x80 or b2 > 0xBF then return false end
                i = i + 2
            elseif b >= 0xE0 and b <= 0xEF then
                if i + 2 > len then return false end
                local b2, b3 = str:byte(i + 1), str:byte(i + 2)
                if b2 < 0x80 or b2 > 0xBF or b3 < 0x80 or b3 > 0xBF then return false end
                i = i + 3
            elseif b >= 0xF0 and b <= 0xF4 then
                if i + 3 > len then return false end
                local b2, b3, b4 = str:byte(i + 1), str:byte(i + 2), str:byte(i + 3)
                if b2 < 0x80 or b2 > 0xBF or b3 < 0x80 or b3 > 0xBF or b4 < 0x80 or b4 > 0xBF then return false end
                i = i + 4
            else
                return false
            end
        else
            i = i + 1
        end
    end
    return has_multibyte
end

local function ensureUTF8(val)
    if type(val) == 'string' then
        if not val:find("[\128-\255]") then return val end
        if not isUTF8(val) then
            local ok, res = pcall(Dependencies.u8.encode, Dependencies.u8, val)
            if ok and res then return res end
        end
        return val
    end
    if type(val) == 'table' then
        local res = {}
        for k, v in pairs(val) do res[ensureUTF8(k)] = ensureUTF8(v) end
        return res
    end
    return val
end

local UTF8_EXTRA_MAP = {
    [0x0401] = 168,
    [0x0451] = 184,
    [0x0404] = 170,
    [0x0454] = 186,
    [0x0406] = 178,
    [0x0456] = 179,
    [0x0407] = 175,
    [0x0457] = 191,
    [0x0490] = 165,
    [0x0491] = 180,
    [0x2116] = 185,
    [0x2013] = 150,
    [0x2014] = 151,
    [0x2018] = 145,
    [0x2019] = 146,
    [0x201C] = 147,
    [0x201D] = 148,
    [0x201E] = 132,
    [0x2026] = 133,
    [0x00AB] = 171,
    [0x00BB] = 187
}

local function utf8ToCp1251Fast(str)
    if type(str) ~= 'string' or not str:find("[\128-\255]") then return str end
    local out = {}
    local i, len = 1, #str
    while i <= len do
        local b1 = str:byte(i)
        if b1 < 0x80 then
            out[#out + 1] = string.char(b1)
            i = i + 1
        elseif b1 >= 0xC2 and b1 <= 0xDF and i + 1 <= len then
            local b2 = str:byte(i + 1)
            if b2 >= 0x80 and b2 <= 0xBF then
                local cp = (b1 - 0xC0) * 64 + (b2 - 0x80)
                if cp >= 0x0410 and cp <= 0x044F then
                    out[#out + 1] = string.char(cp - 0x0410 + 192)
                elseif UTF8_EXTRA_MAP[cp] then
                    out[#out + 1] = string.char(UTF8_EXTRA_MAP[cp])
                else
                    out[#out + 1] = "?"
                end
                i = i + 2
            else
                return str
            end
        elseif b1 >= 0xE0 and b1 <= 0xEF and i + 2 <= len then
            local b2, b3 = str:byte(i + 1, i + 2)
            if b2 >= 0x80 and b2 <= 0xBF and b3 >= 0x80 and b3 <= 0xBF then
                local cp = ((b1 - 0xE0) * 4096) + ((b2 - 0x80) * 64) + (b3 - 0x80)
                if UTF8_EXTRA_MAP[cp] then
                    out[#out + 1] = string.char(UTF8_EXTRA_MAP[cp])
                else
                    out[#out + 1] = "?"
                end
                i = i + 3
            else
                return str
            end
        elseif b1 >= 0xF0 and b1 <= 0xF4 and i + 3 <= len then
            i = i + 4
        else
            return str
        end
    end
    return table.concat(out)
end

local function ensureCP1251(val)
    if val == Dependencies.cjson.null then return nil end
    if type(val) == 'string' then
        return utf8ToCp1251Fast(val)
    end
    if type(val) == 'table' then
        local res = {}
        for k, v in pairs(val) do
            local nk = ensureCP1251(k)
            if nk ~= nil then res[nk] = ensureCP1251(v) end
        end
        return res
    end
    return val
end

function apiEncodeJson(tbl)
    return Dependencies.cjson.encode(ensureUTF8(tbl))
end

function apiDecodeJson(str)
    if type(str) ~= "string" or str == "" then return nil end
    local ok, parsed = pcall(Dependencies.cjson.decode, str)
    if ok and parsed ~= nil then return ensureCP1251(parsed) end
    return nil
end

function url_encode(str)
    if str then
        str = tostring(str):gsub("\n", "\r\n")
        str = str:gsub("([^%w %-%_%.%~])", function(c)
            return string.format("%%%02X", string.byte(c))
        end)
        str = str:gsub(" ", "+")
    end
    return str or ""
end

function onScriptTerminate(script, quit)
    if script ~= thisScript() then return end
    State.is_terminating = true
    if UI.hud005Stop then pcall(UI.hud005Stop) end
    HttpManager.shutdown()
    if quit then
        sendDisconnectNotification("Выход из игры (/q) или Краш клиента")
    end
end

function normalizeApiToken(token)
    return tostring(token or ""):gsub("[%s%c]+", "")
end

function isTokenPresent()
    return Settings and type(Settings.api_key) == "string" and #normalizeApiToken(Settings.api_key) >= 16
end

function isTokenVerified()
    return isTokenPresent() and type(ApiState) == "table" and ApiState.key_valid == true
end

function isVerifiedVip()
    if not ApiState.server_vip_verified or not ApiState.is_vip then return false end
    if not isTokenPresent() then
        ApiState.is_vip = false
        ApiState.server_vip_verified = false
        return false
    end
    local current_nick = getSafeLocalNickname()
    local current_time = os.time()
    if not ApiState.vip_expire or ApiState.vip_expire <= 0 or current_time >= ApiState.vip_expire then
        ApiState.is_vip = false
        ApiState.server_vip_verified = false
        return false
    end
    if not current_nick or current_nick == "Unknown Player" or current_nick ~= ApiState.vip_verified_nick then
        if not ApiState.vip_checking_in_progress then
            checkVipStatus(Settings.api_key, 0)
        end
    end
    if not ApiState.vip_validated_at or (current_time - ApiState.vip_validated_at > 1800) then
        if not ApiState.vip_checking_in_progress then
            checkVipStatus(Settings.api_key, 0)
        end
    end
    return true
end

function getSafeLocalNickname()
    local live_nick = nil
    if type(isSampAvailable) == "function" and isSampAvailable() then
        pcall(function()
            local res, my_id = sampGetPlayerIdByCharHandle(PLAYER_PED)
            if res and my_id and my_id >= 0 then
                local n = sampGetPlayerNickname(my_id)
                if type(n) == "string" and #n >= 3 and #n <= 24 and not n:find("^Player_%d+$") and n ~= "Unknown" then
                    live_nick = n
                end
            end
        end)
    end
    if live_nick then
        if UI.player_nickname ~= live_nick then
            UI.player_nickname = live_nick
        end
        if Settings and Settings.last_nickname ~= live_nick then
            Settings.last_nickname = live_nick
            if not State.is_terminating then
                saveJsonFile(UI.PATH_SETTINGS, Settings)
            end
        end
        return live_nick:gsub("_", " ")
    end
    local nick = UI.player_nickname
    if (not nick or nick == "") and Settings and Settings.last_nickname then
        nick = Settings.last_nickname
    end
    if nick and nick ~= "" then
        return nick:gsub("_", " ")
    end
    return "Unknown Player"
end

function handleUnauthorizedResponse()
    if not isTokenPresent() then
        ApiState.key_valid = false
        ApiState.token_state = "missing"
        ApiState.authenticated_loads_started = false
        return
    end
    local now = os.time()
    if (now - (ApiState.last_unauth_recheck or 0)) < 15 then return end
    ApiState.last_unauth_recheck = now
    ApiState.key_valid = false
    ApiState.authenticated_loads_started = false
    ApiState.token_state = "checking"
    ensureKeyVerified(true)
end

function signedRequest(method, url, payload_table, callback, opts)
    if not isTokenVerified() and not (opts and opts.allow_unverified) then
        if callback then pcall(callback, 401, "") end
        return
    end
    local user_token = normalizeApiToken(Settings and Settings.api_key)
    local json_body = ""
    if method == "POST" then
        if type(payload_table) == "string" then
            local ok, parsed = pcall(Dependencies.cjson.decode, payload_table)
            if ok and type(parsed) == "table" then
                json_body = apiEncodeJson(parsed)
            else
                json_body = payload_table
            end
        elseif type(payload_table) == "table" then
            json_body = apiEncodeJson(payload_table)
        else
            json_body = "{}"
        end
    end
    local ts = tostring(os.time())
    local nonce = string.format("%x%x%x", os.time(), math.floor(os.clock() * 1000), math.random(10000, 99999))
    local headers = {
        ["Content-Type"] = "application/json"
    }
    if user_token ~= "" then
        headers["X-Auth-Key"] = user_token
        headers["X-Timestamp"] = ts
        headers["X-Nonce"] = nonce
        headers["X-Signature"] = hmac_sha256(user_token .. ":rmarket_v2_salt", ts .. ":" .. nonce .. ":" .. json_body)
    end
    local req_args = {
        headers = headers
    }
    if method == "POST" then
        req_args.data = json_body
    end
    if opts and opts.timeout then
        req_args.timeout = opts.timeout
    end
    HttpManager.request(
        method or "GET",
        url,
        req_args,
        function(res)
            if callback then pcall(callback, tonumber(res.status_code) or 0, tostring(res.text or "")) end
        end,
        function()
            if callback then pcall(callback, 0, "") end
        end,
        opts and opts.priority == true
    )
end

function apiKeyCheckFailure(message, options, callback, token_state)
    ApiState.checking = false
    ApiState.checking_started_at = 0
    ApiState.key_checked = true
    ApiState.last_check = os.time()
    ApiState.key_valid = false
    ApiState.token_state = token_state or "invalid"
    ApiState.last_error_msg = tostring(message or "")
    if not (options and options.silent) then
        sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}" .. tostring(message), -1)
    end
    if callback then callback(false, tostring(message)) end
end

function executeTestTgRequest(token, callback, options, attempt)
    token = normalizeApiToken(token)
    if token ~= normalizeApiToken(Settings.api_key) then
        ApiState.checking = false
        ApiState.checking_started_at = 0
        return
    end
    attempt = tonumber(attempt) or 1
    ApiState.checking = true
    ApiState.checking_started_at = os.time()
    local current_nick = getSafeLocalNickname()
    local payload = {
        secret_key = token,
        nickname = current_nick,
        account_id = tonumber(UI.account_id) or 0
    }
    local function handleResponse(status, body)
        ApiState.checking = false
        ApiState.checking_started_at = 0
        if token ~= normalizeApiToken(Settings.api_key) then
            if isTokenPresent() then ensureKeyVerified(true) end
            return
        end
        if status == 200 and body ~= "" then
            local data = apiDecodeJson(body)
            if data and data.status == "success" then
                ApiState.key_checked = true
                ApiState.last_check = os.time()
                ApiState.key_valid = true
                ApiState.token_state = "valid"
                ApiState.last_error_msg = nil
                ApiState.auto_bind_tried_token = token
                ApiState.is_vip = data.is_vip == true
                ApiState.server_vip_verified = data.is_vip == true
                ApiState.vip_verified_nick = current_nick
                ApiState.vip_validated_at = os.time()
                ApiState.vip_months = tonumber(data.vip_months) or 1
                ApiState.vip_expire = tonumber(data.expire_ts) or 0
                saveJsonFile(UI.PATH_SETTINGS, Settings)
                if not (options and options.silent) then
                    local bind_msg = (tonumber(UI.account_id) or 0) > 0 and ("ID: " .. tostring(UI.account_id)) or ("Ник: " .. current_nick)
                    sampAddChatMessage("{5CB85C}[RMarket] {FFFFFF}Ключ подтвержден! Привязано к " .. bind_msg, -1)
                end
                startAuthenticatedDataLoads()
                checkVipStatus(token, 0, true)
                if not ApiState.cloud_pulled then
                    ApiState.cloud_pulled = true
                    api_PullConfigsFromCloud(token)
                end
                if callback then callback(true, data) end
                return
            end
            apiKeyCheckFailure((data and data.message) or "Ошибка ответа сервера", options, callback, "invalid")
        elseif status == 400 then
            apiKeyCheckFailure("Ключ выглядит неполным. Скопируйте его заново из профиля бота.", options, callback, "invalid")
        elseif status == 403 then
            local err_data = apiDecodeJson(body)
            local msg = (err_data and err_data.code == "KEY_BLOCKED")
                and "Ключ заблокирован. Обратитесь в поддержку."
                or "Ключ не найден. Откройте профиль бота и скопируйте его заново."
            apiKeyCheckFailure(msg, options, callback, "invalid")
        elseif status == 409 then
            local err_data = apiDecodeJson(body)
            local msg = (err_data and err_data.code == "ACCOUNT_LOCKED")
                and "Привязка аккаунта заблокирована. Обратитесь в поддержку."
                or "Этот ключ уже привязан к другому игровому аккаунту."
            apiKeyCheckFailure(msg, options, callback, "invalid")
        elseif status == 429 then
            apiKeyCheckFailure("Слишком много попыток. Подождите минуту и повторите.", options, callback, "error")
        elseif status >= 500 or status == 0 then
            if attempt < 3 then
                ApiState.checking = true
                ApiState.checking_started_at = os.time()
                Tasks.add("key_verify_retry", function()
                    if token == normalizeApiToken(Settings.api_key) then
                        executeTestTgRequest(token, callback, options, attempt + 1)
                    else
                        ApiState.checking = false
                        ApiState.checking_started_at = 0
                    end
                end, 500 * attempt)
                return
            end
            apiKeyCheckFailure("Нет связи с сервером. Проверьте интернет и повторите.", options, callback, "error")
        else
            apiKeyCheckFailure("HTTP " .. tostring(status), options, callback, "error")
        end
    end

    HttpManager.request(
        "POST",
        "/node-api/test_tg",
        {
            headers = { ["Content-Type"] = "application/json" },
            data = apiEncodeJson(payload)
        },
        function(res)
            handleResponse(tonumber(res.status_code) or 0, tostring(res.text or ""))
        end,
        function()
            handleResponse(0, "")
        end,
        true
    )
end

function checkApiKey(token, callback, options)
    options = options or {}
    token = normalizeApiToken(token)
    if #token < 16 then
        ApiState.checking = false
        ApiState.checking_started_at = 0
        ApiState.key_valid = false
        ApiState.key_checked = true
        ApiState.token_state = "missing"
        ApiState.last_error_msg = nil
        if callback then callback(false, "too_short") end
        return
    end
    Settings.api_key = token
    if UI.buf_api_key and Dependencies.ffi.string(UI.buf_api_key) ~= token then
        Dependencies.ffi.fill(UI.buf_api_key, 128)
        Dependencies.ffi.copy(UI.buf_api_key, token, math.min(#token, 127))
    end
    saveJsonFile(UI.PATH_SETTINGS, Settings)
    Tasks.remove_by_name("saved_token_verify_retry")
    Tasks.remove_by_name("key_verify_retry")
    Tasks.remove_by_name("tg_stats_wait")
    Tasks.remove_by_name("auto_verify_input_key")
    ApiState.vip_checking_in_progress = false
    ApiState.vip_check_started_at = 0
    ApiState.token_state = "checking"
    ApiState.key_valid = false
    ApiState.last_error_msg = nil
    if ApiState.checking and (os.time() - (ApiState.checking_started_at or 0)) < 20 then return end
    ApiState.checking = true
    ApiState.checking_started_at = os.time()

    local nick = getSafeLocalNickname()
    local spawned = type(sampIsLocalPlayerSpawned) == "function" and sampIsLocalPlayerSpawned()
    if nick == "Unknown Player" then
        ApiState.checking = false
        ApiState.checking_started_at = 0
        if not (options and options.silent) then
            sampAddChatMessage("{F0AD4E}[RMarket] {FFFFFF}Ожидание определения ника для проверки ключа...", -1)
        end
        Tasks.add("saved_token_verify_retry", function()
            if token == normalizeApiToken(Settings.api_key) then
                checkApiKey(token, callback, options)
            end
        end, 600)
        return
    end

    if spawned and ((tonumber(UI.account_id) or 0) == 0 or UI.player_nickname == "") and not sampIsDialogActive() then
        State.pending_test_tg = { token = token, callback = callback, options = options, deadline = os.clock() + 2.5 }
        if not State.silent_stats and not State.stats_requested then
            State.silent_stats = true
            sampSendChat("/stats")
        end
        Tasks.add("tg_stats_wait", function()
            if State.pending_test_tg and State.pending_test_tg.token == token then
                local pending = State.pending_test_tg
                State.pending_test_tg = nil
                executeTestTgRequest(pending.token, pending.callback, pending.options, 1)
            end
        end, 2200)
    else
        executeTestTgRequest(token, callback, options, 1)
    end
end

function checkVipStatus(token, attempt, force)
    token = normalizeApiToken(token)
    if token ~= normalizeApiToken(Settings.api_key) then return end
    if #token < 16 then
        ApiState.key_valid = false
        ApiState.token_state = "missing"
        ApiState.is_vip = false
        ApiState.server_vip_verified = false
        ApiState.vip_validated_at = 0
        ApiState.key_checked = true
        ApiState.last_error_msg = nil
        return
    end
    Settings.api_key = token
    if force then
        Tasks.remove_by_name("saved_token_verify_retry")
        if ApiState.vip_checking_in_progress and (os.time() - (ApiState.vip_check_started_at or 0)) < 12 then
            return
        end
        ApiState.vip_checking_in_progress = false
    elseif ApiState.vip_checking_in_progress then
        if (os.time() - (ApiState.vip_check_started_at or 0)) < 20 then
            return
        end
        ApiState.vip_checking_in_progress = false
    end

    local current_nick = getSafeLocalNickname()
    if not current_nick or current_nick == "Unknown Player" then
        attempt = (tonumber(attempt) or 0) + 1
        ApiState.token_state = "checking"
        ApiState.vip_check_attempts = attempt
        local spawned = type(sampIsLocalPlayerSpawned) == "function" and sampIsLocalPlayerSpawned()
        if spawned and attempt == 1 and not State.silent_stats and not State.stats_requested and not sampIsDialogActive() then
            State.silent_stats = true
            sampSendChat("/stats")
        end
        Tasks.add("saved_token_verify_retry", function()
            if token == normalizeApiToken(Settings.api_key) then
                checkVipStatus(token, attempt)
            end
        end, 700)
        return
    end

    ApiState.vip_check_attempts = 0
    ApiState.vip_checking_in_progress = true
    ApiState.vip_check_started_at = os.time()
    if not ApiState.key_valid then
        ApiState.token_state = "checking"
    end
    local retry_attempt = tonumber(attempt) or 0

    local function scheduleRetry()
        local delay_ms = math.min(3000 * (2 ^ math.min(retry_attempt, 3)), 30000)
        Tasks.add("saved_token_verify_retry", function()
            if token == normalizeApiToken(Settings.api_key) and not ApiState.key_valid then
                checkVipStatus(token, math.min(retry_attempt + 1, 3))
            end
        end, delay_ms)
    end

    local payload = {
        secret_key = token,
        nickname = current_nick,
        nickname_rus = UI.player_nickname_rus or "",
        account_id = tonumber(UI.account_id) or 0
    }

    local function handleVipResponse(status, body)
        ApiState.vip_checking_in_progress = false
        ApiState.vip_check_started_at = 0
        if token ~= normalizeApiToken(Settings.api_key) then
            if isTokenPresent() then ensureKeyVerified(true) end
            return
        end
        if status == 200 and body ~= "" then
            local res = apiDecodeJson(body)
            if type(res) == "table" and res.status == "success" then
                ApiState.key_valid = true
                ApiState.token_state = "valid"
                ApiState.last_check = os.time()
                ApiState.last_error_msg = nil
                ApiState.auto_bind_tried_token = token
                if res.is_vip == true then
                    ApiState.is_vip = true
                    ApiState.server_vip_verified = true
                    ApiState.vip_verified_nick = current_nick
                    ApiState.vip_validated_at = os.time()
                    ApiState.vip_days = res.days_left
                    ApiState.vip_months = tonumber(res.vip_months) or 1
                    ApiState.vip_expire = tonumber(res.expire_ts) or 0
                    local m = tonumber(res.vip_months) or 1
                    ApiState.vip_users_cache[current_nick] = m
                    ApiState.vip_users_cache[current_nick:gsub(" ", "_")] = m
                    if UI.player_nickname_rus ~= "" then
                        ApiState.vip_users_cache[UI.player_nickname_rus] = m
                        ApiState.vip_users_cache[UI.player_nickname_rus:gsub(" ", "_")] = m
                    end
                    saveJsonFile(UI.PATH_VIP_CACHE, ApiState.vip_users_cache)
                else
                    ApiState.is_vip = false
                    ApiState.server_vip_verified = false
                    ApiState.vip_validated_at = 0
                end
                ApiState.key_checked = true
                startAuthenticatedDataLoads()
                if not ApiState.cloud_pulled then
                    ApiState.cloud_pulled = true
                    api_PullConfigsFromCloud(token)
                end
                return
            end
            ApiState.token_state = "error"
            ApiState.last_error_msg = "Ошибка ответа сервера"
            ApiState.key_checked = true
            scheduleRetry()
        elseif status == 403 then
            ApiState.key_valid = false
            ApiState.pending_manual_price_download = false
            ApiState.is_vip = false
            ApiState.server_vip_verified = false
            ApiState.vip_validated_at = 0
            ApiState.authenticated_loads_started = false
            local mres = apiDecodeJson(body)
            if type(mres) == "table" and (mres.msg == "account_locked" or mres.msg == "account_mismatch") then
                ApiState.token_state = "error"
                ApiState.last_error_msg = "Ключ привязан к другому аккаунту"
                sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Аккаунт не совпадает или зафиксирован. Обратитесь в поддержку.", -1)
            elseif ApiState.auto_bind_tried_token ~= token then
                ApiState.auto_bind_tried_token = token
                ApiState.token_state = "checking"
                executeTestTgRequest(token, nil, { silent = true }, 1)
                return
            else
                ApiState.token_state = "invalid"
                ApiState.last_error_msg = "Ключ не найден или недействителен"
            end
            ApiState.key_checked = true
        else
            ApiState.token_state = "error"
            ApiState.last_error_msg = status == 0 and "Нет связи с сервером" or ("HTTP " .. tostring(status))
            ApiState.key_checked = true
            scheduleRetry()
        end
    end

    HttpManager.request(
        "POST",
        "/node-api/check_vip",
        {
            headers = { ["Content-Type"] = "application/json" },
            data = apiEncodeJson(payload)
        },
        function(res)
            handleVipResponse(tonumber(res.status_code) or 0, tostring(res.text or ""))
        end,
        function()
            handleVipResponse(0, "")
        end,
        true
    )
end

function ensureKeyVerified(force)
    if not isTokenPresent() then
        ApiState.key_valid = false
        ApiState.token_state = "missing"
        ApiState.last_error_msg = nil
        return
    end
    if ApiState.key_valid and not force then return end
    if ApiState.checking and (os.time() - (ApiState.checking_started_at or 0)) < 20 then return end
    ApiState.checking = false
    checkVipStatus(Settings.api_key, 0, force == true)
end

function tryAutoUpdatePrices()
    local now = os.time()
    local meta = loadJsonFile(UI.PATH_PRICE_META)
    local last_ts = tonumber(meta and meta.last_update) or 0
    local prices_empty = type(UI.average_prices) ~= "table" or next(UI.average_prices) == nil
    if prices_empty or last_ts == 0 or (now - last_ts) > 86400 then
        api_DownloadAveragePrices()
    end
end

function api_DownloadVipCache()
    if not isTokenVerified() then return end
    signedRequest("GET", "/get_vips", nil, function(status, body)
        if status == 200 and body ~= "" then
            local data = apiDecodeJson(body)
            if type(data) == "table" then
                local new_cache = {}
                for vip_nick, months in pairs(data) do
                    local m = tonumber(months) or 1
                    new_cache[vip_nick] = m
                    new_cache[tostring(vip_nick):gsub(" ", "_")] = m
                end
                if ApiState.is_vip and UI.player_nickname ~= "" then
                    local local_m = ApiState.vip_months or 1
                    new_cache[UI.player_nickname] = local_m
                    new_cache[UI.player_nickname:gsub(" ", "_")] = local_m
                end
                ApiState.vip_users_cache = new_cache
                saveJsonFile(UI.PATH_VIP_CACHE, ApiState.vip_users_cache)
            end
        end
    end)
end

function startAuthenticatedDataLoads()
    if not isTokenVerified() or ApiState.authenticated_loads_started then return end
    ApiState.authenticated_loads_started = true
    lua_thread.create(function()
        while not UI.caches_loaded and not State.is_terminating do
            wait(50)
        end
        if State.is_terminating or not isTokenVerified() then return end
        if ApiState.pending_manual_price_download then
            ApiState.pending_manual_price_download = false
            api_DownloadAveragePrices()
        else
            tryAutoUpdatePrices()
        end
        wait(300)
        if State.is_terminating or not isTokenVerified() then return end
        if isItemDbEmpty() then api_CheckAndDownloadItemsDB(false) end
        api_DownloadVipCache()
    end)
end

function getPRBuffer(idx, text)
    if not UI.pr_buffers[idx] then UI.pr_buffers[idx] = Dependencies.ffi.new('char[256]', text or "") end
    return UI.pr_buffers[idx]
end

function getPRDelayBuffer(idx, delay)
    if not UI.pr_delay_buffers[idx] then UI.pr_delay_buffers[idx] = Dependencies.ffi.new('char[32]', tostring(delay or 60)) end
    return UI.pr_delay_buffers[idx]
end

function getDownloadUrls(url)
    local urls = {}
    local seen = {}
    local owner, repository, branch, path = url:match("^https://raw%.githubusercontent%.com/([^/]+)/([^/]+)/([^/]+)/(.*)$")
    if owner then
        if branch == "refs" then
            local ref_branch, ref_path = path:match("^heads/([^/]+)/(.*)$")
            if ref_branch then branch, path = ref_branch, ref_path end
        end
        local candidates = {
            string.format("https://fastly.jsdelivr.net/gh/%s/%s@%s/%s", owner, repository, branch, path),
            string.format("https://cdn.jsdelivr.net/gh/%s/%s@%s/%s", owner, repository, branch, path),
            string.format("https://raw.githack.com/%s/%s/%s/%s", owner, repository, branch, path)
        }
        for _, u in ipairs(candidates) do
            if not seen[u] then
                seen[u] = true
                urls[#urls + 1] = u
            end
        end
    end
    if not seen[url] then
        urls[#urls + 1] = url
    end
    return urls
end

function replaceDownloadedFile(source, destination)
    local backup = destination .. ".previous"
    pcall(os.remove, backup)
    local dest_file = io.open(destination, "rb")
    local had_previous = dest_file ~= nil
    if dest_file then dest_file:close() end
    if had_previous and not os.rename(destination, backup) then return false end
    if not os.rename(source, destination) then
        if had_previous then os.rename(backup, destination) end
        return false
    end
    if had_previous then pcall(os.remove, backup) end
    return true
end

function readUpdateManifest(path)
    local file = io.open(path, "r")
    if not file then return nil end
    local content = file:read("*a")
    file:close()
    local ok, data = pcall(Dependencies.cjson.decode, content)
    return ok and type(data) == "table" and data or nil
end

local function rmUpdateVersionParts(v)
    if type(v) ~= "string" or #v > 55 or not v:match("^%d[%d.]*$") or v:sub(-1) == "." or v:find("..", 1, true) then return nil end
    local parts = {}
    for part in v:gmatch("%d+") do
        if #part > 6 or #parts >= 8 then return nil end
        parts[#parts + 1] = tonumber(part)
    end
    return parts
end

local function rmUpdateCompare(a, b)
    a, b = rmUpdateVersionParts(a), rmUpdateVersionParts(b)
    if not a or not b then return nil end
    for i = 1, math.max(#a, #b) do
        local x, y = a[i] or 0, b[i] or 0
        if x ~= y then return x > y and 1 or -1 end
    end
    return 0
end

local function rmUpdateFreshUrl(url)
    return url .. (url:find("?", 1, true) and "&" or "?") .. "rmarket_ts=" .. tostring(os.time())
end

local function rmUpdateValidManifest(data)
    if type(data) ~= "table" or not rmUpdateVersionParts(data.version) then return false end
    return data.url == "https://raw.githubusercontent.com/RuRamzes/RodinaMarket/main/RMarket_Mobile.lua"
        or data.url == "https://raw.githubusercontent.com/RuRamzes/RodinaMarket/refs/heads/main/RMarket_Mobile.lua"
end

function applyUpdateManifest(data)
    local newer = rmUpdateValidManifest(data) and rmUpdateCompare(data.version, thisScript().version) == 1
    State.update.available = newer == true
    State.update.version = newer and data.version or ""
    State.update.url = newer and data.url or ""
    State.update.text = newer and (type(data.text) == "string" and data.text or "Доступна новая версия!") or ""
    UI.show_update_window[0] = newer == true
    print("[RMarketUpdate] local=" .. tostring(thisScript().version) .. " remote=" .. tostring(type(data) == "table" and data.version or "?") .. " available=" .. tostring(State.update.available))
end

function fetchFromMirrors(urls, idx, validator, on_success, on_fail)
    if idx > #urls then
        if on_fail then on_fail("all_mirrors_failed") end
        return
    end
    HttpManager.request(
        "GET",
        urls[idx],
        { timeout = 15, external = true, verify = true, headers = {["Cache-Control"] = "no-cache", ["Pragma"] = "no-cache"} },
        function(res)
            local text = type(res.text) == "string" and res.text or ""
            if tonumber(res.status_code) == 200 and text ~= "" and (not validator or validator(text)) then
                on_success(text, urls[idx])
            else
                fetchFromMirrors(urls, idx + 1, validator, on_success, on_fail)
            end
        end,
        function()
            fetchFromMirrors(urls, idx + 1, validator, on_success, on_fail)
        end,
        false,
        1,
        true
    )
end

function checkForUpdates()
    applyUpdateManifest(nil)
    fetchFromMirrors(
        {rmUpdateFreshUrl(UI.UPDATE_MANIFEST_URL)},
        1,
        function(text)
            local ok, data = pcall(Dependencies.cjson.decode, text)
            return ok and rmUpdateValidManifest(data)
        end,
        function(text)
            local ok, data = pcall(Dependencies.cjson.decode, text)
            if ok then applyUpdateManifest(data) end
        end,
        function(reason)
            print("[RMarketUpdate] manifest unavailable: " .. tostring(reason))
        end
    )
end

function downloadScriptUpdate(url, dest, callback)
    local expected = State.update.version
    if not rmUpdateValidManifest({version = expected, url = url}) or rmUpdateCompare(expected, thisScript().version) ~= 1 then
        if callback then callback(false, "Некорректная версия обновления") end
        return
    end
    fetchFromMirrors(
        {rmUpdateFreshUrl(url)},
        1,
        function(text)
            if #text <= 1000 or #text > 32 * 1024 * 1024 or not text:find("script_name", 1, true) then return false end
            local version = text:match('^script_version%s*%(%s*"([%d.]+)"%s*%)')
                or text:match('[\r\n]script_version%s*%(%s*"([%d.]+)"%s*%)')
            if version ~= expected or rmUpdateCompare(version, thisScript().version) ~= 1 then
                print("[RMarketUpdate] rejected payload version=" .. tostring(version) .. " expected=" .. expected)
                return false
            end
            return true
        end,
        function(text)
            local temp_path = dest .. ".download"
            local file = io.open(temp_path, "wb")
            if not file then
                if callback then callback(false, "Не удалось открыть файл для записи") end
                return
            end
            file:write(text)
            file:close()
            if replaceDownloadedFile(temp_path, dest) then
                if callback then callback(true, "Успешно") end
            else
                pcall(os.remove, temp_path)
                if callback then callback(false, "Не удалось заменить файл скрипта") end
            end
        end,
        function(reason)
            if callback then callback(false, tostring(reason)) end
        end
    )
end

function processPRVariables(text)
    if not text then return "" end

    local myName = UI.player_nickname ~= "" and UI.player_nickname or "Unknown"
    local vars = {
        ["{name}"] = myName,
        ["{name_space}"] = myName:gsub("_", " "),
        ["{time}"] = os.date("%H:%M")
    }

    local needsId = text:find("{id}", 1, true)
    local needsLevel = text:find("{lvl}", 1, true)

    if (needsId or needsLevel)
        and isSampAvailable()
        and sampIsLocalPlayerSpawned() then

        local found, myId = sampGetPlayerIdByCharHandle(PLAYER_PED)

        if found and type(myId) == "number" and myId >= 0 then
            vars["{id}"] = tostring(myId)

            if needsLevel then
                local ok, score = pcall(sampGetPlayerScore, myId)
                if ok and type(score) == "number" and score > 0 then
                    vars["{lvl}"] = tostring(score)
                end
            end
        end
    end

    return text:gsub("{(.-)}", function(k)
        return vars["{" .. k .. "}"] or "{" .. k .. "}"
    end)
end

function cleanTextColors(text)
    if type(text) ~= 'string' or text == "" then return "" end
    return text:gsub("{%x+}", ""):gsub("%[%x%x%x%x%x%x%]", ""):gsub("[ \t]+", " "):match("^%s*(.-)%s*$") or ""
end

function enhancedCleanItemName(name)
    if not name or name == "" then return "" end
    name = tostring(name):gsub("{%x%x%x%x%x%x}", ""):gsub("^[оеш]?[втг]%s+", "")
    return name:match("^%s*(.-)%s*$") or ""
end

function getQualityTier(quality)
    local q = tonumber(quality)
    if not q or q <= 0 then return nil end
    return math.floor(q / 100) * 100
end

function stripItemMetadata(name)
    if not name or name == "" then return "" end
    local s = enhancedCleanItemName(name)
    s = s:gsub("%s*%(Перенос:.-%)", "")
    s = s:gsub("%s*%[Кач%.%s*%d+%-?%d*%]", "")
    s = s:gsub("%s*%(x%d+%)", "")
    s = s:gsub("%s*%(id:%s*%d+%)", "")
    s = s:gsub("%s*%(%d+%s*шт%.?%)", "")
    s = s:match("^%s*(.-)%s*$") or ""
    if not (UI.item_names_reversed and UI.item_names_reversed[s]) then
        s = s:gsub("%s*%[%+%d+%]$", "")
        s = s:gsub("%s+%+%d+$", "")
    end
    return s:match("^%s*(.-)%s*$") or ""
end

function parseItemMetadata(raw_name)
    if not raw_name or raw_name == "" then
        return { base_name = "", enchant = nil, quality = nil, transferred_from = nil }
    end
    local s = enhancedCleanItemName(raw_name)
    local transfer_from = s:match("%s*%(Перенос:%s*(.-)%)")
    if transfer_from then
        transfer_from = transfer_from:match("^%s*(.-)%s*$")
        if transfer_from == "" then transfer_from = nil end
    end
    local qual_str = s:match("%[Кач%.%s*(%d+)")
    local quality = qual_str and tonumber(qual_str) or nil
    if quality and quality <= 0 then quality = nil end
    local body = s:gsub("%s*%(Перенос:.-%)", "")
        :gsub("%s*%[Кач%.%s*%d+%-?%d*%]", "")
        :gsub("%s*%(x%d+%)", "")
        :gsub("%s*%(id:%s*%d+%)", "")
        :gsub("%s*%(%d+%s*шт%.?%)", "")
    body = body:match("^%s*(.-)%s*$") or ""
    local enchant = nil
    if not (UI.item_names_reversed and UI.item_names_reversed[body]) then
        local ench_str = body:match("%[%+(%d+)%]$") or body:match("%s%+(%d+)$")
        enchant = ench_str and tonumber(ench_str) or nil
        if enchant and enchant <= 0 then enchant = nil end
    end
    local base_name = stripItemMetadata(s)
    return {
        base_name = base_name,
        enchant = enchant,
        quality = quality,
        transferred_from = transfer_from
    }
end

function cleanItemName(name)
    if not name or name == "" then return "" end
    name = enhancedCleanItemName(name)
    name = name:gsub("%s*%(x%d+%)", "")
    name = name:gsub("%s*%(id:%s*%d+%)", "")
    name = name:gsub("%s*%(%d+%s*шт%.?%)", "")
    name = name:gsub("^[Тт][Юю][Нн][Ии][Нн][Гг]%s+", "")
    for i = 1, #UI.ITEM_PREFIXES do
        local pfx = UI.ITEM_PREFIXES[i]
        local pfx_pattern = "^[" .. pfx:sub(1, 1):upper() .. pfx:sub(1, 1):lower() .. "]" .. pfx:sub(2) .. "%s+"
        name = name:gsub(pfx_pattern, "")
    end
    if name ~= "" then
        local first_byte = name:byte(1)
        if first_byte >= 224 and first_byte <= 255 then
            name = string.char(first_byte - 32) .. name:sub(2)
        elseif first_byte == 184 then
            name = string.char(168) .. name:sub(2)
        end
    end
    return name:match("^%s*(.-)%s*$") or name
end

function formatWireItemName(item)
    if not item then return "" end
    local base = cleanItemName(stripItemMetadata(item.original_name or item.name or ""))
    if base == "" then base = cleanItemName(item.name or "") end
    local parts = { base }
    local ench = tonumber(item.enchant)
    if ench and ench > 0 then table.insert(parts, "+" .. math.floor(ench)) end
    local qual = tonumber(item.quality)
    if qual and qual > 0 then table.insert(parts, "[Кач. " .. math.floor(qual) .. "]") end
    if item.transferred_from and item.transferred_from ~= "" then
        table.insert(parts, "(Перенос: " .. item.transferred_from .. ")")
    end
    return table.concat(parts, " ")
end

function roundPriceToClean(price)
    price = tonumber(price) or 0
    if price < 1000 then return math.floor(price / 10 + 0.5) * 10 end
    local step = 100
    if price >= 100000000 then step = 100000
    elseif price >= 10000000 then step = 10000
    elseif price >= 1000000 then step = 5000
    elseif price >= 100000 then step = 1000
    else step = 100 end
    return math.floor(price / step + 0.5) * step
end

function findRealIndexByName(name)
    if not name or name == "" then return nil end
    local clean_target = enhancedCleanItemName(name):lower()
    if UI.item_names_reversed and UI.item_names_reversed[clean_target] then
        return UI.item_names_reversed[clean_target]
    end
    local stripped_target = cleanItemName(stripItemMetadata(name)):lower()
    if UI.item_names_reversed and UI.item_names_reversed[stripped_target] then
        return UI.item_names_reversed[stripped_target]
    end
    return nil
end

function normalizeServerId(ip_port)
    local address = tostring(ip_port or ""):lower()
    for _, srv in ipairs(UI.RODINA_SERVERS_DATA) do
        if address:find(srv.ip, 1, true)
            or (srv.domain and address:find(srv.domain, 1, true))
            or address == srv.id:lower()
            or address == srv.name:lower() then
            return srv.id
        end
    end
    local ok, hostname = pcall(sampGetCurrentServerName)
    if ok and hostname then
        local host_clean = hostname:lower():gsub("{......}", "")
        for _, srv in ipairs(UI.RODINA_SERVERS_DATA) do
            if host_clean:find(srv.name:lower(), 1, true) then
                return srv.id
            end
        end
    end
    return "Unknown"
end

function warnUnknownServer()
    if UI.unknown_server_warning_shown then return end
    UI.unknown_server_warning_shown = true
    sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Не удалось определить сервер. Данные не отправлены.", -1)
end

function getServerDisplayName(id)
    for _, srv in ipairs(UI.RODINA_SERVERS_DATA) do
        if srv.id == id then return srv.name end
    end
    return id
end

function saveJsonFile(path, data)
    local clean_path = path:gsub("\\", "/")
    if not doesDirectoryExist(UI.ROOT_DIR) then pcall(function() Dependencies.lfs.mkdir(UI.ROOT_DIR) end) end
    if not doesDirectoryExist(UI.ROOT_DIR .. 'data') then pcall(function() Dependencies.lfs.mkdir(UI.ROOT_DIR .. 'data') end) end
    if not doesDirectoryExist(UI.PATH_LOGS) then pcall(function() Dependencies.lfs.mkdir(UI.PATH_LOGS) end) end
    local f = io.open(clean_path, "w")
    if f then f:write(Dependencies.cjson.encode(data)); f:close() end
end

function loadJsonFile(path)
    local f = io.open(path, "r")
    if f then
        local str = f:read("*a")
        f:close()
        local ok, res = pcall(Dependencies.cjson.decode, str)
        return ok and res or {}
    end
    return {}
end

function refreshLogDates()
    if not doesDirectoryExist(UI.ROOT_DIR) then pcall(function() Dependencies.lfs.mkdir(UI.ROOT_DIR) end) end
    if not doesDirectoryExist(UI.PATH_LOGS) then pcall(function() Dependencies.lfs.mkdir(UI.PATH_LOGS) end) end
    local files = {}
    local ok_dir, iter, dir_obj = pcall(function() return Dependencies.lfs.dir(UI.PATH_LOGS) end)
    if ok_dir and iter and dir_obj then
        for file in iter, dir_obj do
            if file:match("^%d%d%d%d%-%d%d%-%d%d%.json$") then
                table.insert(files, file:sub(1, -6))
            end
        end
    end
    table.sort(files, function(a, b) return a > b end)
    LogsState.logs_dates_cache = files
end

function loadLogsForDate(date_str)
    local path = UI.PATH_LOGS .. date_str .. ".json"
    return loadJsonFile(path)
end

function updateLogView()
    local selected_idx = LogsState.logs_current_date_idx
    local raw_logs = {}
    
    if selected_idx > 0 and LogsState.logs_dates_cache[selected_idx] then
        raw_logs = loadLogsForDate(LogsState.logs_dates_cache[selected_idx])
    else
        raw_logs = loadLogsForDate(os.date("%Y-%m-%d"))
        if #raw_logs > 0 and #LogsState.logs_dates_cache == 0 then refreshLogDates() end
    end
    
    local filtered = {}
    local show_sales = log_filters.show_sales[0]
    local show_purchases = log_filters.show_purchases[0]
    
    table.sort(raw_logs, function(a, b) return (a.timestamp or 0) > (b.timestamp or 0) end)
    
    local income, expense = 0, 0
    for _, log in ipairs(raw_logs) do
        local pass = true
        if log.type == "sale" and not show_sales then pass = false end
        if log.type == "purchase" and not show_purchases then pass = false end
        if pass then
            table.insert(filtered, log)
            if log.type == "sale" then income = income + log.total else expense = expense + log.total end
        end
    end
    LogsState.current_view_logs = filtered
    return income, expense
end

function calculateTodayStats()
    local today_str = os.date("%Y-%m-%d")
    local logs = loadLogsForDate(today_str)
    local earned, spent = 0, 0
    for _, log in ipairs(logs) do
        if log.type == "sale" then earned = earned + log.total
        elseif log.type == "purchase" then spent = spent + log.total end
    end
    LogsState.today.earned = earned
    LogsState.today.spent = spent
    LogsState.today.trades = #logs
    LogsState.today.date = today_str
end

function sendTelegramNotification(transaction)
    if not isTokenPresent() or ApiState.token_state == "invalid" then return end
    local ip, port = sampGetCurrentServerAddress()
    local srv_id = normalizeServerId(ip .. ":" .. port)
    if srv_id == "Unknown" then
        warnUnknownServer()
        return
    end
    local ok_money, money_val = pcall(getPlayerMoney)
    local current_balance = ok_money and money_val or 0
    local my_nick = getSafeLocalNickname()
    local other_nick = (transaction.player or "Unknown"):gsub("_", " ")
    local is_sale_tx = (transaction.type == "sale")
    local qty = math.max(1, math.floor(tonumber(transaction.amount) or 1))
    local tot = math.max(0, math.floor(tonumber(transaction.total) or 0))
    local unit_p = qty > 0 and math.floor(tot / qty) or math.floor(tonumber(transaction.price) or 0)
    local resolved_item_id = tonumber(transaction.model_id or transaction.item_id) or findRealIndexByName(transaction.item) or 0
    local avg_buy_price = 0
    local item_profit = 0
    if is_sale_tx then
        avg_buy_price = getAveragePriceForItem({ name = transaction.item, model_id = resolved_item_id, quality = transaction.quality }, "buy", false) or 0
        if avg_buy_price > 0 then
            item_profit = math.floor((unit_p - avg_buy_price) * qty)
        end
    end
    local payload = {
        secret_key = Settings.api_key,
        data = {
            type = transaction.type,
            trade_type = is_sale_tx and "sell" or "buy",
            player = other_nick,
            buyer = other_nick,
            seller_nick = is_sale_tx and my_nick or other_nick,
            buyer_nick = is_sale_tx and other_nick or my_nick,
            item = transaction.item or "Unknown",
            item_id = resolved_item_id,
            quality = tonumber(transaction.quality) or 0,
            enchant = tonumber(transaction.enchant) or 0,
            amount = qty,
            quantity = qty,
            price = unit_p,
            unit_price = unit_p,
            total = tot,
            timestamp = tonumber(transaction.timestamp) or os.time(),
            tax_percent = 0,
            tax_amount = 0,
            net_total = tot,
            est_item_profit = item_profit,
            avg_buy_price = avg_buy_price,
            server = srv_id,
            server_id = srv_id,
            balance = current_balance,
            earned = LogsState.today.earned,
            spent = LogsState.today.spent,
            profit = LogsState.today.earned - LogsState.today.spent,
            account = my_nick
        }
    }
    if transaction.type == "car_sale" then
        payload.data.car_name = transaction.item or "Unknown"
    end
    if isTokenVerified() and not State.notify_sending then
        signedRequest("POST", "/notify", payload, function(status)
            if status == 0 or status >= 500 then
                enqueueNotifyPayload(payload)
            end
        end, { priority = true })
    else
        enqueueNotifyPayload(payload)
    end
end

function enqueueNotifyPayload(payload)
    if #State.notify_queue >= 50 then
        table.remove(State.notify_queue, 1)
    end
    table.insert(State.notify_queue, {
        payload = payload,
        attempts = 0,
        next_at = os.time() + 3
    })
end

function processNotifyQueue()
    if #State.notify_queue == 0 or State.notify_sending then return end
    if not isTokenPresent() or ApiState.token_state == "invalid" then
        if ApiState.token_state == "invalid" then State.notify_queue = {} end
        return
    end
    if not isTokenVerified() then return end
    local entry = State.notify_queue[1]
    local now = os.time()
    if now < entry.next_at then return end
    State.notify_sending = true
    signedRequest("POST", "/notify", entry.payload, function(status)
        State.notify_sending = false
        if status == 200 or status == 400 or status == 409 or status == 422 then
            table.remove(State.notify_queue, 1)
        else
            entry.attempts = entry.attempts + 1
            if entry.attempts >= 12 then
                table.remove(State.notify_queue, 1)
            else
                entry.next_at = os.time() + math.min(60, 5 * entry.attempts)
            end
        end
    end, { priority = true })
end

function sendDisconnectNotification(reason)
    if not isTokenVerified() then return end
    local now = os.time()
    if now - (State.last_disconnect_notif_time or 0) < 60 then return end
    State.last_disconnect_notif_time = now
    local ip, port = sampGetCurrentServerAddress()
    local server_id = normalizeServerId(ip .. ":" .. port)
    local server_name = getServerDisplayName(server_id)
    clearMobileMarketplace(true)
    signedRequest("POST", "/notify", {
        secret_key = Settings.api_key,
        data = {
            type = "connection_status",
            reason = tostring(reason or "Unknown"),
            server = tostring(server_name or "Unknown"),
            account = tostring(getSafeLocalNickname() or "Unknown")
        }
    })
end

function sendPayDayData()
    if not State.payday.active then return end
    State.payday.active = false
    Tasks.remove_by_name("payday_fallback")
    if not isTokenVerified() then return end
    signedRequest("POST", "/notify", {
        secret_key = Settings.api_key,
        data = {
            type = "payday",
            deposit = tonumber(State.payday.data.dep) or 0,
            deposit_current = tonumber(State.payday.data.dep_cur) or 0,
            bank = tonumber(State.payday.data.bank) or 0,
            bank_current = tonumber(State.payday.data.bank_cur) or 0,
            exp = tonumber(State.payday.data.exp) or 0,
            exp_current = tonumber(State.payday.data.exp_cur) or 0,
            exp_max = tonumber(State.payday.data.exp_max) or 0,
            az = tonumber(State.payday.data.az) or 0,
            az_current = tonumber(State.payday.data.az_cur) or 0,
            level = tonumber(State.payday.data.lvl) or 0,
            shard = State.payday.data.shard and tostring(State.payday.data.shard) or "",
            account = tostring(getSafeLocalNickname() or "Unknown")
        }
    })
end

function addTransactionLog(transaction, source)
    if not transaction then return end

    local signature = table.concat({
        tostring(transaction.type or ""),
        to_lower(tostring(transaction.item or "")):gsub("%s+", " "),
        tostring(tonumber(transaction.amount) or 1),
        tostring(tonumber(transaction.total) or 0)
    }, "\0")
    local now = os.clock()
    for cached_signature, sources in pairs(State.recent_transactions) do
        local latest = math.max(sources.shop_message or 0, sources.chat_success or 0, sources.cef_success or 0)
        if now - latest > 5 then State.recent_transactions[cached_signature] = nil end
    end
    local sources = State.recent_transactions[signature] or {}
    local is_duplicate = false
    if source == "shop_message" then
        local prev_chat = sources.chat_success
        local prev_cef = sources.cef_success
        if (prev_chat and now - prev_chat <= 5) or (prev_cef and now - prev_cef <= 5) then
            is_duplicate = true
        end
    elseif source == "chat_success" or source == "cef_success" then
        local prev_shop = sources.shop_message
        local other_src = source == "chat_success" and "cef_success" or "chat_success"
        local prev_other = sources[other_src]
        if (prev_shop and now - prev_shop <= 5) or (prev_other and now - prev_other <= 3) then
            is_duplicate = true
        end
    end
    if is_duplicate then
        sources[source] = now
        State.recent_transactions[signature] = sources
        return
    end
    sources[source] = now
    State.recent_transactions[signature] = sources

    if not transaction.model_id or tonumber(transaction.model_id) <= 0 then
        transaction.model_id = findRealIndexByName(transaction.item) or 0
    end

    if not doesDirectoryExist(UI.PATH_LOGS) then Dependencies.lfs.mkdir(UI.PATH_LOGS) end
    local current_date_str = os.date("%Y-%m-%d")
    local file_path = UI.PATH_LOGS .. current_date_str .. ".json"
    local day_logs = loadJsonFile(file_path)
    table.insert(day_logs, transaction)
    saveJsonFile(file_path, day_logs)
    if updateMobileMarketplaceFromTransaction then
        updateMobileMarketplaceFromTransaction(transaction)
    end
    calculateTodayStats()
    if UI.active_tab == 3 then
        refreshLogDates()
        LogsState.cached_income, LogsState.cached_expense = updateLogView()
    end
    sendTelegramNotification(transaction)
end

function parseSuccessTradeNotification(raw_text, source)
    if type(raw_text) ~= "string" or raw_text == "" then return false end
    local clean = cleanTextColors(raw_text)
    if clean:find("говорит:", 1, true) or clean:find("кричит:", 1, true) or clean:find("шепчет:", 1, true) or clean:find("%[%d+%]%s*:") then
        return false
    end
    if not (clean:find("Вы успешно продали", 1, true) or clean:find("Вы успешно купили", 1, true)) then
        return false
    end
    if clean:find("бочка", 1, true) or clean:find("бочку", 1, true) or clean:find("Бочка", 1, true) or clean:find("Бочку", 1, true) then
        return false
    end
    local is_sale = clean:find("Вы успешно продали", 1, true) ~= nil
    local action_word = is_sale and "продали" or "купили"
    local body_str = clean:match("Вы успешно " .. action_word .. "%s+(.+)")
    if not body_str then return false end
    local model_id = tonumber(body_str:match("%(id:%s*(%d+)%)")) or 0
    body_str = body_str:gsub("%s*%(id:%s*%d+%)", "")
    local item, amount_str, total_str = body_str:match("^(.-)%s*%((%d+)%s*шт%.?%)%s*за%s*([%d%.%,%s]+)%s*руб")
    if not item then
        item, total_str = body_str:match("^(.-)%s*за%s*([%d%.%,%s]+)%s*руб")
        amount_str = "1"
    end
    if item and total_str then
        local amount = tonumber((amount_str:gsub("%D", ""))) or 1
        local total = tonumber((total_str:gsub("%D", ""))) or 0
        local price = amount > 0 and math.floor(total / amount) or total
        local meta = parseItemMetadata(item)
        local clean_i = cleanItemName(item)
        if model_id <= 0 then model_id = findRealIndexByName(clean_i) or 0 end
        local seller_nick = Marketplace.current_shop_owner or State.last_manual_buy_seller or "Игрок"
        addTransactionLog({
            timestamp = os.time(),
            date = os.date("%Y-%m-%d %H:%M:%S"),
            type = is_sale and "sale" or "purchase",
            player = seller_nick,
            item = clean_i,
            model_id = model_id,
            quality = meta.quality,
            enchant = meta.enchant,
            amount = amount,
            price = price,
            total = total
        }, source or "chat_success")
        State.last_manual_buy_seller = nil
        return true
    end
    return false
end

UI.config_sell = loadJsonFile(UI.PATH_CFG_SELL)
UI.config_buy = loadJsonFile(UI.PATH_CFG_BUY)
UI.average_prices = {}
UI.daily_prices = {}
UI.average_prices_by_id = {}
UI.caches_loaded = false
ApiState.vip_users_cache = loadJsonFile(UI.PATH_VIP_CACHE)
StateArbitrage.blacklist = loadJsonFile(UI.PATH_ARB_BLACKLIST)
if type(StateArbitrage.blacklist) ~= "table" then StateArbitrage.blacklist = {} end

local function readFileAsync(path)
    local ok_t, th = pcall(function()
        return Dependencies.effil.thread(function(p)
            local f = io.open(p, "r")
            if not f then return nil end
            local s = f:read("*a")
            f:close()
            return s
        end)(path)
    end)
    if ok_t and th then
        while not State.is_terminating do
            local ok_s, st = pcall(function() return th:status() end)
            if not ok_s then break end
            if st == 'completed' then
                local ok_g, content = pcall(function() return th:get() end)
                return ok_g and content or nil
            elseif st ~= 'running' and st ~= 'paused' then
                break
            end
            wait(0)
        end
        return nil
    end
    local f = io.open(path, "r")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

UI.session_start = os.time()
UI.loaded_sets = loadJsonFile(UI.PATH_SETTINGS)
Settings.api_region = UI.loaded_sets.api_region == "ru" and "ru" or "nl"
Settings.theme = UI.loaded_sets.theme == "light" and "light" or "dark"
syncThemePalette(false)
if UI.loaded_sets.auto_name ~= nil then Settings.auto_name = UI.loaded_sets.auto_name end
if UI.loaded_sets.shop_name then Settings.shop_name = UI.loaded_sets.shop_name end
if UI.loaded_sets.api_key then Settings.api_key = normalizeApiToken(UI.loaded_sets.api_key) end
if UI.loaded_sets.auto_pr then
    Settings.auto_pr = UI.loaded_sets.auto_pr
    if type(Settings.auto_pr.items) ~= "table" then Settings.auto_pr.items = {} end
    local saved_vr = tonumber(Settings.auto_pr.last_vr_time) or 0
    local now_ts = os.time()
    if saved_vr > 0 and saved_vr <= now_ts and (now_ts - saved_vr) < State.auto_pr.vr_cooldown then
        State.auto_pr.last_vr_time = saved_vr
    end
end
if UI.loaded_sets.show_live_hud ~= nil then Settings.show_live_hud = UI.loaded_sets.show_live_hud else Settings.show_live_hud = true end
if UI.loaded_sets.show_float_btn ~= nil then Settings.show_float_btn = UI.loaded_sets.show_float_btn else Settings.show_float_btn = true end
if UI.loaded_sets.hud_pos_x then Settings.hud_pos_x = UI.loaded_sets.hud_pos_x end
if UI.loaded_sets.hud_pos_y then Settings.hud_pos_y = UI.loaded_sets.hud_pos_y end
if UI.loaded_sets.rm_btn_x then Settings.rm_btn_x = UI.loaded_sets.rm_btn_x end
if UI.loaded_sets.rm_btn_y then Settings.rm_btn_y = UI.loaded_sets.rm_btn_y end
if UI.loaded_sets.trade_delay then Settings.trade_delay = UI.loaded_sets.trade_delay else Settings.trade_delay = 1200 end
Settings.buy_trade_delay = math.floor(math.max(0, math.min(3000, tonumber(UI.loaded_sets.buy_trade_delay) or 250)))
if UI.loaded_sets.win_w_percent then Settings.win_w_percent = UI.loaded_sets.win_w_percent end
if UI.loaded_sets.win_h_percent then Settings.win_h_percent = UI.loaded_sets.win_h_percent end
if UI.loaded_sets.ui_scale then Settings.ui_scale = UI.loaded_sets.ui_scale end
if UI.loaded_sets.last_nickname and UI.loaded_sets.last_nickname ~= "" then
    Settings.last_nickname = UI.loaded_sets.last_nickname
    UI.player_nickname = UI.loaded_sets.last_nickname
end
if UI.loaded_sets.last_nickname_rus and UI.loaded_sets.last_nickname_rus ~= "" then
    Settings.last_nickname_rus = UI.loaded_sets.last_nickname_rus
    UI.player_nickname_rus = UI.loaded_sets.last_nickname_rus
end
if UI.loaded_sets.last_account_id and tonumber(UI.loaded_sets.last_account_id) > 0 then
    Settings.last_account_id = tonumber(UI.loaded_sets.last_account_id)
    UI.account_id = Settings.last_account_id
end

if isTokenPresent() then
    ApiState.token_state = "checking"
else
    ApiState.token_state = "missing"
end

UI.b_auto_name = Dependencies.imgui.new.bool(Settings.auto_name)
UI.b_show_hud = Dependencies.imgui.new.bool(Settings.show_live_hud)
UI.b_show_float = Dependencies.imgui.new.bool(Settings.show_float_btn)
UI.buf_shop_name = Dependencies.ffi.new('char[64]', Settings.shop_name)
UI.buf_api_key = Dependencies.ffi.new('char[128]', Settings.api_key)
UI.sl_delay = Dependencies.imgui.new.int(Settings.trade_delay)
UI.sl_buy_delay = Dependencies.imgui.new.int(Settings.buy_trade_delay)
UI.sl_win_w = Dependencies.imgui.new.int(math.floor(Settings.win_w_percent * 100))
UI.sl_win_h = Dependencies.imgui.new.int(math.floor(Settings.win_h_percent * 100))
UI.sl_ui_scale = Dependencies.imgui.new.int(math.floor(Settings.ui_scale * 100))

UI.inv_items = loadJsonFile(UI.PATH_INV)

function saveSessionToken()
    saveJsonFile(UI.PATH_SESSION, { token = Marketplace.session_token or "" })
end

function loadSessionToken()
    local data = loadJsonFile(UI.PATH_SESSION)
    if type(data) == "table" and type(data.token) == "string" then
        Marketplace.session_token = data.token
    end
end

function saveLiveShopState()
    saveJsonFile(UI.PATH_LIVE_SHOP, {
        sell = Marketplace.sell or {},
        buy = Marketplace.buy or {},
        is_active = Marketplace.enabled,
        marketplace_enabled = Marketplace.enabled,
        marketplace_uid = Marketplace.lavka_uid,
        publish_sell = Marketplace.publish_sell,
        publish_buy = Marketplace.publish_buy,
        saved_at = os.time()
    })
end

function loadLiveShopState()
    local data = loadJsonFile(UI.PATH_LIVE_SHOP)
    if type(data) == "table" and next(data) ~= nil then
        Marketplace.sell = {}
        if type(data.sell) == "table" then
            for k, v in pairs(data.sell) do Marketplace.sell[tonumber(k) or k] = v end
        end
        Marketplace.buy = {}
        if type(data.buy) == "table" then
            for k, v in pairs(data.buy) do Marketplace.buy[tonumber(k) or k] = v end
        end
        local saved_time = tonumber(data.saved_at) or 0
        if (os.time() - saved_time) <= 86400 and (data.is_active or data.marketplace_enabled) then
            Marketplace.enabled = true
            Marketplace.is_cleared = false
            Marketplace.lavka_uid = tonumber(data.marketplace_uid) or os.time()
            Marketplace.publish_sell = data.publish_sell or false
            Marketplace.publish_buy = data.publish_buy or false
            Marketplace.last_sync = 0
        else
            Marketplace.enabled = false
            Marketplace.is_cleared = true
        end
    else
        Marketplace.sell = {}
        Marketplace.buy = {}
    end
end

function countTable(tbl)
    local count = 0
    for _ in pairs(tbl) do count = count + 1 end
    return count
end

function isItemDbEmpty()
    return countTable(UI.item_names) < 10
end

local function fillFields1(line, out)
    local start = 1
    local idx = 0
    local len = #line
    while true do
        idx = idx + 1
        local pos = line:find("\1", start, true)
        if not pos then
            out[idx] = line:sub(start, len)
            break
        end
        out[idx] = line:sub(start, pos - 1)
        start = pos + 1
    end
    return idx
end

local function _itemsDbWorker(names_path, pkg_path, pkg_cpath)
    if pkg_path and pkg_path ~= '' then package.path = pkg_path end
    if pkg_cpath and pkg_cpath ~= '' then package.cpath = pkg_cpath end
    local f = io.open(names_path, "r")
    if not f then return true, "" end
    local raw_str = f:read("*a")
    f:close()
    if not raw_str or raw_str == "" then return true, "" end
    local ok_cjson, cjson = pcall(require, 'cjson')
    if not ok_cjson or not cjson then return false, raw_str end
    local ok_dec, raw_names = pcall(cjson.decode, raw_str)
    if not ok_dec or type(raw_names) ~= "table" then return true, "" end
    local extra_map = {
        [0x0401] = 168, [0x0451] = 184, [0x0404] = 170, [0x0454] = 186,
        [0x0406] = 178, [0x0456] = 179, [0x0407] = 175, [0x0457] = 191,
        [0x0490] = 165, [0x0491] = 180, [0x2116] = 185, [0x2013] = 150,
        [0x2014] = 151, [0x2018] = 145, [0x2019] = 146, [0x201C] = 147,
        [0x201D] = 148, [0x201E] = 132, [0x2026] = 133, [0x00AB] = 171,
        [0x00BB] = 187
    }
    local function toCp1251(str)
        if type(str) ~= 'string' or not str:find("[\128-\255]") then return str end
        local out = {}
        local i, len = 1, #str
        while i <= len do
            local b1 = str:byte(i)
            if b1 < 0x80 then
                out[#out + 1] = string.char(b1)
                i = i + 1
            elseif b1 >= 0xC2 and b1 <= 0xDF and i + 1 <= len then
                local b2 = str:byte(i + 1)
                if b2 >= 0x80 and b2 <= 0xBF then
                    local cp = (b1 - 0xC0) * 64 + (b2 - 0x80)
                    if cp >= 0x0410 and cp <= 0x044F then
                        out[#out + 1] = string.char(cp - 0x0410 + 192)
                    elseif extra_map[cp] then
                        out[#out + 1] = string.char(extra_map[cp])
                    else
                        out[#out + 1] = "?"
                    end
                    i = i + 2
                else
                    return str
                end
            elseif b1 >= 0xE0 and b1 <= 0xEF and i + 2 <= len then
                local b2, b3 = str:byte(i + 1, i + 2)
                if b2 >= 0x80 and b2 <= 0xBF and b3 >= 0x80 and b3 <= 0xBF then
                    local cp = ((b1 - 0xE0) * 4096) + ((b2 - 0x80) * 64) + (b3 - 0x80)
                    out[#out + 1] = extra_map[cp] and string.char(extra_map[cp]) or "?"
                    i = i + 3
                else
                    return str
                end
            elseif b1 >= 0xF0 and b1 <= 0xF4 and i + 3 <= len then
                i = i + 4
            else
                return str
            end
        end
        return table.concat(out)
    end
    local items = {}
    for k, v in pairs(raw_names) do
        local id_num = tonumber(k)
        if id_num then
            local raw_name = type(v) == "table" and (v.n or "") or tostring(v)
            local final_name = toCp1251(tostring(raw_name)):gsub("[\1\n\r]", "")
            items[#items + 1] = { id = id_num, name = final_name }
        end
    end
    table.sort(items, function(a, b) return a.id < b.id end)
    local lines = {}
    for i = 1, #items do
        local it = items[i]
        lines[i] = tostring(it.id) .. "\1" .. it.name
    end
    return true, table.concat(lines, "\n")
end

local function _pricesLoadWorker(prices_path, pkg_path, pkg_cpath)
    if pkg_path and pkg_path ~= '' then package.path = pkg_path end
    if pkg_cpath and pkg_cpath ~= '' then package.cpath = pkg_cpath end
    local f = io.open(prices_path, "r")
    if not f then return true, "" end
    local raw_str = f:read("*a")
    f:close()
    if not raw_str or raw_str == "" then return true, "" end
    local ok_cjson, cjson = pcall(require, 'cjson')
    if not ok_cjson or not cjson then return false, raw_str end
    local ok_dec, loaded = pcall(cjson.decode, raw_str)
    if not ok_dec or type(loaded) ~= "table" then return true, "" end
    local lines = {}
    for p_key, p_entry in pairs(loaded) do
        if type(p_entry) == "table" and type(p_key) == "string" then
            local pid = tonumber(p_entry.id) or 0
            local qt = tonumber(p_entry.qt)
            if not qt then
                local q_str = p_key:match("%[Кач%.%s*(%d+)")
                qt = q_str and (math.floor(tonumber(q_str) / 100) * 100) or -1
            end
            local k_clean = p_key:gsub("[\1\n\r]", "")
            lines[#lines + 1] = table.concat({
                k_clean,
                pid,
                qt,
                tonumber(p_entry.fair) or 0,
                tonumber(p_entry.sell) or 0,
                tonumber(p_entry.buy) or 0,
                tonumber(p_entry.min) or 0,
                tonumber(p_entry.max) or 0,
                tostring(p_entry.confidence or "low"),
                tonumber(p_entry.deals) or 0,
                tonumber(p_entry.vol) or 0,
                tonumber(p_entry.price) or 0
            }, "\1")
        end
    end
    return true, table.concat(lines, "\n")
end

local function finalizeItemNamesConfig()
    local sell_config_changed = false
    for _, item in ipairs(UI.config_sell) do
        local item_id = item.model_id or item.index
        local db_name = item_id and UI.item_names[tostring(item_id)]
        if db_name and item.name ~= db_name then
            item.name = db_name
            sell_config_changed = true
        end
    end
    local buy_config_changed = false
    for _, item in ipairs(UI.config_buy) do
        local item_id = item.model_id or item.index
        local db_name = item_id and UI.item_names[tostring(item_id)]
        if db_name and item.name ~= db_name then
            item.name = db_name
            buy_config_changed = true
        end
    end
    if sell_config_changed then saveJsonFile(UI.PATH_CFG_SELL, UI.config_sell) end
    if buy_config_changed then saveJsonFile(UI.PATH_CFG_BUY, UI.config_buy) end
    ui_cache_sell.query = nil
    ui_cache_sell.index = nil
    ui_cache_buy.query = nil
    ui_cache_buy.index = nil
    for _, shop in ipairs(StateMarket.shops_list) do
        if shop.sell_list then
            for _, item in ipairs(shop.sell_list) do
                if item.model_id and UI.item_names[tostring(item.model_id)] and tostring(item.name):find("^Предмет_%d+$") then
                    item.name = UI.item_names[tostring(item.model_id)]
                    item.base_name = item.name
                end
            end
        end
        if shop.buy_list then
            for _, item in ipairs(shop.buy_list) do
                if item.model_id and UI.item_names[tostring(item.model_id)] and tostring(item.name):find("^Предмет_%d+$") then
                    item.name = UI.item_names[tostring(item.model_id)]
                    item.base_name = item.name
                end
            end
        end
    end
    StateMarket.search_cache_key = nil
end

local function processItemNamesAsync()
    local names_path = UI.PATH_NAMES:gsub("\\", "/")
    local ok_th, th = pcall(function()
        return Dependencies.effil.thread(_itemsDbWorker)(names_path, package.path, package.cpath)
    end)
    local worker_ok, payload = false, nil
    if ok_th and th then
        while not State.is_terminating do
            local ok_s, st = pcall(function() return th:status() end)
            if not ok_s then break end
            if st == 'completed' then
                local ok_g, a, b = pcall(function() return th:get() end)
                if ok_g then
                    worker_ok = a == true
                    payload = b
                end
                break
            elseif st ~= 'running' and st ~= 'paused' then
                break
            end
            wait(0)
        end
    end
    local new_names = {}
    local new_reversed = {}
    local new_db = {}
    if worker_ok then
        if type(payload) == "string" and payload ~= "" then
            local processed = 0
            local slice_start = os.clock()
            local fields = {}
            for line in payload:gmatch("([^\n]+)") do
                if State.is_terminating then return end
                local n = fillFields1(line, fields)
                if n >= 2 then
                    local id_str = fields[1]
                    local final_name = fields[2]
                    new_names[id_str] = final_name
                    if final_name ~= "" then
                        local id_num = tonumber(id_str)
                        local clean_key = enhancedCleanItemName(final_name):lower()
                        new_reversed[clean_key] = id_num
                        local stripped_key = cleanItemName(final_name):lower()
                        if stripped_key ~= "" and not new_reversed[stripped_key] then
                            new_reversed[stripped_key] = id_num
                        end
                        if id_num then
                            new_db[#new_db + 1] = { name = final_name, index = id_num }
                        end
                    end
                end
                processed = processed + 1
                if processed % 1500 == 0 or (os.clock() - slice_start) >= 0.015 then
                    wait(0)
                    slice_start = os.clock()
                end
            end
        end
    else
        local raw_str = type(payload) == "string" and payload or readFileAsync(UI.PATH_NAMES)
        if type(raw_str) == "string" and raw_str ~= "" then
            local ok_dec, raw_names = pcall(Dependencies.cjson.decode, raw_str)
            wait(0)
            if ok_dec and type(raw_names) == "table" then
                local processed = 0
                local slice_start = os.clock()
                for k, v in pairs(raw_names) do
                    if State.is_terminating then return end
                    local id_str = tostring(k)
                    local raw_name = type(v) == "table" and (v.n or "") or tostring(v)
                    local final_name = utf8ToCp1251Fast(tostring(raw_name))
                    new_names[id_str] = final_name
                    if final_name ~= "" then
                        local id_num = tonumber(id_str)
                        local clean_key = enhancedCleanItemName(final_name):lower()
                        new_reversed[clean_key] = id_num
                        local stripped_key = cleanItemName(final_name):lower()
                        if stripped_key ~= "" and not new_reversed[stripped_key] then
                            new_reversed[stripped_key] = id_num
                        end
                        if id_num then
                            new_db[#new_db + 1] = { name = final_name, index = id_num }
                        end
                    end
                    processed = processed + 1
                    if processed % 1500 == 0 or (os.clock() - slice_start) >= 0.015 then
                        wait(0)
                        slice_start = os.clock()
                    end
                end
                wait(0)
                table.sort(new_db, function(a, b) return a.index < b.index end)
            end
        end
    end
    UI.item_names = new_names
    UI.item_names_reversed = new_reversed
    UI.db_items = new_db
    finalizeItemNamesConfig()
end

function loadItemNamesFromFile(on_done)
    lua_thread.create(function()
        processItemNamesAsync()
        if on_done then pcall(on_done) end
    end)
end

function startStartupCacheLoad()
    lua_thread.create(function()
        processItemNamesAsync()
        wait(0)
        local prices_path = UI.PATH_PRICES:gsub("\\", "/")
        local ok_th, th = pcall(function()
            return Dependencies.effil.thread(_pricesLoadWorker)(prices_path, package.path, package.cpath)
        end)
        local worker_ok, payload = false, nil
        if ok_th and th then
            while not State.is_terminating do
                local ok_s, st = pcall(function() return th:status() end)
                if not ok_s then break end
                if st == 'completed' then
                    local ok_g, a, b = pcall(function() return th:get() end)
                    if ok_g then
                        worker_ok = a == true
                        payload = b
                    end
                    break
                elseif st ~= 'running' and st ~= 'paused' then
                    break
                end
                wait(0)
            end
        end
        if worker_ok then
            if type(payload) == "string" and payload ~= "" then
                local new_prices = {}
                local new_by_id = {}
                local processed = 0
                local slice_start = os.clock()
                local fields = {}
                for line in payload:gmatch("([^\n]+)") do
                    if State.is_terminating then return end
                    local n = fillFields1(line, fields)
                    if n >= 12 then
                        local item_id = tonumber(fields[2]) or 0
                        local qt = tonumber(fields[3]) or -1
                        local entry = {
                            id = item_id,
                            qt = qt,
                            fair = tonumber(fields[4]) or 0,
                            sell = tonumber(fields[5]) or 0,
                            buy = tonumber(fields[6]) or 0,
                            min = tonumber(fields[7]) or 0,
                            max = tonumber(fields[8]) or 0,
                            confidence = fields[9],
                            deals = tonumber(fields[10]) or 0,
                            vol = tonumber(fields[11]) or 0,
                            price = tonumber(fields[12]) or 0,
                            source = "engine"
                        }
                        new_prices[fields[1]] = entry
                        if item_id > 0 then
                            if qt >= 0 then
                                new_by_id[tostring(item_id) .. "_q" .. tostring(qt)] = entry
                            else
                                new_by_id[item_id] = entry
                            end
                        end
                    end
                    processed = processed + 1
                    if processed % 1500 == 0 or (os.clock() - slice_start) >= 0.015 then
                        wait(0)
                        slice_start = os.clock()
                    end
                end
                UI.average_prices = new_prices
                UI.average_prices_by_id = new_by_id
            end
        else
            local prices_raw = type(payload) == "string" and payload or readFileAsync(UI.PATH_PRICES)
            if type(prices_raw) == "string" and prices_raw ~= "" then
                local ok_dec, loaded_prices = pcall(Dependencies.cjson.decode, prices_raw)
                wait(0)
                if ok_dec and type(loaded_prices) == "table" then
                    local new_by_id = {}
                    local processed = 0
                    local slice_start = os.clock()
                    for p_key, p_entry in pairs(loaded_prices) do
                        if State.is_terminating then return end
                        if type(p_entry) == "table" then
                            local pid = tonumber(p_entry.id) or 0
                            local qt = tonumber(p_entry.qt)
                            if not qt then
                                local q_str = tostring(p_key):match("%[Кач%.%s*(%d+)")
                                qt = q_str and getQualityTier(tonumber(q_str)) or -1
                                p_entry.qt = qt
                            end
                            if pid > 0 then
                                if qt >= 0 then
                                    new_by_id[tostring(pid) .. "_q" .. tostring(qt)] = p_entry
                                else
                                    new_by_id[pid] = p_entry
                                end
                            end
                        end
                        processed = processed + 1
                        if processed % 1500 == 0 or (os.clock() - slice_start) >= 0.015 then
                            wait(0)
                            slice_start = os.clock()
                        end
                    end
                    UI.average_prices = loaded_prices
                    UI.average_prices_by_id = new_by_id
                end
            end
        end
        UI.caches_loaded = true
    end)
end

function safeParseMarketItems(ids_tbl, counts_tbl, prices_tbl, names_tbl)
    local list = {}
    if type(ids_tbl) ~= "table" then return list end
    local function pushEntry(k)
        local model_id = tonumber(ids_tbl[k]) or 0
        if model_id <= 0 then return end
        local c_val = type(counts_tbl) == "table" and (counts_tbl[k] or counts_tbl[tostring(k)] or counts_tbl[tonumber(k)] or 0) or 0
        local p_val = type(prices_tbl) == "table" and (prices_tbl[k] or prices_tbl[tostring(k)] or prices_tbl[tonumber(k)] or 0) or 0
        local n_val = type(names_tbl) == "table" and (names_tbl[k] or names_tbl[tostring(k)] or names_tbl[tonumber(k)]) or nil
        local item_name = UI.item_names[tostring(model_id)] or ("Предмет_" .. tostring(model_id))
        if type(n_val) == "string" and n_val ~= "" then
            item_name = utf8ToCp1251Fast(n_val)
        end
        local meta = parseItemMetadata(item_name)
        list[#list + 1] = {
            name = item_name,
            base_name = (meta.base_name ~= "" and meta.base_name) or item_name,
            model_id = model_id,
            amount = tonumber(c_val) or 0,
            price = tonumber(p_val) or 0,
            enchant = meta.enchant,
            quality = meta.quality,
            transferred_from = meta.transferred_from
        }
    end
    local n_arr = #ids_tbl
    if n_arr > 0 then
        for k = 1, n_arr do
            pushEntry(k)
        end
    else
        local keys = {}
        for k, _ in pairs(ids_tbl) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end)
        for i = 1, #keys do
            pushEntry(keys[i])
        end
    end
    return list
end

function getPriceRecordForItem(item)
    if not item or type(UI.average_prices) ~= "table" then return nil end
    local mid = tonumber(item.model_id) or tonumber(item.index)
    local q_val = tonumber(item.quality)
    if (not q_val or q_val <= 0) and type(item.name) == "string" then
        local q_match = item.name:match("%[Кач%.%s*(%d+)")
        if q_match then q_val = tonumber(q_match) end
    end
    local q_tier = getQualityTier(q_val)
    if q_tier ~= nil then
        if mid and mid > 0 and UI.average_prices_by_id then
            local rec_q = UI.average_prices_by_id[tostring(mid) .. "_q" .. tostring(q_tier)]
            if rec_q then return rec_q end
        end
        if item.name then
            local base_clean = cleanItemName(stripItemMetadata(item.original_name or item.name))
            local tier_key = base_clean .. " [Кач. " .. q_tier .. "-" .. (q_tier + 99) .. "]"
            if UI.average_prices[tier_key] then return UI.average_prices[tier_key] end
            local lower_tier = to_lower(tier_key)
            for db_name, db_data in pairs(UI.average_prices) do
                if to_lower(db_name) == lower_tier then return db_data end
            end
        end
    end
    if mid and mid > 0 and UI.average_prices_by_id and UI.average_prices_by_id[mid] then
        return UI.average_prices_by_id[mid]
    end
    if not item.name then return nil end
    local target_name = stripItemMetadata(item.original_name or item.name)
    local clean_key_1 = enhancedCleanItemName(target_name)
    local clean_key_2 = cleanItemName(target_name)
    local found_data = UI.average_prices[clean_key_1] or UI.average_prices[clean_key_2]
    if not found_data then
        local lower_k = to_lower(clean_key_2)
        for db_name, db_data in pairs(UI.average_prices) do
            if to_lower(db_name) == lower_k then
                found_data = db_data
                break
            end
        end
    end
    return found_data
end

function getAveragePriceForItem(item, mode, strict)
    if not item or (not item.name and not item.model_id and not item.index) then return nil end
    mode = mode or "sell"
    local found_data = getPriceRecordForItem(item)
    if not found_data then return nil end
    local fair_val = tonumber(found_data.fair) or tonumber(found_data.price) or 0
    local final_price = nil
    if mode == "fair" then
        final_price = fair_val > 0 and fair_val or found_data.sell
    elseif mode == "sell" then
        final_price = found_data.sell
        if (not final_price or final_price == 0) and not strict then
            if fair_val > 0 then
                final_price = fair_val
            elseif found_data.buy and found_data.buy > 0 then
                final_price = math.floor(found_data.buy * 1.2)
            end
        end
    elseif mode == "buy" then
        final_price = found_data.buy
        if (not final_price or final_price == 0) and not strict then
            local base = (found_data.sell and found_data.sell > 0) and found_data.sell or fair_val
            if base and base > 0 then
                final_price = math.floor(base * 0.8)
            end
        end
    end
    if (not final_price or final_price == 0) and not strict then
        final_price = fair_val > 0 and fair_val or found_data.price
    end
    if final_price and final_price > 0 then return final_price end
    return nil
end

local function _pricesParseWorker(body, prices_path, meta_path, now_ts, pkg_path, pkg_cpath)
    if pkg_path and pkg_path ~= '' then package.path = pkg_path end
    if pkg_cpath and pkg_cpath ~= '' then package.cpath = pkg_cpath end
    local ok_cjson, cjson = pcall(require, 'cjson')
    if not ok_cjson or not cjson then
        return false, 'no_cjson'
    end
    local ok_dec, data = pcall(cjson.decode, body)
    if not ok_dec or type(data) ~= 'table' then
        return true, 0, ''
    end
    local extra_map = {
        [0x0401] = 168, [0x0451] = 184, [0x0404] = 170, [0x0454] = 186,
        [0x0406] = 178, [0x0456] = 179, [0x0407] = 175, [0x0457] = 191,
        [0x0490] = 165, [0x0491] = 180, [0x2116] = 185, [0x2013] = 150,
        [0x2014] = 151, [0x2018] = 145, [0x2019] = 146, [0x201C] = 147,
        [0x201D] = 148, [0x201E] = 132, [0x2026] = 133, [0x00AB] = 171,
        [0x00BB] = 187
    }
    local function toCp1251(str)
        if type(str) ~= 'string' or not str:find("[\128-\255]") then return str end
        local out = {}
        local i, len = 1, #str
        while i <= len do
            local b1 = str:byte(i)
            if b1 < 0x80 then
                out[#out + 1] = string.char(b1)
                i = i + 1
            elseif b1 >= 0xC2 and b1 <= 0xDF and i + 1 <= len then
                local b2 = str:byte(i + 1)
                if b2 >= 0x80 and b2 <= 0xBF then
                    local cp = (b1 - 0xC0) * 64 + (b2 - 0x80)
                    if cp >= 0x0410 and cp <= 0x044F then
                        out[#out + 1] = string.char(cp - 0x0410 + 192)
                    elseif extra_map[cp] then
                        out[#out + 1] = string.char(extra_map[cp])
                    else
                        out[#out + 1] = "?"
                    end
                    i = i + 2
                else
                    return str
                end
            elseif b1 >= 0xE0 and b1 <= 0xEF and i + 2 <= len then
                local b2, b3 = str:byte(i + 1, i + 2)
                if b2 >= 0x80 and b2 <= 0xBF and b3 >= 0x80 and b3 <= 0xBF then
                    local cp = ((b1 - 0xE0) * 4096) + ((b2 - 0x80) * 64) + (b3 - 0x80)
                    out[#out + 1] = extra_map[cp] and string.char(extra_map[cp]) or "?"
                    i = i + 3
                else
                    return str
                end
            elseif b1 >= 0xF0 and b1 <= 0xF4 and i + 3 <= len then
                i = i + 4
            else
                return str
            end
        end
        return table.concat(out)
    end
    local prefixes = {
        "Улучшение оружия", "Унив. тюнинг", "Виз. тюнинг", "Тех. тюнинг", "Авто. номер",
        "Аксессуар", "Сертификат", "Приманка", "Саженец", "Улучшение",
        "Винила", "Объект", "Одежда", "Телефон", "Урожай", "Чертёж",
        "Предмет", "Актер", "Ларец", "Рыба", "Семя", "Туша", "Шкура", "Ящик"
    }
    local function cleanName(name)
        if not name or name == "" then return "" end
        name = name:gsub("{%x%x%x%x%x%x}", ""):gsub("^[оеш]?[втг]%s+", "")
        name = name:match("^%s*(.-)%s*$") or ""
        name = name:gsub("%s*%(x%d+%)", ""):gsub("%s*%(id:%s*%d+%)", ""):gsub("%s*%(%d+%s*шт%.?%)", "")
        name = name:gsub("^[Тт][Юю][Нн][Ии][Нн][Гг]%s+", "")
        for i = 1, #prefixes do
            local pfx = prefixes[i]
            local pat = "^[" .. pfx:sub(1, 1):upper() .. pfx:sub(1, 1):lower() .. "]" .. pfx:sub(2) .. "%s+"
            name = name:gsub(pat, "")
        end
        if name ~= "" then
            local fb = name:byte(1)
            if fb >= 224 and fb <= 255 then
                name = string.char(fb - 32) .. name:sub(2)
            elseif fb == 184 then
                name = string.char(168) .. name:sub(2)
            end
        end
        return name:match("^%s*(.-)%s*$") or name
    end
    local function roundClean(price)
        price = tonumber(price) or 0
        if price < 1000 then return math.floor(price / 10 + 0.5) * 10 end
        local step = 100
        if price >= 100000000 then step = 100000
        elseif price >= 10000000 then step = 10000
        elseif price >= 1000000 then step = 5000
        elseif price >= 100000 then step = 1000 end
        return math.floor(price / step + 0.5) * step
    end
    local function safeNum(v, def)
        if type(v) == "number" then return v end
        if type(v) == "string" then return tonumber(v) or def end
        return def
    end
    local new_prices = {}
    local lines = {}
    local count = 0
    for raw_name, info in pairs(data) do
        if type(info) == "table" and type(raw_name) == "string" then
            local clean_key = cleanName(toCp1251(raw_name)):gsub("[\1\n\r]", "")
            local item_id = safeNum(info.id, 0)
            local fair_price = safeNum(info.f, 0)
            local daily_sell = safeNum(info.s, 0)
            local daily_buy = safeNum(info.b, 0)
            local min_p = safeNum(info.min, 0)
            local max_p = safeNum(info.max, 0)
            local conf = type(info.conf) == "string" and info.conf or "low"
            local deals = safeNum(info.cnt, 0)
            local vol = safeNum(info.v, 0)
            if clean_key ~= "" and (fair_price > 0 or daily_sell > 0 or daily_buy > 0) then
                local base_sell = daily_sell > 0 and daily_sell or fair_price
                local qt = safeNum(info.qt, -1)
                if qt < 0 then
                    local q_str = clean_key:match("%[Кач%.%s*(%d+)")
                    qt = q_str and (math.floor(tonumber(q_str) / 100) * 100) or -1
                end
                local f_val = roundClean(fair_price > 0 and fair_price or base_sell)
                local s_val = roundClean(base_sell)
                local b_val = roundClean(daily_buy)
                local mn_val = roundClean(min_p)
                local mx_val = roundClean(max_p)
                local p_val = fair_price > 0 and fair_price or daily_sell
                new_prices[clean_key] = {
                    id = item_id, qt = qt, fair = f_val, sell = s_val, buy = b_val,
                    min = mn_val, max = mx_val, confidence = conf, deals = deals,
                    vol = vol, price = p_val, source = "engine"
                }
                lines[#lines + 1] = table.concat({
                    clean_key, item_id, qt, f_val, s_val, b_val, mn_val, mx_val, conf, deals, vol, p_val
                }, "\1")
                count = count + 1
            end
        end
    end
    if count > 0 then
        local ok_e, enc = pcall(cjson.encode, new_prices)
        if ok_e and type(enc) == "string" then
            local f1 = io.open(prices_path, "w")
            if f1 then f1:write(enc); f1:close() end
        end
        local ok_m, menc = pcall(cjson.encode, { last_update = now_ts })
        if ok_m and type(menc) == "string" then
            local f2 = io.open(meta_path, "w")
            if f2 then f2:write(menc); f2:close() end
        end
    end
    return true, count, table.concat(lines, "\n")
end

function api_DownloadAveragePrices()
    if not isTokenVerified() then
        if isTokenPresent() then
            ApiState.pending_manual_price_download = true
            if not ApiState.vip_checking_in_progress then checkVipStatus(Settings.api_key, 0) end
            sampAddChatMessage("{F0AD4E}[RMarket] {FFFFFF}Скачивание начнётся после проверки ключа.", -1)
        else
            sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Требуется привязка Telegram ключа!", -1)
        end
        return
    end
    if State.is_downloading_prices then return end
    local ip, port = sampGetCurrentServerAddress()
    local srv_id = normalizeServerId(ip .. ":" .. port)
    if srv_id == "Unknown" then
        warnUnknownServer()
        return
    end
    State.is_downloading_prices = true
    sampAddChatMessage("{F0AD4E}[RMarket] {FFFFFF}Скачивание средних цен...", -1)
    signedRequest("GET", "/get_prices?server=" .. url_encode(srv_id), nil, function(code, body)
        if code == 200 and body ~= "" then
            lua_thread.create(function()
                if not doesDirectoryExist(UI.ROOT_DIR) then pcall(function() Dependencies.lfs.mkdir(UI.ROOT_DIR) end) end
                local prices_path = UI.PATH_PRICES:gsub("\\", "/")
                local meta_path = UI.PATH_PRICE_META:gsub("\\", "/")
                local ok_th, th = pcall(function()
                    return Dependencies.effil.thread(_pricesParseWorker)(body, prices_path, meta_path, os.time(), package.path, package.cpath)
                end)
                local worker_ok, count, packed = false, 0, ""
                if ok_th and th then
                    while not State.is_terminating do
                        local ok_s, st = pcall(function() return th:status() end)
                        if not ok_s then break end
                        if st == 'completed' then
                            local ok_g, a, b, c = pcall(function() return th:get() end)
                            if ok_g and a then
                                worker_ok = true
                                count = tonumber(b) or 0
                                packed = tostring(c or "")
                            end
                            break
                        elseif st ~= 'running' and st ~= 'paused' then
                            break
                        end
                        wait(0)
                    end
                end
                if worker_ok then
                    if count > 0 and packed ~= "" then
                        local new_prices = {}
                        local new_prices_by_id = {}
                        local processed = 0
                        local slice_start = os.clock()
                        local fields = {}
                        for line in packed:gmatch("([^\n]+)") do
                            if State.is_terminating then
                                State.is_downloading_prices = false
                                return
                            end
                            local n = fillFields1(line, fields)
                            if n >= 12 then
                                local item_id = tonumber(fields[2]) or 0
                                local qt = tonumber(fields[3]) or -1
                                local entry = {
                                    id = item_id,
                                    qt = qt,
                                    fair = tonumber(fields[4]) or 0,
                                    sell = tonumber(fields[5]) or 0,
                                    buy = tonumber(fields[6]) or 0,
                                    min = tonumber(fields[7]) or 0,
                                    max = tonumber(fields[8]) or 0,
                                    confidence = fields[9],
                                    deals = tonumber(fields[10]) or 0,
                                    vol = tonumber(fields[11]) or 0,
                                    price = tonumber(fields[12]) or 0,
                                    source = "engine"
                                }
                                new_prices[fields[1]] = entry
                                if item_id > 0 then
                                    if qt >= 0 then
                                        new_prices_by_id[tostring(item_id) .. "_q" .. tostring(qt)] = entry
                                    else
                                        new_prices_by_id[item_id] = entry
                                    end
                                end
                            end
                            processed = processed + 1
                            if processed % 1500 == 0 or (os.clock() - slice_start) >= 0.015 then
                                wait(0)
                                slice_start = os.clock()
                            end
                        end
                        UI.average_prices = new_prices
                        UI.average_prices_by_id = new_prices_by_id
                        sampAddChatMessage("{5CB85C}[RMarket] {FFFFFF}Средние цены успешно обновлены (" .. count .. ")!", -1)
                    else
                        sampAddChatMessage("{F0AD4E}[RMarket] {FFFFFF}Сервер вернул пустой список цен.", -1)
                    end
                else
                    local ok_dec, data = pcall(Dependencies.cjson.decode, body)
                    wait(0)
                    if ok_dec and type(data) == "table" and next(data) ~= nil then
                        local fallback_count = 0
                        local processed = 0
                        local new_prices = {}
                        local new_prices_by_id = {}
                        local function safeNum(v, def)
                            if type(v) == "number" then return v end
                            if type(v) == "string" then return tonumber(v) or def end
                            return def
                        end
                        for raw_name, info in pairs(data) do
                            if State.is_terminating then
                                State.is_downloading_prices = false
                                return
                            end
                            if type(info) == "table" and type(raw_name) == "string" then
                                local clean_key = cleanItemName(utf8ToCp1251Fast(raw_name))
                                local item_id = safeNum(info.id, 0)
                                local fair_price = safeNum(info.f, 0)
                                local daily_sell = safeNum(info.s, 0)
                                local daily_buy = safeNum(info.b, 0)
                                local min_p = safeNum(info.min, 0)
                                local max_p = safeNum(info.max, 0)
                                local conf = type(info.conf) == "string" and info.conf or "low"
                                local deals = safeNum(info.cnt, 0)
                                local vol = safeNum(info.v, 0)
                                if fair_price > 0 or daily_sell > 0 or daily_buy > 0 then
                                    local base_sell = daily_sell > 0 and daily_sell or fair_price
                                    local qt = safeNum(info.qt, -1)
                                    if qt < 0 then
                                        local q_str = clean_key:match("%[Кач%.%s*(%d+)")
                                        qt = q_str and getQualityTier(tonumber(q_str)) or -1
                                    end
                                    local entry = {
                                        id = item_id,
                                        qt = qt,
                                        fair = roundPriceToClean(fair_price > 0 and fair_price or base_sell),
                                        sell = roundPriceToClean(base_sell),
                                        buy = roundPriceToClean(daily_buy),
                                        min = roundPriceToClean(min_p),
                                        max = roundPriceToClean(max_p),
                                        confidence = conf,
                                        deals = deals,
                                        vol = vol,
                                        price = fair_price > 0 and fair_price or daily_sell,
                                        source = "engine"
                                    }
                                    new_prices[clean_key] = entry
                                    if item_id > 0 then
                                        if qt >= 0 then
                                            new_prices_by_id[tostring(item_id) .. "_q" .. tostring(qt)] = entry
                                        else
                                            new_prices_by_id[item_id] = entry
                                        end
                                    end
                                    fallback_count = fallback_count + 1
                                end
                            end
                            processed = processed + 1
                            if processed % 50 == 0 then wait(0) end
                        end
                        if fallback_count > 0 then
                            UI.average_prices = new_prices
                            UI.average_prices_by_id = new_prices_by_id
                            wait(0)
                            saveJsonFile(UI.PATH_PRICES, UI.average_prices)
                            wait(0)
                            saveJsonFile(UI.PATH_PRICE_META, { last_update = os.time() })
                            sampAddChatMessage("{5CB85C}[RMarket] {FFFFFF}Средние цены успешно обновлены (" .. fallback_count .. ")!", -1)
                        else
                            sampAddChatMessage("{F0AD4E}[RMarket] {FFFFFF}Сервер вернул пустой список цен.", -1)
                        end
                    else
                        sampAddChatMessage("{F0AD4E}[RMarket] {FFFFFF}Нет данных о сделках на этом сервере.", -1)
                    end
                end
                State.is_downloading_prices = false
            end)
        elseif code == 401 then
            State.is_downloading_prices = false
            handleUnauthorizedResponse()
            sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Ключ не подтвержден.", -1)
        else
            State.is_downloading_prices = false
            sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Ошибка сети при скачивании цен (HTTP " .. tostring(code) .. ").", -1)
        end
    end)
end

local function marketShopKey(server_id, nickname)
    return tostring(server_id or "") .. "\0" .. tostring(nickname or "")
end

local function makeMarketShopObject(shop, key)
    local sell_list = safeParseMarketItems(shop.items_sell, shop.count_sell, shop.price_sell, shop.names_sell)
    local buy_list = safeParseMarketItems(shop.items_buy, shop.count_buy, shop.price_buy, shop.names_buy)
    if #sell_list == 0 and #buy_list == 0 then return nil end
    local nickname = utf8ToCp1251Fast(shop.username or shop.user or "Unknown")
    local server_id = shop.serverId or shop.server_id
    local is_vip = shop.vip or false
    if is_vip then
        if not ApiState.vip_users_cache[nickname] then ApiState.vip_users_cache[nickname] = 1 end
        if not ApiState.vip_users_cache[nickname:gsub(" ", "_")] then ApiState.vip_users_cache[nickname:gsub(" ", "_")] = 1 end
    end
    return {
        _market_key = key or marketShopKey(server_id, nickname),
        nickname = nickname,
        serverId = server_id,
        vip = is_vip,
        is_passive = shop.is_passive or false,
        sell_count = #sell_list,
        buy_count = #buy_list,
        sell_list = sell_list,
        buy_list = buy_list,
        playerId = shop.playerId
    }
end

local function isArbitrageBlacklisted(item_name)
    local clean = cleanItemName(stripItemMetadata(item_name or ""))
    for _, b_name in ipairs(StateArbitrage.blacklist) do
        if b_name == clean then return true end
    end
    return false
end

function api_FetchArbitrage(silent)
    if not isTokenVerified() or not isVerifiedVip() then
        StateArbitrage.list = {}
        StateArbitrage.is_loading = false
        return
    end
    if StateArbitrage.is_loading then return end
    local ip, port = sampGetCurrentServerAddress()
    local srv_id = normalizeServerId(ip .. ":" .. port)
    if srv_id == "Unknown" then
        warnUnknownServer()
        return
    end
    StateArbitrage.is_loading = true
    StateArbitrage.last_error = nil
    local sort_keys = { "profit", "roi", "qty" }
    local sort_param = sort_keys[StateArbitrage.sort_mode] or "profit"
    local tax_param = tonumber(StateArbitrage.tax_pct) or 8
    local url = "/vip_analytics?action=arbitrage&server=" .. url_encode(srv_id) .. "&tax=" .. tostring(tax_param) .. "&sort=" .. sort_param
    signedRequest("GET", url, nil, function(status, body)
        if status == 200 and body ~= "" then
            lua_thread.create(function()
                local ok_dec, raw = pcall(Dependencies.cjson.decode, body)
                wait(0)
                if ok_dec and type(raw) == "table" then
                    if raw.error == "vip_required" then
                        ApiState.is_vip = false
                        ApiState.server_vip_verified = false
                        StateArbitrage.list = {}
                        StateArbitrage.is_loading = false
                        return
                    end
                    local out = {}
                    local slice_start = os.clock()
                    for idx, row in ipairs(raw) do
                        if State.is_terminating then
                            StateArbitrage.is_loading = false
                            return
                        end
                        if type(row) == "table" then
                            out[#out + 1] = {
                                name = utf8ToCp1251Fast(tostring(row.name or "")),
                                model_id = tonumber(row.model_id) or 0,
                                seller_nick = utf8ToCp1251Fast(tostring(row.seller_nick or "Unknown")),
                                buyer_nick = utf8ToCp1251Fast(tostring(row.buyer_nick or "Unknown")),
                                server_id = tostring(row.server_id or srv_id),
                                buy_from_price = tonumber(row.buy_from_price) or 0,
                                sell_to_price = tonumber(row.sell_to_price) or 0,
                                net_received = tonumber(row.net_received) or 0,
                                tax_pct = tonumber(row.tax_pct) or tax_param,
                                profit_one = tonumber(row.profit_one) or 0,
                                max_qty = tonumber(row.max_qty) or 1,
                                total_profit = tonumber(row.total_profit) or 0,
                                roi = tonumber(row.roi) or 0
                            }
                        end
                        if idx % 500 == 0 or (os.clock() - slice_start) >= 0.015 then
                            wait(0)
                            slice_start = os.clock()
                        end
                    end
                    StateArbitrage.list = out
                    StateArbitrage.last_fetch = os.time()
                    StateArbitrage.is_loading = false
                    if not silent then
                        sampAddChatMessage("{5CB85C}[RMarket] {FFFFFF}Арбитраж обновлен (" .. #out .. " связок)!", -1)
                    end
                    return
                end
                StateArbitrage.is_loading = false
                StateArbitrage.last_error = "decode_error"
            end)
        elseif status == 403 then
            ApiState.is_vip = false
            ApiState.server_vip_verified = false
            StateArbitrage.list = {}
            StateArbitrage.is_loading = false
            if not silent then
                sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Арбитраж доступен только для VIP!", -1)
            end
        elseif status == 401 then
            StateArbitrage.is_loading = false
            handleUnauthorizedResponse()
        else
            StateArbitrage.is_loading = false
            StateArbitrage.last_error = "http_" .. tostring(status)
            if not silent then
                sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Ошибка загрузки арбитража (HTTP " .. tostring(status) .. ").", -1)
            end
        end
    end)
end

function api_FetchMarketList(silent)
    if not isTokenVerified() then
        StateMarket.is_loading = false
        return
    end
    if StateMarket.is_loading then return end
    StateMarket.is_loading = true
    local ip, port = sampGetCurrentServerAddress()
    StateMarket.current_server_id = normalizeServerId(ip .. ":" .. port)
    StateMarket.request_id = (StateMarket.request_id or 0) + 1
    local request_id = StateMarket.request_id
    StateMarket.request_started_at = os.time()
    StateMarket.loading_started_at = os.clock()
    StateMarket.loading_stage = "handshake"
    StateMarket.loading_response_bytes = 0
    StateMarket.request_silent = silent == true
    StateMarket.next_auto_refresh_at = os.time() + 60

    local handshake_nonce = string.format("m%d-%d-%d", os.time(), math.floor(os.clock() * 1000), request_id)
    local request_cursor = 0
    local snapshot_id, snapshot_time = 0, 0
    local base_snapshot_id = tonumber(StateMarket.loaded_snapshot_id) or 0
    local base_snapshot_time = tonumber(StateMarket.loaded_snapshot_time) or 0
    local base_snapshot_epoch = StateMarket.loaded_snapshot_epoch or ""
    local target_snapshot_epoch = ""
    local transfer_mode = "full"
    local selected_srv_param = "ALL"
    if StateMarket.server_filter_idx > 0 and UI.RODINA_SERVERS_DATA[StateMarket.server_filter_idx] then
        selected_srv_param = UI.RODINA_SERVERS_DATA[StateMarket.server_filter_idx].id
    end
    local received_shops = {}
    local received_changes = {}
    local page_retry = 0

    local function failMarketTransfer(error_text)
        if request_id ~= StateMarket.request_id then return end
        StateMarket.request_started_at = 0
        StateMarket.last_error = true
        StateMarket.loading_stage = "error"
        StateMarket.refresh_failures = StateMarket.refresh_failures + 1
        StateMarket.next_auto_refresh_at = os.time() + math.min(60 * (2 ^ math.min(StateMarket.refresh_failures - 1, 4)), 600)
        StateMarket.is_loading = false
        if not silent then
            sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Ошибка загрузки маркета: " .. tostring(error_text), -1)
        end
    end

    local sendHandshake
    local requestMarketPage

    requestMarketPage = function()
        if request_id ~= StateMarket.request_id then return end
        local expected_cursor = request_cursor
        StateMarket.request_started_at = os.time()
        StateMarket.loading_stage = "request"
        local page_url = "/marketplace?action=list&batch=1&limit=1000&format=compact"
            .. "&request_id=" .. tostring(request_id)
            .. "&protocol=2"
            .. "&server=" .. url_encode(selected_srv_param)
            .. "&cursor=" .. tostring(expected_cursor)
            .. "&snapshot_id=" .. tostring(snapshot_id)
            .. "&snapshot_time=" .. tostring(snapshot_time)
            .. (transfer_mode == "delta" and ("&delta=1&base_snapshot_id=" .. tostring(base_snapshot_id)) or "")
            .. "&t=" .. tostring(os.time())

        signedRequest("GET", page_url, nil, function(status, response_text)
            if request_id ~= StateMarket.request_id or expected_cursor ~= request_cursor then return end
            StateMarket.request_started_at = 0
            response_text = type(response_text) == "string" and response_text or ""
            StateMarket.loading_response_bytes = StateMarket.loading_response_bytes + #response_text
            StateMarket.loading_stage = "processing"

            if status == 403 or status == 409 then
                base_snapshot_id = 0
                base_snapshot_time = 0
                base_snapshot_epoch = ""
                received_changes = {}
                received_shops = {}
                request_cursor = 0
                snapshot_id, snapshot_time = 0, 0
                transfer_mode = "full"
                page_retry = 0
                sendHandshake(0)
                return
            end

            if status == 401 then
                handleUnauthorizedResponse()
                failMarketTransfer("HTTP 401")
                return
            end

            if status >= 500 or status == 0 then
                if page_retry < 2 then
                    page_retry = page_retry + 1
                    Tasks.add("market_page_retry", function()
                        if request_id == StateMarket.request_id then requestMarketPage() end
                    end, 500 * page_retry)
                    return
                end
                failMarketTransfer("HTTP " .. tostring(status))
                return
            end

            if status == 200 then
                lua_thread.create(function()
                    if request_id ~= StateMarket.request_id then return end
                    local ok_p, page = pcall(Dependencies.cjson.decode, response_text)
                    wait(0)
                    if request_id ~= StateMarket.request_id then return end
                    local page_rows = ok_p and type(page) == "table" and (transfer_mode == "delta" and page.changes or page.shops) or nil
                    if ok_p and type(page) == "table"
                        and page.type == "market_page_ack"
                        and tonumber(page.protocol) == 2
                        and tostring(page.request_id) == tostring(request_id)
                        and tonumber(page.cursor) == expected_cursor
                        and page.mode == transfer_mode
                        and type(page_rows) == "table" then
                        for idx, row in ipairs(page_rows) do
                            if transfer_mode == "delta" then
                                if type(row) ~= "table" or type(row[2]) ~= "string" then
                                    failMarketTransfer("invalid_delta_row")
                                    return
                                end
                                local key_cp = utf8ToCp1251Fast(row[2])
                                if row[1] == "delete" then
                                    received_changes[#received_changes + 1] = { op = "delete", key = key_cp }
                                elseif row[1] == "upsert" and type(row[3]) == "table" then
                                    local compact = row[3]
                                    received_changes[#received_changes + 1] = {
                                        op = "upsert",
                                        key = key_cp,
                                        shop = {
                                            username = compact[1], serverId = compact[2], vip = compact[3],
                                            is_passive = compact[4], items_sell = compact[5], count_sell = compact[6],
                                            price_sell = compact[7], items_buy = compact[8], count_buy = compact[9],
                                            price_buy = compact[10], playerId = compact[11],
                                            names_sell = compact[12], names_buy = compact[13]
                                        }
                                    }
                                else
                                    failMarketTransfer("unknown_delta_op")
                                    return
                                end
                            else
                                local shop = row
                                if type(row) == "table" and row[1] ~= nil then
                                    shop = {
                                        username = row[1], serverId = row[2], vip = row[3], is_passive = row[4],
                                        items_sell = row[5], count_sell = row[6], price_sell = row[7],
                                        items_buy = row[8], count_buy = row[9], price_buy = row[10], playerId = row[11],
                                        names_sell = row[12], names_buy = row[13]
                                    }
                                end
                                if type(shop) ~= "table" or type(shop.username) ~= "string" then
                                    failMarketTransfer("invalid_shop_row")
                                    return
                                end
                                received_shops[#received_shops + 1] = shop
                            end
                            if idx % 500 == 0 then wait(0) end
                        end
                        if page.has_more == true then
                            local next_cursor = tonumber(page.next_cursor)
                            if not next_cursor or next_cursor <= expected_cursor then
                                failMarketTransfer("invalid_next_cursor")
                                return
                            end
                            request_cursor = next_cursor
                            page_retry = 0
                            requestMarketPage()
                            return
                        end
                        StateMarket.loading_stage = "applying"
                        local new_shops = {}
                        local slice_start = os.clock()
                        if transfer_mode == "delta" then
                            local shops_by_key = {}
                            for _, shop in ipairs(StateMarket.shops_list or {}) do
                                local key = shop._market_key or marketShopKey(shop.serverId, shop.nickname)
                                shop._market_key = key
                                shops_by_key[key] = shop
                            end
                            for idx, change in ipairs(received_changes) do
                                if request_id ~= StateMarket.request_id then return end
                                if change.op == "delete" then
                                    shops_by_key[change.key] = nil
                                else
                                    local shop_obj = makeMarketShopObject(change.shop, change.key)
                                    if shop_obj then shops_by_key[change.key] = shop_obj end
                                end
                                if idx % 150 == 0 or (os.clock() - slice_start) >= 0.015 then
                                    wait(0)
                                    slice_start = os.clock()
                                end
                            end
                            for _, shop in ipairs(StateMarket.shops_list or {}) do
                                local key = shop._market_key or marketShopKey(shop.serverId, shop.nickname)
                                if shops_by_key[key] then
                                    table.insert(new_shops, shops_by_key[key])
                                    shops_by_key[key] = nil
                                end
                            end
                            for _, change in ipairs(received_changes) do
                                if change.op == "upsert" and shops_by_key[change.key] then
                                    table.insert(new_shops, shops_by_key[change.key])
                                    shops_by_key[change.key] = nil
                                end
                            end
                        else
                            for idx, shop in ipairs(received_shops) do
                                if request_id ~= StateMarket.request_id then return end
                                local shop_obj = makeMarketShopObject(shop)
                                if shop_obj then table.insert(new_shops, shop_obj) end
                                if idx % 150 == 0 or (os.clock() - slice_start) >= 0.015 then
                                    wait(0)
                                    slice_start = os.clock()
                                end
                            end
                        end
                        if request_id ~= StateMarket.request_id then return end
                        StateMarket.last_error = nil
                        StateMarket.refresh_failures = 0
                        StateMarket.next_auto_refresh_at = os.time() + 60
                        StateMarket.shops_list = new_shops
                        StateMarket.online_count = #new_shops
                        StateMarket.last_fetch = os.time()
                        StateMarket.loaded_snapshot_id = snapshot_id
                        StateMarket.loaded_snapshot_time = snapshot_time
                        StateMarket.loaded_snapshot_epoch = target_snapshot_epoch
                        StateMarket.is_loading = false
                        StateMarket.loading_stage = "ready"
                        StateMarket.search_cache_key = nil
                        if StateMarket.selected_shop then
                            local found = false
                            for _, s in ipairs(StateMarket.shops_list) do
                                if s.nickname == StateMarket.selected_shop.nickname and s.serverId == StateMarket.selected_shop.serverId then
                                    StateMarket.selected_shop = s
                                    found = true
                                    break
                                end
                            end
                            if not found then StateMarket.selected_shop = nil end
                        end
                        if not silent then
                            sampAddChatMessage("{5CB85C}[RMarket] {FFFFFF}Список лавок обновлен (" .. #new_shops .. ")!", -1)
                        end
                        return
                    end
                    failMarketTransfer("invalid_page_ack")
                end)
            else
                failMarketTransfer("HTTP " .. tostring(status))
            end
        end)
    end

    sendHandshake = function(attempt)
        if request_id ~= StateMarket.request_id then return end
        StateMarket.request_started_at = os.time()
        StateMarket.loading_stage = "handshake"
        local handshake_url = "/marketplace?action=handshake&nonce=" .. handshake_nonce .. "&protocol=2"
            .. "&server=" .. url_encode(selected_srv_param)
        if base_snapshot_id > 0 and base_snapshot_time > 0 and base_snapshot_epoch ~= "" then
            handshake_url = handshake_url
                .. "&base_snapshot_id=" .. tostring(base_snapshot_id)
                .. "&base_snapshot_time=" .. tostring(base_snapshot_time)
                .. "&base_epoch=" .. base_snapshot_epoch
        end
        handshake_url = handshake_url .. "&t=" .. tostring(os.time())
        signedRequest("GET", handshake_url, nil, function(status, response_text)
            if request_id ~= StateMarket.request_id then return end
            StateMarket.request_started_at = 0
            local ack = apiDecodeJson(response_text or "")
            if status == 200 and type(ack) == "table"
                and ack.type == "market_handshake_ack"
                and tonumber(ack.protocol) == 2
                and ack.nonce == handshake_nonce
                and type(ack.epoch) == "string"
                and (ack.mode == "unchanged" or ack.mode == "delta" or ack.mode == "full")
                and tonumber(ack.snapshot_id) ~= nil
                and tonumber(ack.snapshot_time) ~= nil then
                snapshot_id = math.floor(tonumber(ack.snapshot_id) or 0)
                snapshot_time = math.floor(tonumber(ack.snapshot_time) or 0)
                target_snapshot_epoch = ack.epoch
                if ack.mode == "unchanged"
                    and base_snapshot_id == snapshot_id
                    and base_snapshot_time == snapshot_time
                    and base_snapshot_epoch == target_snapshot_epoch then
                    StateMarket.is_loading = false
                    StateMarket.last_error = nil
                    StateMarket.last_fetch = os.time()
                    StateMarket.loading_stage = "ready"
                    StateMarket.next_auto_refresh_at = os.time() + 60
                    StateMarket.search_cache_key = nil
                    return
                end
                transfer_mode = ack.mode == "delta" and "delta" or "full"
                request_cursor = 0
                page_retry = 0
                received_shops = {}
                received_changes = {}
                requestMarketPage()
                return
            end
            if status == 401 then
                ApiState.key_valid = false
                ApiState.token_state = "invalid"
                ApiState.authenticated_loads_started = false
                failMarketTransfer("HTTP 401")
                return
            end
            if attempt >= 2 then
                failMarketTransfer("handshake_failed_" .. tostring(status))
                return
            end
            Tasks.add("market_handshake_retry", function()
                if request_id == StateMarket.request_id then sendHandshake(attempt + 1) end
            end, 500 * (attempt + 1))
        end)
    end

    sendHandshake(0)
end

function parseMobileMarketPrice(text)
    if type(text) == "number" then return math.floor(text + 0.5) end
    if type(text) ~= "string" then return tonumber(text) or 0 end
    local s = text:gsub("{.-}", ""):gsub("[%s\194\160$]", "")
    s = s:gsub("руб%.?", ""):gsub("р%.?", "")
    local num_str, suffix = s:match("([%d%,%.]+)(.*)")
    if not num_str then return tonumber((s:gsub("%D", ""))) or 0 end
    if suffix and suffix ~= "" then
        local lower_suf = to_lower(suffix)
        local _, k_c = lower_suf:gsub("[kк]", "")
        local _, m_c = lower_suf:gsub("[mм]", "")
        local has_mlrd = lower_suf:find("млрд", 1, true) ~= nil or lower_suf:find("b", 1, true) ~= nil
        local has_mln = lower_suf:find("млн", 1, true) ~= nil
        local has_tis = lower_suf:find("тыс", 1, true) ~= nil
        if has_mlrd or k_c >= 3 then
            local num = tonumber((num_str:gsub(",", "."))) or 0
            return math.floor(num * 1000000000 + 0.5)
        elseif has_mln or k_c == 2 or m_c >= 1 then
            local num = tonumber((num_str:gsub(",", "."))) or 0
            return math.floor(num * 1000000 + 0.5)
        elseif has_tis or k_c == 1 then
            local num = tonumber((num_str:gsub(",", "."))) or 0
            return math.floor(num * 1000 + 0.5)
        end
    end
    return tonumber((num_str:gsub("[%,%.]", ""))) or 0
end

function queueMarketplaceSync(immediate)
    Marketplace.dirty = true
    if immediate then
        Marketplace.sync_queued_at = 0
        Marketplace.last_sync = 0
    else
        Marketplace.sync_queued_at = os.time() + 2
    end
end

function appendMarketplaceItems(items, ids, counts, prices, names)
    local slots = {}
    for slot in pairs(items) do slots[#slots + 1] = tonumber(slot) or slot end
    table.sort(slots, function(a, b) return a < b end)
    for _, slot in ipairs(slots) do
        local item = items[slot] or items[tostring(slot)]
        if type(item) == "table" and (tonumber(item.amount) or 0) > 0 and (tonumber(item.price) or 0) >= 10 then
            ids[#ids + 1] = tonumber(item.model_id) or 0
            counts[#counts + 1] = math.floor(tonumber(item.amount) or 0)
            prices[#prices + 1] = math.floor(tonumber(item.price) or 0)
            names[#names + 1] = formatWireItemName(item)
        end
    end
end

function buildMarketplacePayload()
    local ip, port = sampGetCurrentServerAddress()
    local srv_id = normalizeServerId(ip .. ":" .. port)
    Marketplace.username = getSafeLocalNickname()
    Marketplace.server_id = srv_id
    if Marketplace.lavka_uid == 0 then Marketplace.lavka_uid = os.time() end
    local payload = {
        username = Marketplace.username,
        enabled = true,
        serverId = Marketplace.server_id,
        token = Marketplace.session_token or "",
        playerId = -1,
        LavkaUid = Marketplace.lavka_uid,
        vip = ApiState and ApiState.is_vip or false,
        items_sell = {},
        count_sell = {},
        price_sell = {},
        names_sell = {},
        items_buy = {},
        count_buy = {},
        price_buy = {},
        names_buy = {}
    }
    local ok, player_id = pcall(function()
        local found, id = sampGetPlayerIdByCharHandle(PLAYER_PED)
        return found and id or -1
    end)
    if ok then payload.playerId = player_id end
    appendMarketplaceItems(Marketplace.sell, payload.items_sell, payload.count_sell, payload.price_sell, payload.names_sell)
    appendMarketplaceItems(Marketplace.buy, payload.items_buy, payload.count_buy, payload.price_buy, payload.names_buy)
    return payload
end

function processMarketplaceSync(force)
    if Marketplace.sync_in_progress or Marketplace.clear_in_progress then return end
    if Marketplace.clear_pending then
        if os.time() >= Marketplace.clear_retry_at then
            local clear_payload = Marketplace.clear_pending
            Marketplace.clear_pending = nil
            sendMarketplaceClear(clear_payload)
        end
        return
    end
    if State.selling.active or State.buying.active or State.inventory_scan.active then return end
    if not Marketplace.enabled or not isTokenVerified() then return end

    local now = os.time()
    if not force and not Marketplace.dirty and (now - Marketplace.last_sync) < Marketplace.sync_interval then return end
    if not force and Marketplace.dirty and now < Marketplace.sync_queued_at then return end

    local payload = buildMarketplacePayload()
    if payload.username == "" or payload.username == "Unknown Player" or payload.serverId == "Unknown" then return end

    Marketplace.sync_in_progress = true
    Marketplace.dirty = false
    Marketplace.last_sync = now

    signedRequest("POST", "/marketplace?action=insert", payload, function(status, body)
        Marketplace.sync_in_progress = false
        if Marketplace.clear_pending then
            local clear_payload = Marketplace.clear_pending
            Marketplace.clear_pending = nil
            sendMarketplaceClear(clear_payload)
            return
        end
        if status == 200 and body ~= "" then
            local response = apiDecodeJson(body)
            if type(response) == "table" and response.token and Marketplace.session_token ~= response.token then
                Marketplace.session_token = response.token
                saveSessionToken()
            end
        elseif status == 401 or status == 403 then
            Marketplace.session_token = ""
            handleUnauthorizedResponse()
        else
            Marketplace.dirty = true
            Marketplace.sync_queued_at = os.time() + 15
        end
    end)
end

function processMarketplacePing()
    if not isTokenVerified() then return end
    if not Marketplace.enabled or not Marketplace.session_token or Marketplace.session_token == "" then return end
    local now = os.time()
    if now < (Marketplace.last_ping + Marketplace.ping_interval) then return end
    Marketplace.last_ping = now
    local ip, port = sampGetCurrentServerAddress()
    local srv_id = Marketplace.server_id ~= "Unknown" and Marketplace.server_id or normalizeServerId(ip .. ":" .. port)
    local uname = Marketplace.username ~= "" and Marketplace.username or getSafeLocalNickname()
    if uname == "Unknown Player" or srv_id == "Unknown" then return end
    signedRequest("POST", "/marketplace?action=ping", {
        username = uname,
        serverId = srv_id,
        token = Marketplace.session_token
    }, function(status)
        if status == 404 or status == 403 then
            Marketplace.session_token = ""
            Marketplace.last_sync = 0
            saveSessionToken()
        else
            saveLiveShopState()
        end
    end)
end

function sendMarketplaceClear(payload)
    Marketplace.clear_in_progress = true
    signedRequest("POST", "/marketplace?action=insert", payload, function(status, body)
        Marketplace.clear_in_progress = false
        local response = apiDecodeJson(body or "")
        if status ~= 200 or type(response) ~= "table" or response.status ~= "cleared" then
            Marketplace.clear_pending = payload
            Marketplace.clear_retry_at = os.time() + 15
        end
    end)
end

function clearMobileMarketplace(force)
    if not Marketplace.enabled and not force then return end
    if Marketplace.is_cleared and not force then return end
    local username = Marketplace.username ~= "" and Marketplace.username or getSafeLocalNickname()
    if not username or username == "" or username == "Unknown Player" then return end
    local server_id = Marketplace.server_id
    if server_id == "Unknown" then
        local ip, port = sampGetCurrentServerAddress()
        server_id = normalizeServerId(ip .. ":" .. port)
    end
    local payload = {
        username = username,
        serverId = server_id,
        enabled = false,
        token = Marketplace.session_token,
        items_sell = {},
        count_sell = {},
        price_sell = {},
        items_buy = {},
        count_buy = {},
        price_buy = {}
    }
    Marketplace.enabled = false
    Marketplace.is_cleared = true
    Marketplace.publish_sell = false
    Marketplace.publish_buy = false
    Marketplace.dirty = false
    Marketplace.sell = {}
    Marketplace.buy = {}
    Marketplace.sell_seen = false
    Marketplace.buy_seen = false
    Marketplace.pending_cef = {}
    Marketplace.session_token = ""
    Marketplace.lavka_uid = 0
    Marketplace.clear_retry_at = 0
    saveSessionToken()
    saveLiveShopState()
    local normalized_name = username:gsub(" ", "_"):lower()
    for index = #StateMarket.shops_list, 1, -1 do
        local shop = StateMarket.shops_list[index]
        if (shop.nickname or ""):gsub(" ", "_"):lower() == normalized_name
            and tostring(shop.serverId):lower() == tostring(server_id):lower() then
            if StateMarket.selected_shop == shop then StateMarket.selected_shop = nil end
            table.remove(StateMarket.shops_list, index)
        end
    end
    if Marketplace.sync_in_progress then
        Marketplace.clear_pending = payload
    else
        sendMarketplaceClear(payload)
    end
end

function api_SubmitPassiveShop()
    if not isTokenVerified() then return end
    if not Marketplace.current_shop_owner or Marketplace.current_shop_owner == "" then return end
    local ip, port = sampGetCurrentServerAddress()
    local server_id = normalizeServerId(ip .. ":" .. port)
    if server_id == "Unknown" then return end
    local s_ids, s_counts, s_prices, s_titles = {}, {}, {}, {}
    local b_ids, b_counts, b_prices, b_titles = {}, {}, {}, {}
    for _, item in ipairs(Marketplace.remote_shop_items) do
        if item.model_id and item.amount and item.raw_price and item.raw_price >= 10 then
            if item.shop_type == 9 then
                table.insert(s_ids, tonumber(item.model_id))
                table.insert(s_counts, tonumber(item.amount) or 1)
                table.insert(s_prices, tonumber(item.raw_price) or 0)
                table.insert(s_titles, formatWireItemName(item))
            elseif item.shop_type == 10 then
                table.insert(b_ids, tonumber(item.model_id))
                table.insert(b_counts, tonumber(item.amount) or 1)
                table.insert(b_prices, tonumber(item.raw_price) or 0)
                table.insert(b_titles, cleanItemName(item.name or ""))
            end
        end
    end
    if #s_ids == 0 and #b_ids == 0 then return end
    signedRequest("POST", "/marketplace?action=insert_passive", {
        username = Marketplace.current_shop_owner,
        enabled = true,
        serverId = server_id,
        token = "",
        playerId = tonumber(Marketplace.current_shop_id) or -1,
        LavkaUid = 0,
        vip = false,
        items_sell = s_ids,
        count_sell = s_counts,
        price_sell = s_prices,
        names_sell = s_titles,
        items_buy = b_ids,
        count_buy = b_counts,
        price_buy = b_prices,
        names_buy = b_titles
    })
end

function captureMarketplaceCEF(msgId, subId, data)
    if msgId == 6 and subId == 0 and type(data.text) == "string" then
        local txt = ensureCP1251(data.text)
        if txt:find("Вы завершили торговлю", 1, true) then
            clearMobileMarketplace(true)
            return
        end
        parseSuccessTradeNotification(txt, "cef_success")
        return
    end
    if msgId ~= 60 then return end

    if State.shop_copy.active then
        if subId == 1 and type(data.name) == "string" then
            shopCopyHandleEvent("event.inventory.playerInventory", { { action = 1, data = data } })
        elseif (subId == 0 or subId == 2) and type(data.items) == "table" then
            shopCopyHandleEvent("event.inventory.playerInventory", { { action = subId, data = data } })
        end
    end

    if subId == 1 and type(data.name) == "string" then
        local raw_name = cleanTextColors(ensureCP1251(data.name))
        if raw_name:find("_") and #raw_name >= 3 and #raw_name <= 24 and not raw_name:find(" ") and not raw_name:match("^%d+$") then
            Marketplace.owner_name = raw_name
            local my_nick = getSafeLocalNickname():gsub(" ", "_")
            if raw_name:lower() ~= my_nick:lower() then
                if Marketplace.current_shop_owner ~= raw_name then
                    Marketplace.current_shop_owner = raw_name
                    Marketplace.current_shop_id = -1
                    local cur_type = Marketplace.last_updated_type
                    for i = #Marketplace.remote_shop_items, 1, -1 do
                        if Marketplace.remote_shop_items[i].shop_type ~= cur_type then
                            table.remove(Marketplace.remote_shop_items, i)
                        end
                    end
                end
                Tasks.remove_by_name("submit_passive_shop")
                Tasks.add("submit_passive_shop", api_SubmitPassiveShop, 2500)
            else
                replayPendingMarketplaceCEF()
            end
        end
        return
    end

    if (subId ~= 0 and subId ~= 2) or type(data.items) ~= "table"
        or (tonumber(data.type) ~= 9 and tonumber(data.type) ~= 10) then return end

    local ip, port = sampGetCurrentServerAddress()
    local server_id = normalizeServerId(ip .. ":" .. port)
    if server_id == "Unknown" then
        warnUnknownServer()
        return
    end

    local shop_type = tonumber(data.type)
    local now = os.clock()
    local time_since_last = now - (Marketplace.last_packet_time or 0)
    local is_same_sequence = (time_since_last < 2.0) and (Marketplace.last_updated_type == shop_type)
    Marketplace.last_packet_time = now
    Marketplace.last_updated_type = shop_type

    if subId == 0 and not is_same_sequence then
        if time_since_last > 15.0 then
            Marketplace.current_shop_owner = nil
            Marketplace.remote_shop_items = {}
        else
            for i = #Marketplace.remote_shop_items, 1, -1 do
                if Marketplace.remote_shop_items[i].shop_type == shop_type then
                    table.remove(Marketplace.remote_shop_items, i)
                end
            end
        end
    end

    for _, item in ipairs(data.items) do
        local slot = tonumber(item.slot)
        if slot ~= nil then
            if tonumber(item.available) == 1 and tonumber(item.item) then
                local model_id = tonumber(item.item)
                local item_name = UI.item_names[tostring(model_id)] or ("Предмет_" .. model_id)
                local raw_price_text = item.text and ensureCP1251(tostring(item.text)) or "0"
                local real_price = parseMobileMarketPrice(raw_price_text)
                local amount = tonumber(item.amount) or tonumber(item.count) or 1
                local q_val = tonumber(item.quality)
                if not q_val or q_val <= 0 then q_val = nil end
                local e_val = tonumber(item.enchant)
                if not e_val or e_val <= 0 then e_val = nil end
                local new_entry = {
                    name = item_name,
                    model_id = model_id,
                    slot = slot,
                    amount = amount,
                    raw_price = real_price,
                    shop_type = shop_type,
                    quality = q_val,
                    enchant = e_val
                }
                local found_idx = nil
                for i, existing in ipairs(Marketplace.remote_shop_items) do
                    if existing.slot == slot and existing.shop_type == shop_type then
                        found_idx = i
                        break
                    end
                end
                if found_idx then
                    Marketplace.remote_shop_items[found_idx] = new_entry
                else
                    table.insert(Marketplace.remote_shop_items, new_entry)
                end
            elseif tonumber(item.available) == 0 then
                for i = #Marketplace.remote_shop_items, 1, -1 do
                    if Marketplace.remote_shop_items[i].slot == slot and Marketplace.remote_shop_items[i].shop_type == shop_type then
                        table.remove(Marketplace.remote_shop_items, i)
                        break
                    end
                end
            end
        end
    end

    local local_name = getSafeLocalNickname():gsub(" ", "_")
    if local_name == "Unknown_Player" or not Marketplace.owner_name then
        if #Marketplace.pending_cef < 16 then
            Marketplace.pending_cef[#Marketplace.pending_cef + 1] = { sub_id = subId, data = data }
        end
        return
    end
    local owner = Marketplace.owner_name:gsub(" ", "_"):lower()
    if owner ~= local_name:lower() then
        Marketplace.pending_cef = {}
        return
    end

    local is_sell = (shop_type == 9)
    if subId == 0 and not is_same_sequence then
        if is_sell then Marketplace.sell = {} else Marketplace.buy = {} end
    end
    local target = is_sell and Marketplace.sell or Marketplace.buy
    local has_active_items = false
    for _, item in ipairs(data.items) do
        local slot = tonumber(item.slot)
        if slot ~= nil then
            if tonumber(item.available) == 1 and tonumber(item.item) then
                has_active_items = true
                local model_id = tonumber(item.item)
                local name = UI.item_names[tostring(model_id)] or ("Предмет_" .. model_id)
                local q_val = tonumber(item.quality)
                if not q_val or q_val <= 0 then q_val = nil end
                local e_val = tonumber(item.enchant)
                if not e_val or e_val <= 0 then e_val = nil end
                target[slot] = {
                    model_id = model_id,
                    name = name,
                    amount = tonumber(item.amount) or tonumber(item.count) or 1,
                    price = parseMobileMarketPrice(item.text and ensureCP1251(tostring(item.text)) or "0"),
                    quality = q_val,
                    enchant = e_val
                }
            elseif tonumber(item.available) == 0 then
                target[slot] = nil
            end
        end
    end

    if has_active_items then
        Marketplace.enabled = true
        Marketplace.is_cleared = false
        if is_sell then Marketplace.publish_sell = true else Marketplace.publish_buy = true end
    end
    if not Marketplace.enabled then return end

    Marketplace.username = getSafeLocalNickname()
    Marketplace.server_id = server_id
    if Marketplace.lavka_uid == 0 then Marketplace.lavka_uid = os.time() end
    if is_sell then Marketplace.sell_seen = true else Marketplace.buy_seen = true end
    saveLiveShopState()
    queueMarketplaceSync()
end

function replayPendingMarketplaceCEF()
    local local_name = getSafeLocalNickname():gsub(" ", "_")
    if local_name == "Unknown_Player" or not Marketplace.owner_name then return end
    if Marketplace.owner_name:gsub(" ", "_"):lower() ~= local_name:lower() then
        Marketplace.pending_cef = {}
        return
    end
    local pending = Marketplace.pending_cef
    Marketplace.pending_cef = {}
    for _, packet in ipairs(pending) do
        captureMarketplaceCEF(60, packet.sub_id, packet.data)
    end
end

function trimText(text)
    return text:match("^%s*(.-)%s*$")
end

function parseStatsDialog(text)
    local data = { level = 0, vip = "Нет", cash = 0, bank = 0, deposit = 0, job = "Нет", org = "Нет", fam = "Нет" }
    for line in text:gmatch("[^\r\n]+") do
        local clean_line = line:gsub("{%x+}", ""):gsub("%[[%x]+%]", ""):gsub("\t", " "):gsub("\194\160", " "):gsub("%s+", " ")
        clean_line = trimText(clean_line)
        if clean_line:find("Наличные деньги:") then
            local num_str = clean_line:match("Наличные деньги:%s*([%d%.]+)")
            if num_str then data.cash = tonumber((num_str:gsub("%.", ""))) or 0 end
        elseif clean_line:find("Деньги в банке:") then
            local num_str = clean_line:match("Деньги в банке:%s*([%d%.]+)")
            if num_str then data.bank = tonumber((num_str:gsub("%.", ""))) or 0 end
        elseif clean_line:find("Деньги на депозите:") then
            local num_str = clean_line:match("Деньги на депозите:%s*([%d%.]+)")
            if num_str then data.deposit = tonumber((num_str:gsub("%.", ""))) or 0 end
        elseif clean_line:find("Уровень:") then
            local lvl = clean_line:match("Уровень:%s*(%d+)")
            if lvl then data.level = tonumber(lvl) end
        elseif clean_line:find("VIP статус:") then
            local vip = clean_line:match("VIP статус:%s*(.+)")
            if vip then data.vip = trimText(vip) end
        elseif clean_line:find("Работа:") and not clean_line:find("Опыт") then
            local job_val = clean_line:match("Работа:%s*(.*)")
            if job_val then data.job = trimText(job_val:gsub(" Организация:.*", "")) end
        elseif clean_line:find("Организация:") then
            local org_val = clean_line:match("Организация:%s*(.*)")
            if org_val then data.org = trimText(org_val:gsub(" Должность:.*", "")) end
        elseif clean_line:find("Семья:") and not clean_line:find("В семье с") then
            local fam_val = clean_line:match("Семья:%s*(.*)")
            if fam_val then data.fam = trimText(fam_val:gsub("%s*%[ID:.-%]", ""):gsub(" Ранг.*", "")) end
        elseif clean_line:find("Имя %(рус%.%):") then
            local rus = clean_line:match("Имя %(рус%.%):%s*(.*)")
            if rus then
                UI.player_nickname_rus = trimText(rus):gsub("_", " ")
                data.nickname_rus = UI.player_nickname_rus
            end
        end
    end
    return data
end

function sendStatsToAPI(statsData)
    if not isTokenVerified() then return end
    local ok, my_id = pcall(function()
        local found, id = sampGetPlayerIdByCharHandle(PLAYER_PED)
        return found and id or -1
    end)
    if not ok or not my_id or my_id < 0 then return end
    local real_nick = sampGetPlayerNickname(my_id)
    if not real_nick or real_nick == "" then return end
    real_nick = real_nick:gsub("_", " ")
    local dialog_acc = tonumber(statsData.account_id) or 0
    if dialog_acc > 0 and (tonumber(UI.account_id) or 0) > 0 and dialog_acc ~= UI.account_id then return end
    local dialog_nick = statsData.nickname and tostring(statsData.nickname):gsub("_", " ") or ""
    if dialog_nick ~= "" and dialog_nick:lower() ~= real_nick:lower() then return end
    statsData.nickname = real_nick
    if dialog_acc <= 0 then statsData.account_id = tonumber(UI.account_id) or 0 end
    if not statsData.job or statsData.job == "" then statsData.job = "Нет" end
    if not statsData.org or statsData.org == "" then statsData.org = "Нет" end
    if not statsData.fam or statsData.fam == "" then statsData.fam = "Нет" end
    statsData.job = tostring(statsData.job)
    statsData.org = tostring(statsData.org)
    statsData.fam = tostring(statsData.fam)
    if statsData.nickname_rus then statsData.nickname_rus = tostring(statsData.nickname_rus) end
    signedRequest("POST", "/receive_stats", {
        secret_key = Settings.api_key,
        data = statsData
    })
end

function api_SyncInventory()
    if not isTokenVerified() then return end
    local account_name = getSafeLocalNickname()
    if account_name == "Unknown Player" then return end
    local inv_payload = {}
    for _, item in ipairs(UI.inv_items) do
        table.insert(inv_payload, {
            name = tostring(item.name or "Unknown"),
            model_id = tonumber(item.model_id) or 0,
            amount = tonumber(item.amount) or 1,
            slot = tonumber(item.slot) or -1,
            is_blocked = false
        })
    end
    signedRequest("POST", "/sync_inventory", {
        secret_key = Settings.api_key,
        inventory = inv_payload,
        account = tostring(account_name)
    })
end

function finishInventoryScan()
    State.inventory_scan.active = false
    table.sort(UI.inv_items, function(a, b) return (a.slot or 0) < (b.slot or 0) end)
    saveJsonFile(UI.PATH_INV, UI.inv_items)
    ui_cache_sell.query = nil
    ui_cache_sell.index = nil
    api_SyncInventory()
    sampAddChatMessage("{5CB85C}[RMarket] {FFFFFF}Инвентарь считан: " .. #UI.inv_items .. " слотов.", -1)
    UI.win_state[0] = true
end

local scan315 = {slots = {}, view = nil, store = false, cache_db = nil, cache_dirty = false}

function UI.debug333()
    if UI.debug333_enabled==nil then
        local f=io.open(getWorkingDirectory() .. '/logs/rmarket_debug', 'rb')
        UI.debug333_enabled=f~=nil
        if f then f:close() end
    end
    return UI.debug333_enabled
end

function scan315.log(s)
    if not UI.debug333() then return end
    local f = io.open(getWorkingDirectory() .. '/logs/rmarket_inventory315.txt', 'a')
    if f then f:write(os.date('%H:%M:%S '), s, '\n'); f:close() end
end

function scan315.integer(v, lo, hi)
    if type(v) == 'number' and v >= lo and v <= hi and v == math.floor(v) then return v end
end

function scan315.fail(reason)
    if scan315.task and not scan315.task.error then
        scan315.task.error = reason
    end
end

function scan315.reset(reason)
    scan315.slots, scan315.limit, scan315.view, scan315.store = {}, nil, nil, false
    scan315.fail(reason)
end

function scan315.cacheKey()
    local nick = (getSafeLocalNickname() or ''):gsub(' ', '_')
    if nick == '' or nick == 'Unknown_Player' then return nil end
    local srv = 'Unknown'
    if type(sampGetCurrentServerAddress) == 'function' then
        local ok, ip, port = pcall(sampGetCurrentServerAddress)
        if ok and ip then srv = normalizeServerId(tostring(ip) .. ':' .. tostring(port or '')) end
    end
    return nick .. '@' .. tostring(srv)
end

function scan315.loadCache()
    if scan315.cache_db ~= nil then return scan315.cache_db end
    local loaded = loadJsonFile(UI.PATH_CEF_CACHE)
    scan315.cache_db = type(loaded) == 'table' and loaded or {}
    return scan315.cache_db
end

function scan315.saveCache()
    if not scan315.cache_dirty or type(scan315.cache_db) ~= 'table' then return end
    local path = UI.PATH_CEF_CACHE:gsub('\\', '/')
    if not doesDirectoryExist(UI.ROOT_DIR) then pcall(Dependencies.lfs.mkdir, UI.ROOT_DIR) end
    local tmp = path .. '.tmp'
    local ok, encoded = pcall(Dependencies.cjson.encode, scan315.cache_db)
    if not ok or type(encoded) ~= 'string' then return end
    local f = io.open(tmp, 'wb')
    if not f then return end
    local written = f:write(encoded)
    local closed = f:close()
    if written and closed and os.rename(tmp, path) then
        scan315.cache_dirty = false
    else
        pcall(os.remove, tmp)
    end
end

function scan315.getCachedAmount(slot, id)
    local key = scan315.cacheKey()
    if key then
        local db = scan315.loadCache()
        local bucket = db[key]
        if type(bucket) == 'table' then
            local entry = bucket[tostring(slot)]
            if type(entry) == 'table' and tonumber(entry.item) == id then
                local amt = scan315.integer(tonumber(entry.amount), 1, 2147483647)
                if amt then return amt end
            end
        end
    end
    if type(UI.inv_items) == 'table' then
        for _, v in ipairs(UI.inv_items) do
            if tonumber(v.slot) == slot and tonumber(v.model_id) == id and not v.amount_estimated then
                local amt = scan315.integer(tonumber(v.amount), 1, 2147483647)
                if amt then return amt end
            end
        end
    end
    return nil
end

function scan315.send(payload)
    local bs
    local ok, sent = pcall(function()
        bs = raknetNewBitStream()
        if not bs then return false end
        raknetBitStreamWriteInt8(bs, 220)
        raknetBitStreamWriteInt8(bs, 18)
        raknetBitStreamWriteInt16(bs, #payload)
        raknetBitStreamWriteString(bs, payload)
        return raknetSendBitStreamEx(bs, 1, 7, 0)
    end)
    if bs then pcall(raknetDeleteBitStream, bs) end
    scan315.log('SEND ' .. payload .. ' ok=' .. tostring(ok and sent ~= false))
    return ok and sent ~= false
end

function scan315.event(name, args)
    local task = scan315.task
    if name == 'event.setActiveView' then
        scan315.view = args[1] == 'Inventory' and 'Inventory' or nil
        if not scan315.view then scan315.store = false end
        if task then
            if scan315.view then task.view = true
            elseif task.view and not task.closing then task.error = 'VIEW_CLOSED' end
        end
        return
    elseif name == 'event.inventory.setStoreVisible' or name == 'event.inventory.setTradeVisible' then
        scan315.store = args[1] == true
        if task and scan315.store then task.error = 'OTHER_INVENTORY' end
        return
    elseif name == 'event.inventory.setPlayerInventoryVisible' then
        if task then
            if args[1] == true then task.visible = true
            elseif args[1] == false then task.error = 'VIEW_CLOSED' end
        end
        return
    end
    local e = args[1]
    if type(e) ~= 'table' or type(e.data) ~= 'table' then return end
    local d, action = e.data, e.action
    if d.type ~= 1 or (action ~= 0 and action ~= 2) then return end
    if type(d.items) ~= 'table' or #d.items > 4096 then
        scan315.fail('BAD_ITEMS'); return
    end
    if #d.items == 0 then return end
    local limit = scan315.integer(d.max_slot, 1, 4096)
    if d.max_slot ~= nil and d.max_slot ~= Dependencies.cjson.null and not limit then
        scan315.fail('BAD_LIMIT'); return
    end
    if limit and scan315.limit ~= limit then
        for k in pairs(scan315.slots) do
            if k >= limit then scan315.slots[k] = nil end
        end
        scan315.limit = limit
    end
    if task and limit and not task.closing then
        if task.limit and task.limit ~= limit then task.error = 'LIMIT_CHANGED'; return end
        task.limit = limit
    end
    local key = scan315.cacheKey()
    local db = key and scan315.loadCache() or nil
    local bucket = nil
    if key and db then
        db[key] = type(db[key]) == 'table' and db[key] or {}
        bucket = db[key]
    end
    local inChunk = {}
    local max_allowed = (limit or scan315.limit or 4096) - 1
    for _, item in ipairs(d.items) do
        if type(item) ~= 'table' then scan315.fail('BAD_ROW'); return end
        local slot = scan315.integer(item.slot, 0, max_allowed)
        if not slot or inChunk[slot] then
            scan315.fail('BAD_SLOT'); return
        end
        inChunk[slot] = true
        local id = scan315.integer(item.item, 1, 2147483647)
        local amount = scan315.integer(item.amount, 1, 2147483647)
            or scan315.integer(item.count, 1, 2147483647)
        local previous = scan315.slots[slot]
        local cached = false
        if id then
            if amount then
                if bucket then
                    local sk = tostring(slot)
                    local cur = bucket[sk]
                    if type(cur) ~= 'table' or cur.item ~= id or cur.amount ~= amount then
                        bucket[sk] = {item = id, amount = amount}
                        scan315.cache_dirty = true
                    end
                end
            else
                if previous and previous.item == id and previous.amount then
                    amount = previous.amount
                    cached = true
                else
                    local saved_amt = scan315.getCachedAmount(slot, id)
                    if saved_amt then
                        amount = saved_amt
                        cached = true
                    end
                end
                if not amount and bucket then
                    local sk = tostring(slot)
                    if bucket[sk] ~= nil and tonumber(bucket[sk].item) ~= id then
                        bucket[sk] = nil
                        scan315.cache_dirty = true
                    end
                end
            end
        else
            if bucket and bucket[tostring(slot)] ~= nil then
                bucket[tostring(slot)] = nil
                scan315.cache_dirty = true
            end
        end
        local row = {item = id, amount = amount, available = item.available,
            hold = item.hold, blackout = item.blackout, inherited = cached}
        scan315.slots[slot] = row
        if task and not task.closing and limit then
            if task.seen[slot] then task.error = 'DUPLICATE_SNAPSHOT_SLOT'; return end
            task.seen[slot] = true
            task.count = task.count + 1
        end
    end
    if scan315.cache_dirty then
        Tasks.add('scan315_save_cache', scan315.saveCache, 1000)
    end
    if task and not task.closing then
        scan315.log(string.format('CHUNK action=%d count=%d observed=%d max=%s', action, #d.items, task.count, tostring(task.limit)))
    end
end

function scan315.parse(payload)
    local name, quote, body = payload:match("^%s*window%.executeEvent%('([%w_.]+)',%s*([`'])%s*(.-)%s*%2%);%s*$")
    if name ~= 'event.inventory.playerInventory' and name ~= 'event.inventory.setPlayerInventoryVisible'
        and name ~= 'event.setActiveView' and name ~= 'event.inventory.setStoreVisible'
        and name ~= 'event.inventory.setTradeVisible' then return end
    local ok, args = pcall(Dependencies.cjson.decode, body)
    if not ok or type(args) ~= 'table' then scan315.fail('JSON_ERROR'); return end
    scan315.event(name, args)
end

function scan315.result(task)
    if not task.limit or task.count ~= task.limit or not task.view or not task.visible then return end
    local rows, all, unknown, missingAmount, occupied, inherited = {}, {}, 0, 0, 0, 0
    for slot = 0, task.limit - 1 do
        local v = task.seen[slot] and scan315.slots[slot]
        if not v then return end
        if v.item then
            occupied = occupied + 1
            local resolved_amount = v.amount
            local is_estimated = false
            if not resolved_amount then
                missingAmount = missingAmount + 1
                resolved_amount = 1
                is_estimated = true
            end
            if v.inherited then inherited = inherited + 1 end
            local name = UI.item_names[tostring(v.item)] or UI.item_names[v.item]
            if type(name) ~= 'string' or name == '' then name = nil; unknown = unknown + 1 end
            local r = {slot = slot, model_id = v.item, name = name or ('Предмет #' .. v.item),
                name_unknown = not name, amount = resolved_amount, max_amount = resolved_amount,
                available = v.available, hold = v.hold, blackout = v.blackout,
                amount_estimated = is_estimated or nil}
            all[#all + 1] = r
            if name then rows[#rows + 1] = r end
        end
    end
    return {items = all, rows = rows, observed = task.limit, occupied = occupied,
        empty = task.limit - occupied, unknown_amount = missingAmount, unknown_names = unknown,
        inherited = inherited, contiguous = true, complete = true}
end

function scan315.save(result)
    scan315.saveCache()
    local path = UI.PATH_INV:gsub('\\', '/')
    local tmp = path .. '.cef315.tmp'
    local encoded = Dependencies.cjson.encode(result.rows)
    local f = io.open(tmp, 'wb')
    if not f then return false end
    local written = f:write(encoded)
    local closed = f:close()
    if not written or not closed or not os.rename(tmp, path) then os.remove(tmp); return false end
    UI.inv_items = result.rows
    ui_cache_sell.index, ui_cache_sell.query = nil, nil
    ui_cache_sell.items, ui_cache_sell.pending_query = nil, nil
    return true
end

local function cefPreview306()
    if State.cef_preview_active or State.inventory_scan.active or State.selling.active or State.buying.active or State.shop_copy.active then return end
    if not sampIsLocalPlayerSpawned() or sampIsDialogActive() or scan315.store or scan315.view == 'Inventory' then
        sampAddChatMessage('[RMarket] Закройте открытые окна перед сканированием.', -1); return
    end
    local task = {seen = {}, count = 0}
    State.cef_preview_active = true
    scan315.task = task
    UI.cef_inventory_preview = nil
    UI.win_state[0] = false
    local started = pcall(lua_thread.create, function()
        local ok, err = pcall(function()
            wait(200)
            if task.error or not sampIsLocalPlayerSpawned() or sampIsDialogActive() or scan315.store then return end
            if not scan315.send('mobileHud.openInventory') then task.error = 'OPEN_SEND_FAILED'; return end
            local deadline = os.time() + 15
            while os.time() < deadline and not task.error do
                wait(100)
                if not sampIsLocalPlayerSpawned() or sampIsDialogActive() or State.selling.active or State.buying.active then
                    task.error = 'INTERRUPTED'; break
                end
                local result = scan315.result(task)
                if result and not task.error then
                    UI.cef_inventory_preview = result
                    scan315.log(string.format('SNAPSHOT observed=%d occupied=%d empty=%d unknown_amount=%d unknown_names=%d inherited=%d known_rows=%d',
                        result.observed, result.occupied, result.empty, result.unknown_amount, result.unknown_names, result.inherited, #result.rows))
                    if scan315.save(result) then
                        task.success = true
                        scan315.log('SCAN COMPLETE')
                        if result.unknown_amount > 0 then
                            sampAddChatMessage(string.format('[RMarket] Инвентарь обновлен: %d занятых, %d из базы (%d без кол-ва от сервера -> 1 шт.).', result.occupied, #result.rows, result.unknown_amount), -1)
                        else
                            sampAddChatMessage(string.format('[RMarket] Инвентарь обновлен: %d занятых, %d свободных, %d из базы.', result.occupied, result.empty, #result.rows), -1)
                        end
                    else
                        task.error = 'SAVE_FAILED'
                    end
                    return
                end
            end
            if not task.error then task.error = 'INCOMPLETE_SNAPSHOT' end
        end)
        if not ok then task.error = 'LOCAL_ERROR' end
        if task.view and scan315.view == 'Inventory' and not scan315.store and not sampIsDialogActive()
            and sampIsLocalPlayerSpawned() and not State.selling.active and not State.buying.active then
            task.closing = true
            if scan315.send('inventoryClose') then
                for i = 1, 20 do
                    if scan315.view ~= 'Inventory' then break end
                    wait(100)
                end
                scan315.log('CLOSE confirmed=' .. tostring(scan315.view ~= 'Inventory'))
            end
        end
        if not task.success then
            scan315.log('SCAN STOP reason=' .. tostring(task.error) .. ' observed=' .. task.count)
            sampAddChatMessage('[RMarket] Не удалось получить полный инвентарь. Предыдущий список сохранен.', -1)
        end
        scan315.task = nil
        State.cef_preview_active = false
        UI.win_state[0] = true
    end)
    if not started then
        scan315.task = nil
        State.cef_preview_active = false
        UI.win_state[0] = true
        scan315.log('THREAD_START_FAILED')
    end
end

function startShopCopy(kind)
    if State.cef_preview_active or State.inventory_scan.active or State.selling.active or State.buying.active or State.shop_copy.active then return end
    kind = (kind == "sell") and "sell" or "buy"
    State.shop_copy = {
        active = true,
        kind = kind,
        target_type = (kind == "sell") and 9 or 10,
        slots = {},
        max_slot = nil,
        last_packet_at = 0,
        opened = false,
        owner = "",
        started_at = os.time(),
        closed_after_data = false
    }
    UI.win_state[0] = false
    sampAddChatMessage("{F0AD4E}[RMarket] {FFFFFF}Откройте чужую лавку (" .. (kind == "sell" and "Купить" or "Продать") .. ") для копирования...", -1)
end

function shopCopyHandleEvent(name, args)
    local c = State.shop_copy
    if not c.active or type(args) ~= "table" then return end
    if name == "event.inventory.setStoreVisible" then
        if args[1] == true then
            local st = tonumber(args[2])
            if st == nil or st == c.target_type then
                c.opened = true
            end
        elseif args[1] == false and c.opened and next(c.slots) ~= nil then
            c.closed_after_data = true
        end
        return
    end
    if name ~= "event.inventory.playerInventory" then return end
    for _, e in ipairs(args) do
        if type(e) == "table" and type(e.data) == "table" then
            local d = e.data
            local action = tonumber(e.action)
            if action == 1 and type(d.name) == "string" then
                local raw_name = cleanTextColors(utf8ToCp1251Fast(d.name))
                if raw_name:find("_", 1, true) and #raw_name >= 3 and #raw_name <= 24 and not raw_name:find(" ", 1, true) then
                    c.owner = raw_name
                end
            elseif (action == 0 or action == 2) and tonumber(d.type) == c.target_type and type(d.items) == "table" then
                c.opened = true
                c.last_packet_at = os.clock()
                local max_s = tonumber(d.max_slot)
                if max_s and max_s > 0 and max_s <= 4096 then
                    c.max_slot = max_s
                end
                if action == 0 then
                    local has_zero = false
                    for _, it in ipairs(d.items) do
                        if tonumber(it.slot) == 0 then has_zero = true break end
                    end
                    if has_zero then c.slots = {} end
                end
                for _, it in ipairs(d.items) do
                    local slot = tonumber(it.slot)
                    if slot and slot >= 0 and slot < 4096 then
                        local mid = tonumber(it.item)
                        local avail = tonumber(it.available)
                        if avail == 1 and mid and mid > 0 then
                            local raw_txt = it.text and ensureCP1251(tostring(it.text)) or "0"
                            local amt = tonumber(it.amount) or tonumber(it.count)
                            if amt == nil then amt = 1 end
                            local q_val = tonumber(it.quality)
                            if not q_val or q_val <= 0 then q_val = nil end
                            local e_val = tonumber(it.enchant)
                            if not e_val or e_val <= 0 then e_val = nil end
                            c.slots[slot] = {
                                model_id = mid,
                                amount = math.max(0, math.floor(amt)),
                                raw_text = raw_txt,
                                quality = q_val,
                                enchant = e_val
                            }
                        else
                            c.slots[slot] = false
                        end
                    end
                end
            end
        end
    end
end

function shopCopyParsePayload(payload)
    if not State.shop_copy.active or type(payload) ~= "string" then return end
    local name, _, body = payload:match("^%s*window%.executeEvent%('([%w_.]+)',%s*([`'])%s*(.-)%s*%2%);%s*$")
    if name ~= "event.inventory.playerInventory" and name ~= "event.inventory.setStoreVisible" then return end
    local ok, args = pcall(Dependencies.cjson.decode, body)
    if ok and type(args) == "table" then
        shopCopyHandleEvent(name, args)
    end
end

function shopCopyComplete()
    local c = State.shop_copy
    if not c.active then return end
    local slots_list = {}
    for slot, entry in pairs(c.slots) do
        if type(entry) == "table" then
            slots_list[#slots_list + 1] = { slot = slot, entry = entry }
        end
    end
    table.sort(slots_list, function(a, b) return a.slot < b.slot end)

    local copied_items = {}
    for _, row in ipairs(slots_list) do
        local entry = row.entry
        local mid = tonumber(entry.model_id)
        local item_name = UI.item_names[tostring(mid)] or UI.item_names[mid] or ("Предмет #" .. tostring(mid))
        local price_num = parseMobileMarketPrice(entry.raw_text)
        if price_num < 1 then price_num = 1 end
        local amt = math.max(0, math.floor(tonumber(entry.amount) or 1))
        local item_obj = {
            name = cleanTextColors(item_name),
            model_id = mid,
            price = price_num,
            amount = amt
        }
        if c.kind == "sell" then
            item_obj.auto_max = false
        end
        if entry.quality then item_obj.quality = entry.quality end
        if entry.enchant then item_obj.enchant = entry.enchant end
        copied_items[#copied_items + 1] = item_obj
    end

    local kind = c.kind
    local owner = c.owner
    c.active = false
    c.slots = {}
    c.opened = false

    pcall(scan315.send, "inventoryClose")

    if #copied_items == 0 then
        UI.win_state[0] = true
        sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}В открытой лавке не найдено товаров для копирования.", -1)
        return
    end

    local p = UI.presets330
    local raw_base = (owner ~= "" and ("Копия " .. owner)) or ("Копия " .. os.date("%H:%M"))
    local base_name = p.validName(ensureUTF8(raw_base)) or Dependencies.u8("Копия " .. os.date("%H%M%S"))
    local saved_ok, new_id = false, nil
    if p.load() then
        local candidate = base_name
        local suffix = 2
        while true do
            local exists = false
            for _, r in ipairs(p.data[kind]) do
                if r.name == candidate then exists = true break end
            end
            if not exists then break end
            candidate = base_name .. " (" .. suffix .. ")"
            suffix = suffix + 1
            if suffix > 200 then break end
        end
        saved_ok, new_id = p.change(kind, "create", nil, candidate, copied_items)
        if saved_ok and new_id then
            p.apply(kind, new_id)
            p.status[kind] = "Скопировано позиций: " .. tostring(#copied_items)
            p.errors[kind] = false
        end
    end

    if not saved_ok then
        if kind == "sell" then
            UI.config_sell = copied_items
            saveJsonFile(UI.PATH_CFG_SELL, UI.config_sell)
            ui_cache_sell.query = nil
            ui_cache_sell.index = nil
        else
            UI.config_buy = copied_items
            saveJsonFile(UI.PATH_CFG_BUY, UI.config_buy)
            ui_cache_buy.query = nil
            ui_cache_buy.index = nil
        end
    end

    triggerCloudSync()
    UI.active_tab = (kind == "sell") and 1 or 2
    UI.active_sub_tab = 3
    UI.win_state[0] = true
    sampAddChatMessage("{5CB85C}[RMarket] {FFFFFF}Скопировано товаров: " .. tostring(#copied_items) .. "!", -1)
end

function shopCopyTick()
    local c = State.shop_copy
    if not c.active then return end
    if not sampIsLocalPlayerSpawned() then
        c.active = false
        return
    end
    if os.time() - (c.started_at or 0) >= 120 then
        c.active = false
        c.slots = {}
        UI.win_state[0] = true
        sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Время ожидания лавки истекло.", -1)
        return
    end
    if not c.opened or (c.last_packet_at or 0) == 0 then return end
    local has_items = false
    for _, v in pairs(c.slots) do
        if type(v) == "table" then has_items = true break end
    end
    local all_received = false
    if c.max_slot and c.max_slot > 0 then
        all_received = true
        for s = 0, c.max_slot - 1 do
            if c.slots[s] == nil then
                all_received = false
                break
            end
        end
    end
    local elapsed = os.clock() - c.last_packet_at
    if (all_received and elapsed >= 0.35)
        or (c.closed_after_data and has_items and elapsed >= 0.2)
        or (has_items and elapsed >= 1.2) then
        shopCopyComplete()
    end
end

function startInventoryScan()
    if State.inventory_scan.active or State.cef_preview_active or State.selling.active or State.buying.active or State.shop_copy.active then return end

    if isItemDbEmpty() then
        State.show_db_modal = true
        State.pending_scan_after_db = true
        return
    end

    cefPreview306()
end

function api_CheckAndDownloadItemsDB(force)
    if force and not isTokenVerified() then
        sampAddChatMessage("{F0AD4E}[RMarket] {FFFFFF}Для загрузки базы привяжите ключ в настройках.", -1)
        return
    end
    if State.is_downloading_db then return end
    State.is_downloading_db = true
    if force then
        sampAddChatMessage("{F0AD4E}[RMarket] {FFFFFF}Скачивание базы предметов...", -1)
    end
    local url = "/data/Rodina/items_db.json?t=" .. os.time()
    HttpManager.request(
        "GET",
        url,
        { timeout = 20 },
        function(res)
            State.is_downloading_db = false
            local code = tonumber(res.status_code) or 0
            local body = type(res.text) == "string" and res.text or ""
            if code == 200 and #body > 100 then
                if not doesDirectoryExist(UI.ROOT_DIR) then pcall(function() Dependencies.lfs.mkdir(UI.ROOT_DIR) end) end
                if not doesDirectoryExist(UI.ROOT_DIR .. 'data') then pcall(function() Dependencies.lfs.mkdir(UI.ROOT_DIR .. 'data') end) end
                local f = io.open(UI.PATH_NAMES, "w")
                if f then
                    f:write(body)
                    f:close()
                    loadItemNamesFromFile(function()
                        sampAddChatMessage("{5CB85C}[RMarket] {FFFFFF}База предметов обновлена: " .. countTable(UI.item_names) .. " шт.", -1)
                        if State.pending_scan_after_db then
                            State.pending_scan_after_db = false
                            State.show_db_modal = false
                            startInventoryScan()
                        end
                    end)
                end
            elseif force then
                sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Ошибка скачивания базы (HTTP " .. tostring(code) .. ")", -1)
            end
        end,
        function()
            State.is_downloading_db = false
            if force then
                sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Ошибка сети при скачивании базы.", -1)
            end
        end,
        false
    )
end

function triggerCloudSync()
    CloudSync.needs_push = true
    CloudSync.status = "syncing"
end

function api_SyncConfigsToMiniApp()
    if not isTokenVerified() or CloudSync.is_syncing then return end
    local account_name = getSafeLocalNickname()
    if account_name == "Unknown Player" then return end
    CloudSync.is_syncing = true
    CloudSync.status = "syncing"
    local payload = {
        secret_key = Settings.api_key,
        account = tostring(account_name),
        configs = {
            sell = { { name = "Основная", items = UI.config_sell or {} } },
            buy = { { name = "Основная", items = UI.config_buy or {} } }
        }
    }
    signedRequest("POST", "/action?type=upload_configs", payload, function(status)
        CloudSync.is_syncing = false
        CloudSync.status = (status == 200) and "synced" or "error"
    end)
end

function api_PullConfigsFromCloud(token)
    token = tostring(token or Settings.api_key or ""):match("^%s*(.-)%s*$") or ""
    if #token < 16 or not isTokenVerified() then return end
    signedRequest("POST", "/action?type=download_configs", { secret_key = token }, function(status, body)
        if status == 200 and body ~= "" then
            local res = apiDecodeJson(body)
            if type(res) == "table" and res.status == "success" and type(res.configs) == "table" then
                local cloud_configs = res.configs
                local has_changes = false
                if type(cloud_configs.sell) == "table" and #cloud_configs.sell > 0 and type(cloud_configs.sell[1]) == "table" and type(cloud_configs.sell[1].items) == "table" then
                    UI.config_sell = cloud_configs.sell[1].items
                    saveJsonFile(UI.PATH_CFG_SELL, UI.config_sell)
                    ui_cache_sell.query = nil
                    ui_cache_sell.index = nil
                    has_changes = true
                end
                if type(cloud_configs.buy) == "table" and #cloud_configs.buy > 0 and type(cloud_configs.buy[1]) == "table" and type(cloud_configs.buy[1].items) == "table" then
                    UI.config_buy = cloud_configs.buy[1].items
                    saveJsonFile(UI.PATH_CFG_BUY, UI.config_buy)
                    ui_cache_buy.query = nil
                    ui_cache_buy.index = nil
                    has_changes = true
                end
                if not has_changes then
                    triggerCloudSync()
                else
                    CloudSync.status = "synced"
                end
            end
        end
    end)
end

function api_SubmitCarSale(car_name, price)
    if not isTokenVerified() then return end
    local ip, port = sampGetCurrentServerAddress()
    local server_id = normalizeServerId(ip .. ":" .. port)
    if server_id == "Unknown" then return end
    signedRequest("POST", "/cars/submit", {
        server = server_id,
        car_name = tostring(car_name or ""),
        price = tonumber(price) or 0
    })
end

function checkRemoteActions()
    if not isTokenVerified() then return end
    if State.inventory_scan.active or State.selling.active or State.buying.active or State.cef_preview_active or State.cef_trade_assist then return end
    if UI.is_checking_remote then return end
    UI.is_checking_remote = true

    signedRequest("GET", "/action?type=check", nil, function(code, body)
        UI.is_checking_remote = false
        if code == 200 and body ~= "" then
            local d = apiDecodeJson(body)
            if type(d) == "table" and d.command and d.command ~= "none" then
                if d.command == 'stats' then
                    State.silent_stats = true
                    sampSendChat("/stats")
                elseif d.command == 'scan_inventory' then
                    if os.clock() - (State.last_inventory_scan_time or 0) > 10 then
                        State.last_inventory_scan_time = os.clock()
                        startInventoryScan()
                    end
                elseif d.command == 'phone_msg' and type(d.payload) == "table" and d.payload.text then
                    sampSendChat(tostring(d.payload.text))
                elseif d.command == 'start_sell' and type(d.payload) == "table" then
                    UI.config_sell = {}
                    for _, item in ipairs(d.payload) do
                        local dec_name = tostring(item.name or "")
                        local m_id = tonumber(item.model_id) or -1
                        if m_id == -1 then
                            m_id = findRealIndexByName(dec_name) or -1
                        end
                        table.insert(UI.config_sell, {
                            name = dec_name,
                            model_id = m_id,
                            price = tonumber(item.price) or 1000,
                            amount = tonumber(item.amount) or 1,
                            auto_max = false
                        })
                    end
                    saveJsonFile(UI.PATH_CFG_SELL, UI.config_sell)
                    sampAddChatMessage('[RMarket] Конфиг продажи получен. Запустите помощник из /rmenu.', -1)
                elseif d.command == 'start_buy' and type(d.payload) == "table" then
                    UI.config_buy = {}
                    for _, item in ipairs(d.payload) do
                        local dec_name = tostring(item.name or "")
                        local item_idx = tonumber(item.model_id)
                        if not item_idx or item_idx <= 0 then
                            item_idx = findRealIndexByName(dec_name) or -1
                        end
                        table.insert(UI.config_buy, {
                            name = dec_name,
                            index = item_idx,
                            model_id = item_idx,
                            price = tonumber(item.price) or 100,
                            amount = tonumber(item.amount) or 1
                        })
                    end
                    saveJsonFile(UI.PATH_CFG_BUY, UI.config_buy)
                    sampAddChatMessage('[RMarket] Конфиг скупки получен. Запустите помощник из /rmenu.', -1)
                end
            end
        elseif code == 401 then
            handleUnauthorizedResponse()
        end
    end)
end

local function sale314Log(message)
    if not UI.debug333() then return end
    local f = io.open(getWorkingDirectory() .. '/logs/rmarket_sale314.txt', 'a')
    if f then f:write(os.date('%H:%M:%S '), message, '\n'); f:close() end
end

local function sale314Integer(value, lo, hi)
    value = tonumber(value)
    if value and value >= lo and value <= hi and value == math.floor(value) then return value end
end

local function findDialogRowIndex(text, needle)
    if type(text) ~= 'string' then return nil end
    local target = to_lower(needle)
    local idx = 0
    for line in (text:gsub('\r\n', '\n') .. '\n'):gmatch('([^\n]*)\n') do
        local clean = to_lower(cleanTextColors(line))
        if clean:find(target, 1, true) then return idx end
        idx = idx + 1
    end
    return nil
end

local function tryAutoOpenShopTick(s)
    if not s or not s.active or s.stage ~= 'waiting_dialog' then return end
    if not s.auto_open_state or s.auto_open_state == 'manual' then return end
    if type(sampIsDialogActive) == 'function' and sampIsDialogActive() then return end
    local elapsed = os.clock() - (s.auto_open_started or 0)
    if s.auto_open_state == 'try_sync' and elapsed >= 1.8 then
        s.auto_open_state = 'try_cef'
        pcall(scan315.send, 'mobileHud.interact|ALT')
    elseif s.auto_open_state == 'try_cef' and elapsed >= 3.3 then
        s.auto_open_state = 'manual'
        UI.force_alt_sync_frames = 0
        sampAddChatMessage('[RMarket] Не удалось открыть лавку автоматически. Откройте управление лавкой вручную.', -1)
    end
end

local function sale314Stop(reason, success)
    local s = State.selling
    if not s.active then return end
    UI.force_alt_sync_frames = 0
    if s.inventory_visible or scan315.view == 'Inventory' then
        pcall(scan315.send, 'inventoryClose')
    end
    s.active = false
    s.stage = success and 'done' or 'cancelled'
    s.current_item = nil
    sale314Log('STOP reason=' .. reason .. ' confirmed=' .. tostring(s.confirmed or 0))
    sampAddChatMessage('[RMarket] ' .. reason .. '. Подтверждено: ' .. tostring(s.confirmed or 0) .. '. Пропущено: ' .. tostring(s.skipped or 0), -1)
end

local function sale314BeginClose(reason, success)
    local s = State.selling
    if not s.active then return end
    s.finish_reason = reason
    s.finish_success = success
    if s.inventory_visible or scan315.view == 'Inventory' then
        s.stage = 'closing'
        s.deadline = os.time() + 3
        pcall(scan315.send, 'inventoryClose')
        sale314Log('CLOSING sent inventoryClose')
    else
        sale314Stop(reason, success)
    end
end

local function sale314Start()
    if State.cef_preview_active or State.inventory_scan.active or State.selling.active or State.buying.active or State.shop_copy.active then return end
    State.cef_trade_assist = nil
    State.selling = {
        active = true, stage = 'waiting_dialog', current_idx = 0, total = 0,
        confirmed = 0, skipped = 0, containers = {}, limits = {}, store_visible = false,
        inventory_visible = false, deadline = os.time() + 120,
        auto_open_state = 'try_sync', auto_open_started = os.clock()
    }
    UI.force_alt_sync_frames = 2
    UI.win_state[0] = false
    sale314Log('START')
    sampAddChatMessage('[RMarket] Пытаюсь открыть лавку для выставления товаров...', -1)
end

local function sale314SendClick(slot)
    if not sale314Integer(slot, 0, 4095) then return false end
    local payload = string.format('clickOnBlock|{"slot": %d, "type": 1}', slot)
    local bs
    local ok, sent = pcall(function()
        bs = raknetNewBitStream()
        if not bs then return false end
        raknetBitStreamWriteInt8(bs, 220)
        raknetBitStreamWriteInt8(bs, 18)
        raknetBitStreamWriteInt16(bs, #payload)
        raknetBitStreamWriteString(bs, payload)
        return raknetSendBitStreamEx(bs, 1, 7, 0)
    end)
    if bs then pcall(raknetDeleteBitStream, bs) end
    sale314Log('CLICK slot=' .. slot .. ' bytes=' .. #payload .. ' sent=' .. tostring(ok and sent ~= false))
    return ok and sent ~= false
end

local function sale314Complete(s, container)
    local limit, rows = s.limits[container], s.containers[container]
    if not limit or not rows then return false end
    for i = 0, limit - 1 do
        if not rows[i] then return false end
    end
    return true
end

local function sale314Name(id)
    local name = UI.item_names[tostring(id)] or UI.item_names[id]
    if type(name) == 'string' and name ~= '' then return name end
end

local function sale314BuildQueue(s)
    local queue, used = {}, {}
    local rows = s.containers[1]
    for _, cfg in ipairs(UI.config_sell) do
        local id = sale314Integer(cfg.model_id or cfg.index, 1, 2147483647)
        local price = sale314Integer(cfg.price, 1, 2147483647)
        if id and sale314Name(id) and price then
            for slot = 0, s.limits[1] - 1 do
                local row = rows[slot]
                local requested = sale314Integer(cfg.amount, 1, 2147483647)
                if not used[slot] and row.item == id and row.available == 1 and row.blackout ~= 1
                    and row.hold ~= 1 and row.is_use ~= 1 and (cfg.auto_max == true or requested) then
                    queue[#queue+1] = {
                        slot = slot, model_id = id, name = sale314Name(id),
                        requested = requested, auto_max = cfg.auto_max == true, price = price
                    }
                    used[slot] = true
                end
            end
        end
    end
    table.sort(queue, function(a,b) return a.slot < b.slot end)
    return queue
end

local function sale314Event(name, args)
    local s = State.selling
    if not s.active then return end
    if name == 'event.setActiveView' then
        s.inventory_visible = args[1] == 'Inventory'
        sale314Log('VIEW inventory=' .. tostring(s.inventory_visible))
        if s.stage == 'closing' then
            if not s.inventory_visible then
                sale314Stop(s.finish_reason or 'Продажа завершена', s.finish_success)
            end
            return
        end
        if not s.inventory_visible and s.store_visible then sale314Stop('Лавка закрыта') end
        return
    elseif name == 'event.inventory.setStoreVisible' then
        s.store_visible = args[1] == true and tonumber(args[2]) == 9
        sale314Log('STORE visible=' .. tostring(s.store_visible))
        if s.stage == 'closing' then return end
        if not s.store_visible and s.stage ~= 'waiting_dialog' and s.stage ~= 'waiting_cef_data' then
            sale314Stop('Лавка закрыта')
        end
        return
    end
    if s.stage == 'closing' then return end
    if name ~= 'event.inventory.playerInventory' then return end
    local e = args[1]
    if type(e) ~= 'table' or type(e.data) ~= 'table' or type(e.data.items) ~= 'table' then return end
    local d, action = e.data, tonumber(e.action)
    local container = tonumber(d.type)
    if (container ~= 1 and container ~= 9) or (action ~= 0 and action ~= 2) then return end
    if s.stage == 'paused_dialog' or s.stage == 'skip_pending' or s.stage == 'skip_cooldown' then
        return
    end
    local opening = s.stage == 'waiting_dialog' or s.stage == 'waiting_cef_data'
    local snapshot = action == 0 or (action == 2 and container == 1 and d.max_slot ~= nil)
    if snapshot then
        if not opening then return end
        local limit = sale314Integer(d.max_slot, 1, 4096)
        if not limit or (s.limits[container] and s.limits[container] ~= limit) then
            sale314Stop('Некорректный размер CEF-инвентаря'); return
        end
        s.limits[container] = limit
        s.containers[container] = s.containers[container] or {}
        if #d.items == 0 or #d.items > limit then
            sale314Stop('Некорректный снимок CEF'); return
        end
    elseif not s.containers[container] or opening then
        return
    end
    local rows, limit = s.containers[container], s.limits[container]
    local inherited, unknown = 0, 0
    for _, item in ipairs(d.items) do
        if type(item) ~= 'table' then sale314Stop('Некорректный слот'); return end
        local slot = sale314Integer(item.slot, 0, limit - 1)
        if not slot then sale314Stop('Некорректный слот'); return end
        if snapshot and rows[slot] then sale314Stop('Повтор слота в снимке'); return end
        local previous = rows[slot]
        local row = {
            item = sale314Integer(item.item, 1, 2147483647),
            amount = sale314Integer(item.amount, 1, 2147483647),
            available = sale314Integer(item.available, 0, 1),
            blackout = tonumber(item.blackout), hold = tonumber(item.hold),
            is_use = tonumber(item.is_use)
        }
        if snapshot and (action == 0 or action == 2) and container == 1 and row.item and not row.amount then
            local cached = scan315.slots[slot]
            if cached and cached.item == row.item and cached.amount then
                row.amount = sale314Integer(cached.amount, 1, 2147483647)
                if row.amount then inherited = inherited + 1 end
            elseif scan315.getCachedAmount then
                local saved_amt = scan315.getCachedAmount(slot, row.item)
                if saved_amt then
                    row.amount = saved_amt
                    inherited = inherited + 1
                end
            end
        end
        if snapshot and row.item and not row.amount then unknown = unknown + 1 end
        rows[slot] = row
        local q = s.current_item
        if action == 2 and s.stage == 'waiting_confirm' and q then
            if container == 9 and previous and not previous.item and row.item == q.model_id
                and row.amount == q.amount and row.available == 1 then
                s.receipt_store = true
                sale314Log('RECEIPT store slot=' .. slot .. ' item=' .. row.item .. ' amount=' .. row.amount)
            elseif container == 1 and slot == q.slot and row.item == q.model_id
                and row.available == 0 then
                s.receipt_inventory = true
                sale314Log('RECEIPT inventory slot=' .. slot)
            end
        end
    end
    if snapshot then
        sale314Log(string.format('SNAPSHOT_CHUNK action=%d type=%d count=%d max=%d inherited=%d unknown_amount=%d',
            action, container, #d.items, limit, inherited, unknown))
    end
end

local function sale314ParsePayload(payload)
    if type(payload) ~= 'string' then return end
    local name, quote, body = payload:match("^%s*window%.executeEvent%('([%w_.]+)',%s*([`'])%s*(.-)%s*%2%);%s*$")
    if name ~= 'event.inventory.playerInventory' and name ~= 'event.inventory.setStoreVisible'
        and name ~= 'event.setActiveView' then return end
    local ok, args = pcall(Dependencies.cjson.decode, body)
    if ok and type(args) == 'table' then sale314Event(name, args) end
end

local function sale324Time()
    if type(getGameTimer) ~= 'function' then return nil end
    local ok, value = pcall(getGameTimer)
    if ok and type(value) == 'number' and value >= 0 and value < 4294967296 then return value end
end

local function sale324Cooldown(s)
    s.cooldown = math.max(1200, math.min(10000, tonumber(Settings.trade_delay) or 1200))
    s.cooldown_started = sale324Time()
end

local function sale324Ready(s)
    if s.cooldown_started then
        local now = sale324Time()
        if now and now >= s.cooldown_started then
            return now - s.cooldown_started >= s.cooldown
        end
        s.cooldown_started = nil
    end
    s.cooldown = s.cooldown - 100
    return s.cooldown <= 0
end

local function sale314Tick()
    local s = State.selling
    if not s.active then return end
    if not sampIsLocalPlayerSpawned() then sale314Stop('Игрок не в игре'); return end
    if s.stage == 'closing' then
        if not s.inventory_visible and scan315.view ~= 'Inventory' then
            sale314Stop(s.finish_reason or 'Продажа завершена', s.finish_success)
            return
        end
        if os.time() >= s.deadline then
            sale314Stop(s.finish_reason or 'Продажа завершена', s.finish_success)
        end
        return
    end
    if os.time() >= s.deadline then
        if s.stage == 'waiting_confirm' or s.stage == 'waiting_input' then
            s.skipped = (s.skipped or 0) + 1
            s.current_item = nil
            s.stage = 'running'
            s.deadline = os.time() + 20
            return
        end
        sale314BeginClose('Таймаут ожидания ' .. s.stage, false)
        return
    end
    if s.stage == 'cooldown' then
        if not sale324Ready(s) then return end
        s.stage = 'running'
    end
    if s.stage == 'waiting_dialog' then
        tryAutoOpenShopTick(s)
    end
    if s.stage == 'waiting_dialog' or s.stage == 'waiting_cef_data' then
        if not s.inventory_visible or not s.store_visible
            or not sale314Complete(s, 1) or not sale314Complete(s, 9) then return end
        s.queue = sale314BuildQueue(s)
        s.total = #s.queue
        sale314Log('SNAPSHOT inv=' .. s.limits[1] .. ' shop=' .. s.limits[9] .. ' queue=' .. s.total)
        if s.total == 0 then sale314BeginClose('Нет доступных товаров из конфига', false); return end
        s.stage = 'running'
        s.deadline = os.time() + 20
    elseif s.stage == 'skip_pending' then
        if not s.store_visible or not s.inventory_visible then sale314Stop('Лавка закрыта'); return end
        if sampIsDialogActive() then return end
        s.stage = 'skip_cooldown'
        sale324Cooldown(s)
        s.deadline = os.time() + 20
    elseif s.stage == 'skip_cooldown' then
        if sampIsDialogActive() then return end
        if not sale324Ready(s) then return end
        s.skipped = (s.skipped or 0) + 1
        s.current_item = nil
        s.stage = 'running'
    elseif s.stage == 'waiting_confirm' then
        local elapsed_ok = s.confirm_started and (os.clock() - s.confirm_started >= 2.0) and (s.receipt_store or s.receipt_inventory)
        if not (s.receipt_store and s.receipt_inventory) and not elapsed_ok then return end
        s.confirmed = s.confirmed + 1
        sale314Log('CONFIRMED slot=' .. s.current_item.slot .. ' total=' .. s.confirmed)
        s.current_item = nil
        s.stage = 'cooldown'
        s.cooldown = math.max(0, math.min(10000, tonumber(Settings.trade_delay) or 1200))
        s.cooldown_started = sale324Time()
        if s.cooldown == 0 then s.stage = 'running' end
        s.deadline = os.time() + 20
    elseif s.stage == 'running' then
        if not s.store_visible or not s.inventory_visible then sale314Stop('Лавка закрыта'); return end
        if s.current_idx >= s.total then sale314BeginClose('Продажа завершена', true); return end
        if sampIsDialogActive() then return end
        s.current_idx = s.current_idx + 1
        local q = s.queue[s.current_idx]
        local row = s.containers[1][q.slot]
        if not row or row.item ~= q.model_id or row.available ~= 1 or row.blackout == 1
            or row.hold == 1 or row.is_use == 1 then
            s.skipped = (s.skipped or 0) + 1
            s.deadline = os.time() + 20
            return
        end
        local free = false
        for _, v in pairs(s.containers[9]) do if not v.item then free = true; break end end
        if not free then sale314BeginClose('Нет места в лавке', true); return end
        s.current_item = q
        s.receipt_inventory, s.receipt_store = false, false
        s.stage = 'waiting_input'
        s.deadline = os.time() + 10
        if not sale314SendClick(q.slot) then sale314BeginClose('Ошибка отправки CEF', false); return end
    end
end

local function sale322Value(id, style, title, b1, b2, text, q)
    if id ~= 240 or style ~= 1 or type(text) ~= 'string' or not q then return nil end
    local price = sale314Integer(q.price, 1, 2147483647)
    if not price then return nil end
    local clean = cleanTextColors(text:gsub('\r\n', '\n'))
    local low = to_lower(clean)
    if not low:find('цен', 1, true) then return nil end
    local limit_str = clean:match('выставить%s+(%d+)%s*шт')
    local limit = limit_str and sale314Integer(tonumber(limit_str), 1, 2147483647) or nil
    local stack_str = clean:match('стаке:%s*(%d+)')
    local count = stack_str and sale314Integer(tonumber(stack_str), 1, 2147483647) or nil
    local expected_base = to_lower(cleanItemName(stripItemMetadata(q.name))):gsub('ё', 'е')
    local dlg_raw = clean:match('за%s+один%s+товар%s*(%b())')
        or clean:match('[Вв]ведите.-(%b())%s+через')
        or clean:match('[Вв]ведите.-(%b())%s*:')
    local dlg_name = dlg_raw and dlg_raw:sub(2, -2) or nil
    if dlg_name and expected_base ~= '' then
        local dlg_base = to_lower(cleanItemName(stripItemMetadata(dlg_name))):gsub('ё', 'е')
        if dlg_base ~= '' and dlg_base ~= expected_base and not dlg_base:find(expected_base, 1, true) and not expected_base:find(dlg_base, 1, true) then
            return nil, 'mismatch'
        end
    end
    if count or low:find('через запятую', 1, true) then
        local available = (count and limit) and math.min(count, limit) or (count or limit or 1)
        local amount = q.auto_max and available or sale314Integer(q.requested, 1, 2147483647)
        if not amount or amount < 1 or amount > available then return nil, 'insufficient' end
        return string.format('%d,%d', amount, price), nil, amount
    end
    if limit and limit < 1 then return nil, 'insufficient' end
    if not q.auto_max and q.requested ~= 1 then return nil, 'insufficient' end
    return string.format('%d', price), nil, 1
end

local function sale314Dialog(id, style, title, b1, b2, text)
    local s = State.selling
    if not s.active then return end
    local c_title = cleanTextColors(title or '')
    if s.stage == 'closing' then
        if id == 9 or id == 240 then
            pcall(sampSendDialogResponse, id, 0, 0, '')
            return false
        end
        return
    end
    if s.stage == 'waiting_dialog' then
        if id ~= 9 or style ~= 2 or not to_lower(c_title):find('управление лавкой', 1, true) then return end
        UI.force_alt_sync_frames = 0
        s.auto_open_state = nil
        local row = findDialogRowIndex(text, 'выставить товар на продажу') or 0
        s.stage = 'waiting_cef_data'
        s.deadline = os.time() + 20
        s.containers, s.limits = {}, {}
        local ok, result = pcall(sampSendDialogResponse, id, 1, row, '')
        if not ok or result == false then sale314Stop('Ошибка выбора меню лавки'); return end
        sale314Log('SHOP_MENU row=' .. tostring(row))
        return false
    elseif s.stage == 'waiting_input' then
        local q = s.current_item
        local value, reason, amount = sale322Value(id, style, title, b1, b2, text, q)
        if not value then
            if id == 240 then
                s.stage = 'skip_pending'
                s.deadline = os.time() + 8
                pcall(sampSendDialogResponse, id, 0, 0, '')
                sale314Log('SKIP slot=' .. tostring(q and q.slot) .. ' reason=' .. tostring(reason))
                return false
            end
            sale314BeginClose('Не распознан диалог продажи ID=' .. tostring(id), false)
            return
        end
        q.amount = amount
        s.stage = 'waiting_confirm'
        s.confirm_started = os.clock()
        s.deadline = os.time() + 10
        local ok, result = pcall(sampSendDialogResponse, id, 1, 0, value)
        if not ok or result == false then sale314BeginClose('Ошибка отправки диалога', false); return end
        sale314Log('DIALOG id=240 slot=' .. q.slot .. ' value=' .. value)
        return false
    elseif s.stage == 'waiting_confirm' then
        if id == 240 then
            s.stage = 'skip_pending'
            s.deadline = os.time() + 8
            pcall(sampSendDialogResponse, id, 0, 0, '')
            return false
        end
    end
end

local function startTradeAssist(mode)
    if State.cef_preview_active or State.inventory_scan.active or State.selling.active or State.buying.active then return end
    State.cef_trade_assist = {mode = mode, expires = os.time() + 120}
    UI.win_state[0] = false
    sampAddChatMessage('[RMarket] Откройте лавку и выберите товар. Помощник заполнит параметры, если распознает диалог.', -1)
end

local function tradeRestoreLog(message)
    if not UI.debug333() then return end
    local f = io.open(getWorkingDirectory() .. '/logs/rmarket_trade_restore.txt', 'a')
    if f then f:write(os.date('%H:%M:%S '), message, '\n'); f:close() end
end

local function tradeAssistDialog(id, style, title, text)
    local assist = State.cef_trade_assist
    if not assist then return end
    if os.time() > assist.expires then State.cef_trade_assist = nil return end
    tradeRestoreLog('mode=' .. assist.mode .. ' id=' .. tostring(id) .. ' style=' .. tostring(style))
    if style ~= 1 then return end
    local body = to_lower(cleanTextColors(text))
    if not body:find('через запятую', 1, true) or not body:find('количество', 1, true)
        or not body:find('цен', 1, true) or body:find('цвет', 1, true) then return end
    if assist.mode == 'sell' then
        if id ~= 240 then return end
    elseif id ~= 11 then return end
    local config = assist.mode == 'sell' and UI.config_sell or UI.config_buy
    local selected
    for _, item in ipairs(config) do
        local name = item.name
        if type(name) == 'string' and name ~= '' and body:find(to_lower(cleanTextColors(name)), 1, true) then
            if selected then return end
            selected = item
        end
    end
    if not selected then tradeRestoreLog('configured_name_not_found'); return end
    local amount = tonumber(selected.amount)
    if assist.mode == 'sell' and selected.auto_max then
        amount = tonumber(body:match('стаке:%s*(%d+)') or body:match('выставить%s*(%d+)%s*шт'))
    end
    local price = tonumber(selected.price)
    if not amount or not price or amount < 1 or price < 1 or amount > 2147483647 or price > 2147483647
        or amount ~= math.floor(amount) or price ~= math.floor(price) then return end
    local value = string.format('%d,%d', amount, price)
    tradeRestoreLog('match=1 edit_api=' .. tostring(type(sampSetCurrentDialogEditboxText)=='function'))
    assist.expires = os.time() + 120
    sampAddChatMessage('[RMarket] ' .. selected.name .. ': ' .. value .. '. Проверьте параметры перед подтверждением.', -1)
    if type(sampSetCurrentDialogEditboxText) ~= 'function' or type(sampGetCurrentDialogId) ~= 'function'
        or type(sampIsDialogActive) ~= 'function' then return end
    lua_thread.create(function()
        wait(100)
        if State.cef_trade_assist ~= assist or os.time() > assist.expires then return end
        local ok, active = pcall(sampIsDialogActive)
        local id_ok, current_id = pcall(sampGetCurrentDialogId)
        if ok and active and id_ok and current_id == id then
            local filled, result = pcall(sampSetCurrentDialogEditboxText, value)
            tradeRestoreLog('prefill=' .. tostring(filled and result ~= false))
        end
    end)
end

local buy325 = {}

function buy325.stop(reason)
    local s = State.buying
    if not s.active then return end
    UI.force_alt_sync_frames = 0
    if scan315.view == 'Inventory' then
        pcall(scan315.send, 'inventoryClose')
    end
    s.active = false
    s.stage = 'cancelled'
    s.current_item = nil
    sampAddChatMessage('[RMarket] ' .. reason .. '. Отправлено: ' .. tostring(s.submitted or 0) .. '. Пропущено: ' .. tostring(s.skipped or 0) .. '.', -1)
end

function buy325.start()
    if State.cef_preview_active or State.inventory_scan.active or State.selling.active or State.buying.active or State.shop_copy.active then return end
    local queue, used = {}, {}
    for _, cfg in ipairs(UI.config_buy) do
        local id = sale314Integer(cfg.model_id or cfg.index, 1, 2147483647)
        local price = sale314Integer(cfg.price, 1, 2147483647)
        local amount = sale314Integer(cfg.amount, 0, 2147483647)
        local name = (id and sale314Name(id)) or (type(cfg.name) == 'string' and cfg.name) or nil
        if id and name and name ~= '' and price and amount then
            local key = tostring(id) .. ':' .. tostring(amount) .. ':' .. tostring(price)
            if not used[key] then
                used[key] = true
                queue[#queue + 1] = { model_id = id, name = cleanTextColors(name), price = price, amount = amount }
            end
        end
    end
    if #queue == 0 then
        sampAddChatMessage('[RMarket] Нет корректных товаров для скупки в конфиге.', -1)
        return
    end
    State.cef_trade_assist = nil
    State.buying = {
        active = true, stage = 'waiting_dialog', total = #queue, current_idx = 1, queue = queue,
        current_item = queue[1], submitted = 0, skipped = 0, search_row = 0, deadline = os.time() + 120,
        auto_open_state = 'try_sync', auto_open_started = os.clock()
    }
    UI.force_alt_sync_frames = 2
    UI.win_state[0] = false
    sampAddChatMessage('[RMarket] Пытаюсь открыть лавку для скупки (' .. #queue .. ' поз.)...', -1)
end

function buy325.send(id, row, value, next_stage)
    local s = State.buying
    s.stage = next_stage
    s.deadline = os.time() + 15
    local ok, result = pcall(sampSendDialogResponse, id, 1, row, value)
    if not ok or result == false then buy325.stop('Ошибка ответа диалога'); return end
    return false
end

function buy325.close(id, next_stage)
    local s = State.buying
    s.stage = next_stage
    s.deadline = os.time() + 10
    local ok, result = pcall(sampSendDialogResponse, id, 0, 0, '')
    if not ok or result == false then buy325.stop('Не удалось закрыть диалог скупки'); return end
    return false
end

function buy325.form(q, text)
    local low = to_lower(cleanTextColors(text))
    if low:find('цвет', 1, true) then
        if q.amount > 9 then return nil end
        return string.format('%d,%d', q.price, math.max(0, q.amount))
    end
    if low:find('через запятую', 1, true) or low:find('количество', 1, true) then
        if q.amount < 1 then return nil end
        return string.format('%d,%d', q.amount, q.price)
    end
    if low:find('цен', 1, true) then
        return string.format('%d', q.price)
    end
    return nil
end

function buy325.result(q, text)
    local idx = 0
    local exact_match = nil
    local id_matches = {}
    local target_clean = to_lower(cleanItemName(stripItemMetadata(q.name)))
    for line in (text .. '\n'):gmatch('([^\n]*)\n') do
        local label, id = line:match('^(.-)%s*%[(%d+)%]%s*$')
        if id and tonumber(id) == q.model_id then
            id_matches[#id_matches + 1] = idx
            local stripped = to_lower(cleanItemName(stripItemMetadata(cleanTextColors(label))))
            if stripped == target_clean then
                exact_match = idx
                break
            end
        end
        idx = idx + 1
    end
    if exact_match ~= nil then return exact_match end
    if #id_matches == 1 then return id_matches[1] end
    return nil
end

function buy325.isMenu(id, style, title, text)
    if id ~= 10 or style ~= 2 then return false end
    local c_title = to_lower(cleanTextColors(title or ''))
    if not c_title:find('скупк', 1, true) then return false end
    return findDialogRowIndex(text, 'поиск предмета') ~= nil
end

function buy325.advanceQueue(menu_id, search_row)
    local s = State.buying
    if s.current_idx >= s.total then
        return buy325.close(menu_id, 'closing_shop')
    end
    s.current_idx = s.current_idx + 1
    s.current_item = s.queue[s.current_idx]
    s.search_row = search_row or 0
    s.cooldown = math.max(0, math.min(3000, tonumber(Settings.buy_trade_delay) or 0))
    if s.cooldown == 0 then
        return buy325.send(menu_id, s.search_row, '', 'waiting_search')
    end
    s.cooldown_started = sale324Time()
    s.stage = 'menu_delay'
    s.deadline = os.time() + 15
    return
end

function buy325.dialog(id, style, title, b1, b2, text)
    local s = State.buying
    if not s.active then return end
    if type(text) ~= 'string' then return end
    text = text:gsub('\r\n', '\n')
    local c_title = to_lower(cleanTextColors(title or ''))
    local q = s.current_item

    if s.stage == 'closing_wait' then
        if id == 9 or id == 10 or id == 11 or id == 800 or id == 801 then
            pcall(sampSendDialogResponse, id, 0, 0, '')
            return false
        end
        return
    end

    if s.stage == 'closing_shop' then
        if id == 9 then return buy325.close(id, 'closing_wait') end
        if id == 10 or id == 800 or id == 801 or id == 11 then
            pcall(sampSendDialogResponse, id, 0, 0, '')
            return false
        end
        return
    end

    if s.stage == 'waiting_dialog' and id == 9 and style == 2 and c_title:find('управление лавкой', 1, true) then
        UI.force_alt_sync_frames = 0
        s.auto_open_state = nil
        local row = findDialogRowIndex(text, 'выставить товар на скупку') or 1
        return buy325.send(id, row, '', 'waiting_menu')
    end

    if buy325.isMenu(id, style, title, text) then
        local search_row = findDialogRowIndex(text, 'поиск предмета') or 0
        s.search_row = search_row
        if s.stage == 'waiting_menu' then
            return buy325.send(id, search_row, '', 'waiting_search')
        end
        if s.stage == 'waiting_return' then
            s.submitted = s.submitted + 1
            return buy325.advanceQueue(id, search_row)
        end
        if s.stage == 'skip_to_menu' then
            s.skipped = s.skipped + 1
            return buy325.advanceQueue(id, search_row)
        end
        if s.stage == 'waiting_search' or s.stage == 'waiting_item' or s.stage == 'waiting_form' then
            s.skipped = s.skipped + 1
            return buy325.advanceQueue(id, search_row)
        end
    end

    if s.stage == 'waiting_search' and id == 800 and style == 1 and q then
        return buy325.send(id, 0, tostring(q.model_id), 'waiting_item')
    end

    if s.stage == 'waiting_item' and id == 801 and style == 2 and q then
        local row = buy325.result(q, text)
        if row ~= nil then
            return buy325.send(id, row, '', 'waiting_form')
        end
        return buy325.close(id, 'skip_to_menu')
    end

    if (s.stage == 'waiting_item' or s.stage == 'waiting_form') and id == 11 and style == 1 and q then
        local value = buy325.form(q, text)
        if value then
            return buy325.send(id, 0, value, 'waiting_return')
        end
        return buy325.close(id, 'skip_to_menu')
    end

    if s.stage == 'skip_to_menu' and (id == 800 or id == 801 or id == 11) then
        return buy325.close(id, 'skip_to_menu')
    end

    if s.stage == 'waiting_return' and id == 11 then
        return buy325.close(id, 'skip_to_menu')
    end
end

function buy325.tick()
    local s = State.buying
    if not s.active then return end
    if not sampIsLocalPlayerSpawned() or os.time() >= s.deadline then
        buy325.stop('Скупка остановлена или истекло ожидание')
        return
    end
    if s.stage == 'waiting_dialog' then
        tryAutoOpenShopTick(s)
        return
    end
    if s.stage == 'closing_wait' then
        if type(sampIsDialogActive) ~= 'function' or not sampIsDialogActive() then
            buy325.stop('Скупка завершена, меню закрыто')
        end
        return
    end
    if s.stage ~= 'menu_delay' then return end
    if type(sampGetCurrentDialogId) ~= 'function' or type(sampIsDialogActive) ~= 'function' then
        buy325.stop('Нет API проверки диалога')
        return
    end
    if not sampIsDialogActive() or sampGetCurrentDialogId() ~= 10 then
        buy325.stop('Диалог скупки закрыт')
        return
    end
    if not sale324Ready(s) then return end
    buy325.send(10, s.search_row or 0, '', 'waiting_search')
end

function Dependencies.events.onSendDialogResponse(id, button, listbox, input)
    if id == 1295 and button == 1 then
        local now_ts = os.time()
        State.auto_pr.last_vr_time = now_ts
        Settings.auto_pr.last_vr_time = now_ts
        saveJsonFile(UI.PATH_SETTINGS, Settings)
    end
    if State.buying.active and State.buying.stage=='menu_delay' then buy325.stop('Ручное действие во время скупки') end
    local s = State.selling
    if not s.active then return end
    if s.stage ~= 'paused_dialog' then return end
    if id ~= 240 then sale314Stop('Посторонний ответ диалога'); return end
    if button ~= 0 then sale314Stop('Ручное подтверждение: запустите продажу заново'); return end
    if input ~= '' then sale314Stop('Неожиданный ответ диалога'); return end
    s.stage = 'skip_pending'
    s.deadline = os.time() + 12
end

function Dependencies.events.onShowDialog(id, style, title, b1, b2, text)
    if State.buying.active then return buy325.dialog(id, style, title, b1, b2, text) end
    local clean_title = cleanTextColors(title)
    local clean_text = cleanTextColors(text)
    if State.auto_pr.pending_vr_response then
        local low_title = to_lower(clean_title)
        local low_text = to_lower(clean_text)
        local low_b1 = to_lower(cleanTextColors(b1 or ""))
        local low_b2 = to_lower(cleanTextColors(b2 or ""))
        local is_excluded = (id == 8 or id == 9 or id == 10 or id == 11 or id == 15 or id == 240 or id == 731 or id == 734 or id == 800 or id == 801 or id == 1190 or id == 1191)
            or low_title:find("статистика игрока", 1, true)
            or low_title:find("информация о предмете", 1, true)
            or low_title:find("покупка товара", 1, true)
            or low_title:find("продажа товара", 1, true)
            or low_title:find("управление лавкой", 1, true)
            or low_title:find("выберите операцию", 1, true)
        if not is_excluded and (style == 0 or style == 2 or style == 4 or style == 5) then
            local is_vr_dialog = id == 1296 or id == 1295
                or low_text:find("реклам", 1, true)
                or low_title:find("реклам", 1, true)
                or low_text:find("vip", 1, true)
                or low_title:find("vip", 1, true)
                or low_text:find("вип", 1, true)
                or low_title:find("вип", 1, true)
                or low_text:find("объявлен", 1, true)
                or (low_text:find("стоимост", 1, true) and low_text:find("чат", 1, true))
            if is_vr_dialog then
                local is_final_confirm = id == 1295
                    or low_text:find("вы уверены", 1, true)
                    or low_text:find("собираетесь подать рекламу", 1, true)
                    or (State.auto_pr.vr_stage or 0) >= 2
                if is_final_confirm then
                    State.auto_pr.pending_vr_response = false
                    State.auto_pr.vr_stage = 0
                    local now_confirm = os.time()
                    State.auto_pr.last_vr_time = now_confirm
                    Settings.auto_pr.last_vr_time = now_confirm
                    saveJsonFile(UI.PATH_SETTINGS, Settings)
                    Tasks.remove_by_name("auto_pr_vr_timeout")
                else
                    State.auto_pr.vr_stage = 2
                    Tasks.add("auto_pr_vr_timeout", function()
                        State.auto_pr.pending_vr_response = false
                        State.auto_pr.vr_stage = 0
                    end, 3000)
                end
                if style == 2 or style == 4 or style == 5 then
                    local row_idx = nil
                    local idx = 0
                    for line in (tostring(text or ""):gsub('\r\n', '\n') .. '\n'):gmatch('([^\n]*)\n') do
                        local clean_row = to_lower(cleanTextColors(line))
                        if clean_row:find("реклам", 1, true)
                            and not clean_row:find("не реклам", 1, true)
                            and not clean_row:find("без реклам", 1, true)
                            and not clean_row:find("обычн", 1, true) then
                            row_idx = idx
                            break
                        end
                        idx = idx + 1
                    end
                    if row_idx == nil then
                        idx = 0
                        for line in (tostring(text or ""):gsub('\r\n', '\n') .. '\n'):gmatch('([^\n]*)\n') do
                            local clean_row = to_lower(cleanTextColors(line))
                            local padded = " " .. clean_row:gsub("[%p%c]", " ") .. " "
                            if padded:find(" да ", 1, true) or clean_row:find("оплат", 1, true) or clean_row:find("платн", 1, true) then
                                row_idx = idx
                                break
                            end
                            idx = idx + 1
                        end
                    end
                    if style == 5 and row_idx and row_idx > 0 then row_idx = row_idx - 1 end
                    sampSendDialogResponse(id, 1, row_idx or 0, "")
                else
                    local pad_b1 = " " .. low_b1:gsub("[%p%c]", " ") .. " "
                    local pad_b2 = " " .. low_b2:gsub("[%p%c]", " ") .. " "
                    local b1_pos = pad_b1:find(" да ", 1, true) or low_b1:find("реклам", 1, true) or low_b1:find("оплат", 1, true) or low_b1:find("отправ", 1, true) or low_b1:find("подтверд", 1, true)
                    local b2_pos = pad_b2:find(" да ", 1, true) or low_b2:find("реклам", 1, true) or low_b2:find("оплат", 1, true) or low_b2:find("отправ", 1, true) or low_b2:find("подтверд", 1, true)
                    local b1_neg = pad_b1:find(" нет ", 1, true) or low_b1:find("отмен", 1, true) or low_b1:find("закры", 1, true) or low_b1:find("обыч", 1, true)
                    local btn = 1
                    if not b1_pos and (b2_pos or (b1_neg and low_b2 ~= "")) then
                        btn = 0
                    end
                    sampSendDialogResponse(id, btn, 0, "")
                end
                return false
            end
        end
    end
    tradeAssistDialog(id, style, title, text)

    if clean_title:find("Покупка товара", 1, true) or clean_title:find("Продажа товара", 1, true) then
        local seller = clean_text:match("продавца%s+(.-)%[%d+%]") or clean_text:match("скупщику%s+(.-)%[%d+%]")
        if seller then
            State.last_manual_buy_seller = seller
        end
    end

    if clean_title:find("Статистика игрока") or clean_text:find("Текущее состояние счета") then
        local found_nick = nil
        local found_acc_id = 0
        for line in clean_text:gmatch("[^\r\n]+") do
            if line:find("Имя %(en%.%):") then
                local nick_match = line:match("Имя %(en%.%):%s*([%w_]+)")
                if nick_match then found_nick = nick_match end
            end
            if line:find("Номер аккаунта:") then
                local id_match = line:match("Номер аккаунта:%s*(%d+)")
                if id_match then found_acc_id = tonumber(id_match) end
            end
        end

        local settings_changed = false
        if found_nick and UI.player_nickname ~= found_nick then
            UI.player_nickname = found_nick
            Settings.last_nickname = found_nick
            settings_changed = true
            replayPendingMarketplaceCEF()
        end
        if found_acc_id > 0 and UI.account_id ~= found_acc_id then
            UI.account_id = found_acc_id
            Settings.last_account_id = found_acc_id
            settings_changed = true
        end

        local stats = parseStatsDialog(text)
        if UI.player_nickname_rus ~= "" and Settings.last_nickname_rus ~= UI.player_nickname_rus then
            Settings.last_nickname_rus = UI.player_nickname_rus
            settings_changed = true
        end
        if settings_changed then
            saveJsonFile(UI.PATH_SETTINGS, Settings)
        end

        if stats and stats.level and stats.level > 0 then
            if found_acc_id > 0 then stats.account_id = found_acc_id end
            sendStatsToAPI(stats)
        end

        if State.pending_test_tg then
            local pending = State.pending_test_tg
            State.pending_test_tg = nil
            Tasks.remove_by_name("tg_stats_wait")
            executeTestTgRequest(pending.token, pending.callback, pending.options, 1)
        elseif found_acc_id > 0 and isTokenPresent() and not ApiState.key_valid then
            checkVipStatus(Settings.api_key, 0)
        end

        if State.stats_requested then
            State.stats_requested = false
            if isTokenPresent() then checkVipStatus(Settings.api_key, 0) end
            return false
        end
        if State.silent_stats then
            State.silent_stats = false
            if State.pending_nickname_bind_check then
                State.pending_nickname_bind_check = false
                if UI.player_nickname ~= "" and isTokenPresent() then
                    checkVipStatus(Settings.api_key, 0)
                end
            end
            return false
        end
    end

    if id == 8 and (title:find("Название лавки") or title:find("Название")) then
        if Settings.auto_name and Settings.shop_name ~= "" then
            lua_thread.create(function()
                wait(200)
                sampSendDialogResponse(id, 1, 0, Dependencies.u8:decode(Settings.shop_name))
            end)
            return false
        end
    end

    if State.inventory_scan.active then
        if id == 731 or id == 1191 then
            if State.inventory_scan.stage == "settings" then
                local list_idx = -1
                local current_idx = 0
                for line in text:gmatch("[^\r\n]+") do
                    local c_line = cleanTextColors(line):gsub("%s+", "")
                    if c_line:find("Настройкиинвентаря") then 
                        list_idx = (style == 5 and current_idx - 1) or current_idx 
                        break 
                    end
                    current_idx = current_idx + 1
                end
                if list_idx ~= -1 then
                    sampSendDialogResponse(id, 1, list_idx, "")
                end
            elseif State.inventory_scan.stage == "parsing" then
                sampSendDialogResponse(id, 0, 0, "")
            end
            return false
        end
        
        if id == 734 or id == 1190 then
            if State.inventory_scan.stage == "settings" then
                local list_idx = -1
                local current_idx = 0
                local is_enabled = false
                
                for line in text:gmatch("[^\r\n]+") do
                    local c_line = cleanTextColors(line):gsub("%s+", "")
                    if c_line:find("Новыйинвентарь") or c_line:find("НовыйCEFинвентарь") then
                        list_idx = (style == 5 and current_idx - 1) or current_idx
                        if c_line:find("Включено") or c_line:find("Включен") then 
                            is_enabled = true 
                        end
                        break
                    end
                    current_idx = current_idx + 1
                end
                
                if list_idx ~= -1 then
                    if is_enabled then
                        sampAddChatMessage("{F0AD4E}[RMarket] {FFFFFF}Перезапуск CEF инвентаря...", -1)
                        sampSendDialogResponse(id, 1, list_idx, "")
                    else
                        sampAddChatMessage("{F0AD4E}[RMarket] {FFFFFF}Чтение пакетов инвентаря...", -1)
                        State.inventory_scan.stage = "parsing"
                        sampSendDialogResponse(id, 1, list_idx, "")
                    end
                end
            elseif State.inventory_scan.stage == "parsing" then
                sampSendDialogResponse(id, 0, 0, "")
            end
            return false
        end
    end


    if State.selling.active then
        return sale314Dialog(id, style, title, b1, b2, text)
    end
end

function onSendPlayerSync(data)
    if UI.force_alt_sync_frames > 0 then
        data.keysData = Dependencies.bit.bor(data.keysData, 1024)
        UI.force_alt_sync_frames = UI.force_alt_sync_frames - 1
    end
end

Dependencies.events.onSendPlayerSync = onSendPlayerSync

function Dependencies.events.onServerMessage(color, text)
    local clean = cleanTextColors(text)
    local is_chat_message = clean:find("говорит:", 1, true) or clean:find("кричит:", 1, true) or clean:find("шепчет:", 1, true) or clean:find("%[%d+%]%s*:")

    if not is_chat_message then
        if (os.time() - (State.auto_pr.last_vr_attempt_time or 0)) <= 10 and not clean:find("%[%d+%]") then
            local low_clean = to_lower(clean)
            local is_vr_err = (low_clean:find("реклам", 1, true) or low_clean:find("vip", 1, true) or low_clean:find("вип", 1, true))
                and (low_clean:find("ошибк", 1, true) or low_clean:find("подожд", 1, true) or low_clean:find("можно отправлять", 1, true)
                    or low_clean:find("вы сможете", 1, true) or low_clean:find("осталось", 1, true) or low_clean:find("нельзя", 1, true)
                    or low_clean:find("недостаточно", 1, true) or low_clean:find("не хватает", 1, true) or low_clean:find("доступ", 1, true))
            if is_vr_err then
                State.auto_pr.pending_vr_response = false
                State.auto_pr.vr_stage = 0
                Tasks.remove_by_name("auto_pr_vr_timeout")
                local wait_sec = 30
                local has_rem_kw = low_clean:find("через", 1, true) or low_clean:find("осталось", 1, true) or low_clean:find("подожд", 1, true)
                if has_rem_kw and not low_clean:find("раз в", 1, true) then
                    local mins = tonumber(low_clean:match("(%d+)%s*мин")) or 0
                    local secs = tonumber(low_clean:match("(%d+)%s*сек")) or 0
                    local parsed = mins * 60 + secs
                    if parsed > 0 and parsed <= 360 then
                        wait_sec = parsed + 2
                    end
                elseif low_clean:find("недостаточно", 1, true) or low_clean:find("не хватает", 1, true) then
                    wait_sec = 60
                end
                local now_err = os.time()
                State.auto_pr.last_vr_time = now_err - State.auto_pr.vr_cooldown + wait_sec
                Settings.auto_pr.last_vr_time = State.auto_pr.last_vr_time
                saveJsonFile(UI.PATH_SETTINGS, Settings)
                if State.auto_pr.last_vr_item then
                    State.auto_pr.vr_cursor = State.auto_pr.last_vr_prev_cursor or 1
                    State.auto_pr.last_vr_item.next_send = State.auto_pr.last_vr_prev_next_send or 0
                    State.auto_pr.last_vr_item = nil
                end
            end
        end

        if clean:find("^Server closed the connection%.") or clean:find("^Сервер закрыл соединение%.") then
            sendDisconnectNotification("Кик / Сервер закрыл соединение")
        elseif clean:find("^You are banned from this server%.") then
            sendDisconnectNotification("IP или Аккаунт заблокирован сервером")
        elseif clean:find("^Вы были кикнуты") or clean:find("^You were kicked") then
            sendDisconnectNotification("Вас кикнул Администратор")
        end

        local admin_name, kick_reason = clean:match("^%[Информация%] Администратор (.-) %[%d+%] закончил торговлю Вашей лавки, причина: (.+)")
        if admin_name and kick_reason then
            clearMobileMarketplace(true)
            if isTokenVerified() then
                local ip, port = sampGetCurrentServerAddress()
                local server_name = getServerDisplayName(normalizeServerId(ip .. ":" .. port))
                signedRequest("POST", "/notify", {
                    secret_key = Settings.api_key,
                    data = {
                        type = "admin_closed_shop",
                        admin = admin_name,
                        reason = kick_reason,
                        account = getSafeLocalNickname(),
                        server = server_name
                    }
                })
            end
        end

        if clean:find("^[_=]+.*Банковский чек") or clean:find("^[_=]+.*PAYDAY") then
            State.payday.active = true
            State.payday.timer = os.clock()
            State.payday.data = { dep = 0, dep_cur = 0, bank = 0, bank_cur = 0, exp = 0, exp_cur = 0, exp_max = 0, az = 0, az_cur = 0, lvl = 0, shard = nil }
            Tasks.add("payday_fallback", sendPayDayData, 1500)
        elseif State.payday.active then
            if os.clock() - State.payday.timer > 8.0 then
                sendPayDayData()
            elseif clean:find("Депозит в банке:") then
                local current = clean:match("Депозит в банке:%s*([%d%.,%s]+)")
                local plus = clean:match("%+%s*([%d%.,%s]+)")
                if current then State.payday.data.dep_cur = current:gsub("[%.,%s]", "") end
                if plus then State.payday.data.dep = plus:gsub("[%.,%s]", "") end
            elseif clean:find("На банковском счету:") then
                local current = clean:match("На банковском счету:%s*([%d%.,%s]+)")
                local plus = clean:match("%+%s*([%d%.,%s]+)")
                if current then State.payday.data.bank_cur = current:gsub("[%.,%s]", "") end
                if plus then State.payday.data.bank = plus:gsub("[%.,%s]", "") end
            elseif clean:find("Ваш игровой уровень:") then
                local lvl, exp_c, exp_m = clean:match("уровень:%s*(%d+).-опыта:%s*(%d+)%s*/%s*(%d+)")
                local plus = clean:match("опыта.-%+%s*([%d%.,%s]+)")
                if lvl then State.payday.data.lvl = lvl end
                if exp_c then State.payday.data.exp_cur = exp_c end
                if exp_m then State.payday.data.exp_max = exp_m end
                if plus then State.payday.data.exp = plus:gsub("[%.,%s]", "") end
            elseif clean:find("Всего донат%-очков:") then
                local current = clean:match("донат%-очков:%s*([%d%.,%s]+)")
                local plus = clean:match("%+%s*([%d%.,%s]+)")
                if current then State.payday.data.az_cur = current:gsub("[%.,%s]", "") end
                if plus then State.payday.data.az = plus:gsub("[%.,%s]", "") end
            elseif clean:find("%[Бонус%] Вы получили Осколок") then
                local shard_name = clean:match("%[Бонус%] Вы получили (Осколок [^%.]+)")
                if shard_name then State.payday.data.shard = shard_name end
            elseif clean:find("^%s*[_=]+%s*$") then
                sendPayDayData()
            end
        end

        if clean:match("^%[Авторынок%]") and clean:find("Вы продали", 1, true) then
            local car_name, buyer, price_str = clean:match("^%[Авторынок%]%s*Вы продали%s+(.-)%s+игроку%s+(.-)%s+за%s+([%d%.%,%s]+)%s*руб%.?")
            if car_name and buyer and price_str then
                car_name = car_name:match("^%s*(.-)%s*$")
                buyer = buyer:match("^%s*(.-)%s*$")
                local price = tonumber((price_str:gsub("%D", ""))) or 0
                if price > 0 then
                    api_SubmitCarSale(car_name, price)
                    addTransactionLog({
                        timestamp = os.time(),
                        date = os.date("%Y-%m-%d %H:%M:%S"),
                        type = "car_sale",
                        player = buyer,
                        item = car_name,
                        amount = 1,
                        price = price,
                        total = price
                    }, "shop_message")
                end
            end
        end
    end

    if not is_chat_message and clean:match("^%[Лавка%]") then
        local shop_text = clean:gsub("^%[Лавка%]%s*", "")
        if shop_text:find("Вы отказались от аренды лавки", 1, true)
            or shop_text:find("Вы сняли лавку", 1, true)
            or shop_text:find("Ваша лавка была закрыта", 1, true)
            or shop_text:find("Вы покинули лавку", 1, true) then
            clearMobileMarketplace(true)
        else
            local is_sale, player, raw_item_and_amount, total_str
            if shop_text:find("приобрел у Вас", 1, true) then
                is_sale = true
                player, raw_item_and_amount, total_str = shop_text:match("^(.-) приобрел у Вас (.-) за ([%d%.%,%s]+) руб%.?")
            elseif shop_text:find("продал Вам", 1, true) then
                is_sale = false
                player, raw_item_and_amount, total_str = shop_text:match("^(.-) продал Вам (.-) за ([%d%.%,%s]+) руб%.?")
            end
            if player and not player:find("%[%d+%]") and not player:find(":") and raw_item_and_amount and total_str then
                local model_id = tonumber(raw_item_and_amount:match("%(id:%s*(%d+)%)")) or 0
                raw_item_and_amount = raw_item_and_amount:gsub("%s*%(id:%s*%d+%)$", ""):gsub("%s*%(id:%s*%d+%)%s*", " ")
                local item, amount = raw_item_and_amount:match("^(.-)%s*%((%d+)%s*шт%.?%)$")
                if not item then item, amount = raw_item_and_amount, "1" end
                amount = tonumber(amount) or 1
                local total = tonumber((total_str:gsub("%D", ""))) or 0
                local meta = parseItemMetadata(item)
                local clean_i = cleanItemName(item)
                if model_id <= 0 then model_id = findRealIndexByName(clean_i) or 0 end
                addTransactionLog({
                    timestamp = os.time(),
                    date = os.date("%Y-%m-%d %H:%M:%S"),
                    type = is_sale and "sale" or "purchase",
                    player = player,
                    item = clean_i,
                    model_id = model_id,
                    quality = meta.quality,
                    enchant = meta.enchant,
                    amount = amount,
                    price = amount > 0 and math.floor(total / amount) or total,
                    total = total
                }, "shop_message")
            end
        end
    end

    if StateMarket.gps_active and StateMarket.gps_target then
        local target = StateMarket.gps_target
        if clean:find("ID:%s*(%d+)%s*|%s*Имя:%s*" .. target) then
            local found_id = clean:match("ID:%s*(%d+)")
            if found_id then
                StateMarket.gps_active = false
                StateMarket.gps_target = nil
                sampSendChat("/findilavka " .. found_id)
                sampAddChatMessage("{5CB85C}[RMarket] {FFFFFF}Метка на лавку установлена!", -1)
                return false
            end
        elseif clean:find("Игрок не найден") or clean:find("Ничего не найдено") then
            StateMarket.gps_active = false
            StateMarket.gps_target = nil
            sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Игрок оффлайн. Невозможно поставить метку.", -1)
            return false
        end
    end

    if not is_chat_message then
        parseSuccessTradeNotification(clean, "chat_success")
    end
end

function parseMobileCEF(msgId, subId, json_str)
    local ok, decoded = pcall(Dependencies.cjson.decode, json_str)
    if not ok or type(decoded) ~= "table" then return end

    local data = decoded
    if type(data[1]) == "table" then
        local event_data = data[1]
        if type(event_data.data) == "table" then
            data = event_data.data
        else
            data = event_data
        end
    elseif type(data.data) == "table" then
        data = data.data
    end

    if type(data) ~= "table" then return end
    captureMarketplaceCEF(msgId, subId, data)
    if type(data.items) ~= "table" then return end

    if State.inventory_scan.active and (msgId == 52 or msgId == 64 or msgId == 67)
        and tonumber(data.type) == 1 then
        if State.inventory_scan.stage == "waiting_user" then State.inventory_scan.stage = "parsing" end
        local max_slot = tonumber(data.max_slot)
        local reached_end = false

        for _, item in ipairs(data.items) do
            local slot_id = tonumber(item.slot)

            if slot_id then
                if max_slot and max_slot > 0 and slot_id == max_slot - 1 then
                    reached_end = true
                end

                local item_amt = tonumber(item.count) or tonumber(item.amount)
                local has_explicit_amount = item_amt ~= nil

                if not item_amt and item.text then
                    local clean_txt = tostring(item.text):gsub("{%x%x%x%x%x%x}", "")
                    local num_str = clean_txt:match("%d+")
                    if num_str then
                        item_amt = tonumber(num_str)
                        has_explicit_amount = true
                    end
                end

                item_amt = item_amt or 1

                local existing_item
                for _, v in ipairs(UI.inv_items) do
                    if v.slot == slot_id then
                        existing_item = v
                        break
                    end
                end

                if existing_item then
                    if has_explicit_amount and item_amt > 1 then
                        existing_item.amount = item_amt
                        existing_item.max_amount = item_amt
                    end
                elseif item.item and tonumber(item.available) == 1 and tonumber(item.is_use) ~= 1 then
                    local m_id = tonumber(item.item)

                    if m_id then
                        local name = UI.item_names[tostring(m_id)]
                        if name and name ~= "" then
                            table.insert(UI.inv_items, {
                                name = name,
                                amount = item_amt,
                                model_id = m_id,
                                slot = slot_id,
                                max_amount = item_amt
                            })
                        end
                    end
                end
            end
        end

        if reached_end then finishInventoryScan() end
    end
end

function onReceiveRpc(id, bs)
    if id == 139 then scan315.reset('NEW_SESSION') end
    if id == 130 then
        sendDisconnectNotification("Подключение отклонено (Слишком много попыток)")
    end
end

addEventHandler('onReceivePacket', function(id, bs)
    if id == 32 then
        scan315.reset('DISCONNECT')
        sendDisconnectNotification("Потеря соединения (Disconnection Notification)")
        return
    elseif id == 33 then
        scan315.reset('DISCONNECT')
        sendDisconnectNotification("Потеряно соединение (Таймаут / Краш интернета)")
        return
    elseif id == 36 then
        scan315.reset('DISCONNECT')
        sendDisconnectNotification("Вам забанило IP адрес")
        return
    end
    if id == 220 then
        local saved_offset = raknetBitStreamGetReadOffset(bs)
        local scanning_packet = false
        local ok, err = pcall(function()
            raknetBitStreamSetReadOffset(bs, 0)
            local function available()
                if type(raknetBitStreamGetNumberOfUnreadBits) == 'function' then
                    return raknetBitStreamGetNumberOfUnreadBits(bs)
                elseif type(raknetBitStreamGetNumberOfBitsUsed) == 'function' then
                    return raknetBitStreamGetNumberOfBitsUsed(bs) - raknetBitStreamGetReadOffset(bs)
                end
            end
            local function need(n)
                local bits = available()
                if type(bits) == 'number' and bits < n then error('truncated CEF') end
            end
            need(16)
            if raknetBitStreamReadInt8(bs) % 256 ~= 220 then return end
            local pType = raknetBitStreamReadInt8(bs) % 256
            if pType == 17 then
                need(56)
                raknetBitStreamIgnoreBits(bs, 32)
                local len = raknetBitStreamReadInt16(bs) % 65536
                local encoded = raknetBitStreamReadInt8(bs)
                if len == 0 or len + encoded <= 0 or len + encoded > 65790 then return end
                local payload
                if encoded ~= 0 then
                    need(1)
                    payload = raknetBitStreamDecodeString(bs, len + encoded)
                else
                    need(len * 8)
                    payload = raknetBitStreamReadString(bs, len)
                end
                if type(payload) == 'string' then
                    payload = payload:gsub('%z', '')
                    if payload:find("cef.addNotification", 1, true) then
                        local _, _, body = payload:match("^%s*window%.executeEvent%('([%w_.]+)',%s*([`'])%s*(.-)%s*%2%);%s*$")
                        if body then
                            local ok_n, n_args = pcall(Dependencies.cjson.decode, body)
                            if ok_n and type(n_args) == "table" then
                                for _, part in ipairs(n_args) do
                                    if type(part) == "string" then
                                        local txt = utf8ToCp1251Fast(part)
                                        if txt:find("Вы завершили торговлю", 1, true) then
                                            clearMobileMarketplace(true)
                                        else
                                            parseSuccessTradeNotification(txt, "cef_success")
                                        end
                                    end
                                end
                            end
                        end
                    end
                    local is_inv_ev = payload:find("event.inventory.", 1, true) ~= nil or payload:find("event.setActiveView", 1, true) ~= nil
                    scanning_packet = is_inv_ev
                    local parsed = pcall(scan315.parse, payload)
                    if not parsed and is_inv_ev then scan315.fail('OBSERVER_ERROR') end
                    if State.selling.active then sale314ParsePayload(payload) end
                    if State.shop_copy.active then shopCopyParsePayload(payload) end
                else
                    scan315.fail('EMPTY_PAYLOAD')
                end
            elseif pType == 84 then
                need(16)
                local interfaceid = raknetBitStreamReadInt8(bs) % 256
                local subid = raknetBitStreamReadInt8(bs) % 256
                local should_parse = (interfaceid == 60 and (subid == 0 or subid == 1 or subid == 2))
                    or (interfaceid == 6 and subid == 0)
                    or (State.inventory_scan.active and (interfaceid == 52 or interfaceid == 64 or interfaceid == 67))
                if should_parse then
                    need(24)
                    local len = raknetBitStreamReadInt16(bs) % 65536
                    local encoded = raknetBitStreamReadInt8(bs)
                    local payload
                    if encoded ~= 0 then
                        if len + encoded <= 0 then return end
                        need(1)
                        payload = raknetBitStreamDecodeString(bs, len + encoded)
                    else
                        need(len * 8)
                        payload = raknetBitStreamReadString(bs, len)
                    end
                    if type(payload) == 'string' and payload ~= '' then
                        parseMobileCEF(interfaceid, subid, payload:gsub('%z',''))
                    end
                end
            end
        end)
        raknetBitStreamSetReadOffset(bs, saved_offset)
        if not ok and scanning_packet then scan315.fail('PACKET_ERROR') end
        if not ok and State.selling.active then
            sale314Log('PACKET_PARSE_FAILED')
            sale314Stop('Ошибка чтения CEF')
        end
    end
end)

function formatMoney(amount)
    local left, num, right = string.match(tostring(amount), '^([^%d]*%d)(%d*)(.-)$')
    return left .. (num:reverse():gsub('(%d%d%d)', '%1.'):reverse()) .. right
end

function getCurrencyIcon()
    if UI.currency_icon then return UI.currency_icon end
    local ok, icon = pcall(Dependencies.fa, 'ruble_sign')
    if not ok or type(icon) ~= "string" or icon == "" then
        icon = Dependencies.fa('coins')
    end
    UI.currency_icon = icon
    return icon
end

function measureMoney(amount)
    Dependencies.imgui.PushFont(UI.font_main)
    local value_width = Dependencies.imgui.CalcTextSize(formatMoney(amount)).x
    Dependencies.imgui.PopFont()
    Dependencies.imgui.PushFont(UI.font_fa)
    local icon_width = Dependencies.imgui.CalcTextSize(getCurrencyIcon()).x
    Dependencies.imgui.PopFont()
    return value_width + icon_width + D(5), value_width
end

function drawMoney(dl, x, y, amount, color)
    local value = formatMoney(amount)
    local total_width, value_width = measureMoney(amount)
    Dependencies.imgui.PushFont(UI.font_main)
    dl:AddText(Dependencies.imgui.ImVec2(x, y), Dependencies.imgui.ColorConvertFloat4ToU32(color), value)
    Dependencies.imgui.PopFont()
    Dependencies.imgui.PushFont(UI.font_fa)
    dl:AddText(Dependencies.imgui.ImVec2(x + value_width + D(5), y), Dependencies.imgui.ColorConvertFloat4ToU32(color), getCurrencyIcon())
    Dependencies.imgui.PopFont()
    return total_width
end

UI.LOWERCASE_MAP = {}
for i = 0, 255 do
    local char = string.char(i)
    if i >= 192 and i <= 223 then
        UI.LOWERCASE_MAP[char] = string.char(i + 32)
    elseif i == 168 then
        UI.LOWERCASE_MAP[char] = string.char(184)
    else
        UI.LOWERCASE_MAP[char] = string.lower(char)
    end
end

function to_lower(str)
    if type(str) ~= "string" then return "" end
    return (str:gsub(".", UI.LOWERCASE_MAP))
end

SmartSearch.levenshteinWithin = function(s1, s2, max_distance)
    if math.abs(#s1 - #s2) > max_distance then return max_distance + 1 end
    if #s1 == 0 then return #s2 end
    if #s2 == 0 then return #s1 end

    local previous = {}
    for j = 0, math.min(#s2, max_distance) do previous[j] = j end

    for i = 1, #s1 do
        local current = {}
        local start_j = math.max(1, i - max_distance)
        local end_j = math.min(#s2, i + max_distance)
        if start_j == 1 then current[0] = i else current[start_j - 1] = max_distance + 1 end
        local row_min = max_distance + 1

        for j = start_j, end_j do
            local cost = s1:sub(i, i) == s2:sub(j, j) and 0 or 1
            current[j] = math.min(
                (previous[j] or max_distance + 1) + 1,
                (current[j - 1] or max_distance + 1) + 1,
                (previous[j - 1] or max_distance + 1) + cost
            )
            row_min = math.min(row_min, current[j])
        end

        if row_min > max_distance then return max_distance + 1 end
        previous = current
    end

    return previous[#s2] or max_distance + 1
end

SmartSearch.fixLayout = function(text)
    local result = {}
    for i = 1, #text do
        local char = text:sub(i, i)
        table.insert(result, UI.LAYOUT_MAP[char] or char)
    end
    return table.concat(result)
end

SmartSearch.tokenize = function(text)
    local tokens = {}
    for word in text:gmatch("%S+") do table.insert(tokens, word) end
    return tokens
end

SmartSearch.prepareQuery = function(query)
    local fixed = SmartSearch.fixLayout(query)
    return {
        text = query,
        tokens = SmartSearch.tokenize(query),
        fixed = fixed,
        fixed_tokens = SmartSearch.tokenize(fixed)
    }
end

SmartSearch.getMatchScore = function(query, entry)
    local q_norm = query.text
    local t_norm = entry.search_name
    if q_norm == t_norm then return 100 end
    local find_start = t_norm:find(q_norm, 1, true)
    if find_start then
        if find_start == 1 or t_norm:sub(find_start-1, find_start-1) == " " then return 90 else return 80 end
    end
    local q_tokens = query.tokens
    if #q_tokens > 1 then
        local all_words_found = true
        for _, q_word in ipairs(q_tokens) do
            if not t_norm:find(q_word, 1, true) then all_words_found = false break end
        end
        if all_words_found then return 75 end
    end
    local q_fixed = query.fixed
    if q_fixed ~= q_norm then
        if t_norm:find(q_fixed, 1, true) then return 70 end
        local fixed_tokens = query.fixed_tokens
        if #fixed_tokens > 1 then
            local all_fixed_found = true
            for _, f_word in ipairs(fixed_tokens) do
                if not t_norm:find(f_word, 1, true) then all_fixed_found = false break end
            end
            if all_fixed_found then return 65 end
        end
    end
    if #q_norm > 3 then
        local t_tokens = entry.search_tokens
        if not t_tokens then
            t_tokens = SmartSearch.tokenize(t_norm)
            entry.search_tokens = t_tokens
        end
        local total_words_matched = 0
        local fuzzy_penalty = 0
        for _, q_word in ipairs(q_tokens) do
            local best_word_score = 0
            for _, t_word in ipairs(t_tokens) do
                if t_word == q_word then best_word_score = 10
                elseif t_word:find(q_word, 1, true) then best_word_score = 8
                elseif #q_word > 2 and #t_word > 2 then
                    local allowed_errors = math.floor(#q_word / 3) 
                    local dist = SmartSearch.levenshteinWithin(q_word, t_word, allowed_errors)
                    if dist <= allowed_errors then best_word_score = 6 - dist end
                end
            end
            if best_word_score > 0 then
                total_words_matched = total_words_matched + 1
                fuzzy_penalty = fuzzy_penalty + (10 - best_word_score)
            end
        end
        if total_words_matched > 0 and total_words_matched == #q_tokens then
            return 60 - fuzzy_penalty 
        end
    end
    return 0
end

local function getContrastTextColor(bg_col)
    local lum = 0.299 * bg_col.x + 0.587 * bg_col.y + 0.114 * bg_col.z
    return lum > 0.62 and THEME.text_primary or THEME.text_on_accent
end

function updateResponsiveUi()
    local screen_w, screen_h = getScreenResolution()
    local short_side = math.min(screen_w, screen_h)
    UI.scale = math.min(1.6, math.max(0.75, short_side / 720.0)) * Settings.ui_scale

    local io = Dependencies.imgui.GetIO()
    io.FontGlobalScale = UI.scale

    local style = Dependencies.imgui.GetStyle()
    style.WindowRounding = D(14)
    style.ChildRounding = D(10)
    style.FrameRounding = D(8)
    style.ScrollbarSize = D(8)
    style.ScrollbarRounding = D(6)
    style.WindowPadding = Dependencies.imgui.ImVec2(0, 0)
    style.FramePadding = Dependencies.imgui.ImVec2(D(12), D(10))
    style.ItemSpacing = Dependencies.imgui.ImVec2(D(10), D(10))
    style.ItemInnerSpacing = Dependencies.imgui.ImVec2(D(8), D(8))
    style.GrabMinSize = D(20)
end

function DrawRowAligned(label, val_str, val_col, icon, content_w, is_money)
    local icon_width = 0
    local currency_width = 0
    Dependencies.imgui.PushFont(UI.font_main)
    local label_size = Dependencies.imgui.CalcTextSize(label)
    local value_size = Dependencies.imgui.CalcTextSize(val_str)
    Dependencies.imgui.PopFont()
    if is_money then currency_width = measureMoney(val_str) - value_size.x end
    if UI.font_fa and icon then
        Dependencies.imgui.PushFont(UI.font_fa)
        icon_width = Dependencies.imgui.CalcTextSize(icon).x
        Dependencies.imgui.TextColored(THEME.text_secondary, icon)
        Dependencies.imgui.PopFont()
        Dependencies.imgui.SameLine(0, D(8))
    end
    Dependencies.imgui.PushFont(UI.font_main)
    Dependencies.imgui.TextColored(THEME.text_secondary, label)
    if icon_width + label_size.x + value_size.x + currency_width + D(16) <= content_w then
        Dependencies.imgui.SameLine(D(14) + content_w - value_size.x - currency_width)
    end
    Dependencies.imgui.TextColored(val_col, val_str)
    if is_money then
        Dependencies.imgui.SameLine(0, D(5))
        Dependencies.imgui.PushFont(UI.font_fa)
        Dependencies.imgui.TextColored(val_col, getCurrencyIcon())
        Dependencies.imgui.PopFont()
    end
    Dependencies.imgui.PopFont()
end

function renderLiveProfitHUD()
    if not Settings.show_live_hud or UI.win_state[0] or cfg_modal.active or UI.presets330.modal.active or State.show_db_modal
        or State.inventory_scan.active or State.selling.active or State.buying.active or State.shop_copy.active then return end

    local sw, sh = getScreenResolution()
    local expanded = UI.hud_expanded
    local max_width = math.max(D(220), sw - D(24))
    local hud_w = math.min(max_width, D(expanded and 350 or 320))
    local hud_h = expanded and D(220) or Touch(58)

    if Settings.hud_pos_x == nil or Settings.hud_pos_y == nil or Settings.hud_pos_x == -1 then
        Dependencies.imgui.SetNextWindowPos(Dependencies.imgui.ImVec2(sw - D(16), sh - D(16)), Dependencies.imgui.Cond.Always, Dependencies.imgui.ImVec2(1, 1))
    else
        Settings.hud_pos_x = math.max(0, math.min(Settings.hud_pos_x, sw - hud_w))
        Settings.hud_pos_y = math.max(0, math.min(Settings.hud_pos_y, sh - hud_h))
        Dependencies.imgui.SetNextWindowPos(Dependencies.imgui.ImVec2(Settings.hud_pos_x, Settings.hud_pos_y), Dependencies.imgui.Cond.Always)
    end
    Dependencies.imgui.SetNextWindowSize(Dependencies.imgui.ImVec2(hud_w, hud_h), Dependencies.imgui.Cond.Always)

    Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.WindowPadding, Dependencies.imgui.ImVec2(0, 0))
    Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowRounding, expanded and D(12) or hud_h / 2)
    Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowBorderSize, 0)
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.WindowBg, Dependencies.imgui.ImVec4(0, 0, 0, 0))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Border, Dependencies.imgui.ImVec4(0, 0, 0, 0))

    local flags = Dependencies.imgui.WindowFlags.NoTitleBar + Dependencies.imgui.WindowFlags.NoResize
        + Dependencies.imgui.WindowFlags.NoSavedSettings + Dependencies.imgui.WindowFlags.NoScrollbar
        + Dependencies.imgui.WindowFlags.NoScrollWithMouse + Dependencies.imgui.WindowFlags.NoBackground

    if Dependencies.imgui.Begin("##LiveProfitHUDMob", nil, flags) then
        local dl = Dependencies.imgui.GetWindowDrawList()
        local p = Dependencies.imgui.GetWindowPos()
        local bounds = Dependencies.imgui.ImVec2(p.x + hud_w, p.y + hud_h)
        local rounding = expanded and D(12) or hud_h / 2
        local earned = LogsState.today.earned or 0
        local spent = LogsState.today.spent or 0
        local trades_count = LogsState.today.trades or 0
        local dt = Dependencies.imgui.GetIO().DeltaTime
        UI.hud_anim.e = UI.hud_anim.e + (earned - UI.hud_anim.e) * dt * 8.0
        UI.hud_anim.s = UI.hud_anim.s + (spent - UI.hud_anim.s) * dt * 8.0
        local profit = math.floor(UI.hud_anim.e) - math.floor(UI.hud_anim.s)
        local profit_color = profit >= 0 and THEME.accent_success or THEME.accent_danger
        local profit_bg = profit >= 0
            and Dependencies.imgui.ImVec4(THEME.accent_success.x, THEME.accent_success.y, THEME.accent_success.z, 0.14)
            or Dependencies.imgui.ImVec4(THEME.accent_danger.x, THEME.accent_danger.y, THEME.accent_danger.z, 0.14)

        local close_size = Touch(40)
        local drag_w = expanded and (hud_w - close_size - D(5)) or hud_w
        local drag_h = expanded and Touch(48) or hud_h
        Dependencies.imgui.SetCursorScreenPos(p)
        local clicked = Dependencies.imgui.InvisibleButton(expanded and "##live_hud_header_drag" or "##live_hud_surface", Dependencies.imgui.ImVec2(drag_w, drag_h))
        local dragging = Dependencies.imgui.IsItemActive() and Dependencies.imgui.IsMouseDragging(0, -1.0)
        if dragging then
            UI.hud_dragged = true
            local delta = Dependencies.imgui.GetMouseDragDelta(0, -1.0)
            Settings.hud_pos_x = math.max(0, math.min(p.x + delta.x, sw - hud_w))
            Settings.hud_pos_y = math.max(0, math.min(p.y + delta.y, sh - hud_h))
            Dependencies.imgui.ResetMouseDragDelta(0)
            saveJsonFile(UI.PATH_SETTINGS, Settings)
        end
        if clicked then
            if not UI.hud_dragged and not expanded then UI.hud_expanded = true end
            UI.hud_dragged = false
        elseif Dependencies.imgui.IsMouseReleased(0) then
            UI.hud_dragged = false
        end

        dl:AddRectFilled(p, bounds, Dependencies.imgui.ColorConvertFloat4ToU32(Dependencies.imgui.ImVec4(THEME.bg_secondary.x, THEME.bg_secondary.y, THEME.bg_secondary.z, 0.97)), rounding)
        dl:AddRect(p, bounds, Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_primary), rounding, 15, D(1.5))

        if expanded then
            local title_y = p.y + D(13)
            local dot = Dependencies.imgui.ImVec2(p.x + D(20), title_y + D(10))
            dl:AddCircleFilled(dot, D(5), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_success))
            Dependencies.imgui.PushFont(UI.font_main)
            dl:AddText(Dependencies.imgui.ImVec2(p.x + D(34), title_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), Dependencies.u8"RMarket Live")
            local trades_text = Dependencies.u8(tostring(trades_count) .. " сделок")
            local trades_w = Dependencies.imgui.CalcTextSize(trades_text).x
            dl:AddText(Dependencies.imgui.ImVec2(p.x + hud_w - D(54) - trades_w, title_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), trades_text)
            Dependencies.imgui.PopFont()

            local close_pos = Dependencies.imgui.ImVec2(p.x + hud_w - close_size - D(5), p.y + D(5))
            Dependencies.imgui.SetCursorScreenPos(close_pos)
            if Dependencies.imgui.InvisibleButton("##live_hud_close", Dependencies.imgui.ImVec2(close_size, close_size)) then
                UI.hud_expanded = false
            end
            local close_active = Dependencies.imgui.IsItemActive()
            local close_hovered = Dependencies.imgui.IsItemHovered()
            local close_color = close_active and THEME.text_on_accent or (close_hovered and THEME.text_primary or THEME.text_secondary)
            if close_active or close_hovered then
                local close_bg = close_active and THEME.accent_danger or THEME.bg_tertiary
                dl:AddCircleFilled(Dependencies.imgui.ImVec2(close_pos.x + close_size / 2, close_pos.y + close_size / 2), close_size / 2, Dependencies.imgui.ColorConvertFloat4ToU32(close_bg))
            end
            local close_icon = Dependencies.fa('xmark')
            Dependencies.imgui.PushFont(UI.font_fa_large)
            local close_icon_size = Dependencies.imgui.CalcTextSize(close_icon)
            dl:AddText(Dependencies.imgui.ImVec2(close_pos.x + (close_size - close_icon_size.x) / 2, close_pos.y + (close_size - close_icon_size.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(close_color), close_icon)
            Dependencies.imgui.PopFont()

            local rows = {
                { label = Dependencies.u8"Доход сегодня", value = math.floor(UI.hud_anim.e), color = THEME.accent_success, icon = Dependencies.fa('arrow_up') },
                { label = Dependencies.u8"Расход сегодня", value = math.floor(UI.hud_anim.s), color = THEME.accent_danger, icon = Dependencies.fa('arrow_down') },
                { label = Dependencies.u8"Чистая прибыль", value = profit, color = profit_color, icon = Dependencies.fa('chart_pie') }
            }
            local row_h = D(46)
            local start_y = p.y + D(58)
            for i, row in ipairs(rows) do
                local row_y = start_y + (i - 1) * row_h
                if i == 3 then
                    dl:AddRectFilled(Dependencies.imgui.ImVec2(p.x + D(8), row_y - D(2)), Dependencies.imgui.ImVec2(p.x + hud_w - D(8), row_y + row_h - D(3)), Dependencies.imgui.ColorConvertFloat4ToU32(profit_bg), D(8))
                elseif i > 1 then
                    dl:AddLine(Dependencies.imgui.ImVec2(p.x + D(16), row_y - D(5)), Dependencies.imgui.ImVec2(p.x + hud_w - D(16), row_y - D(5)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(1))
                end
                local money_w = measureMoney(row.value)
                local value_x = p.x + hud_w - D(16) - money_w
                local icon_center = Dependencies.imgui.ImVec2(p.x + D(27), row_y + row_h / 2)
                dl:AddCircleFilled(icon_center, D(12), Dependencies.imgui.ColorConvertFloat4ToU32(Dependencies.imgui.ImVec4(row.color.x, row.color.y, row.color.z, 0.14)))
                Dependencies.imgui.PushFont(UI.font_fa)
                local row_icon_size = Dependencies.imgui.CalcTextSize(row.icon)
                dl:AddText(Dependencies.imgui.ImVec2(icon_center.x - row_icon_size.x / 2, icon_center.y - row_icon_size.y / 2 - D(2)), Dependencies.imgui.ColorConvertFloat4ToU32(row.color), row.icon)
                Dependencies.imgui.PopFont()
                dl:PushClipRect(Dependencies.imgui.ImVec2(p.x + D(44), row_y), Dependencies.imgui.ImVec2(value_x - D(8), row_y + row_h), true)
                Dependencies.imgui.PushFont(UI.font_main)
                dl:AddText(Dependencies.imgui.ImVec2(p.x + D(44), row_y + D(10)), Dependencies.imgui.ColorConvertFloat4ToU32(i == 3 and THEME.text_primary or THEME.text_secondary), row.label)
                Dependencies.imgui.PopFont()
                dl:PopClipRect()
                drawMoney(dl, value_x, row_y + D(10), row.value, row.color)
            end
        else
            local dot = Dependencies.imgui.ImVec2(p.x + D(22), p.y + hud_h / 2)
            local pulse = (math.sin(os.clock() * 5) + 1) * 0.5
            dl:AddCircleFilled(dot, D(9), Dependencies.imgui.ColorConvertFloat4ToU32(Dependencies.imgui.ImVec4(THEME.accent_success.x, THEME.accent_success.y, THEME.accent_success.z, 0.18 + pulse * 0.18)))
            dl:AddCircleFilled(dot, D(4), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_success))
            local live_text = Dependencies.u8"LIVE"
            Dependencies.imgui.PushFont(UI.font_main)
            local live_size = Dependencies.imgui.CalcTextSize(live_text)
            local left_x = p.x + D(38)
            local text_y = p.y + (hud_h - live_size.y) / 2
            dl:AddText(Dependencies.imgui.ImVec2(left_x, text_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), live_text)
            Dependencies.imgui.PopFont()
            local money_w = measureMoney(profit)
            drawMoney(dl, p.x + hud_w - D(16) - money_w, p.y + (hud_h - live_size.y) / 2, profit, profit_color)
        end
    end
    Dependencies.imgui.End()
    Dependencies.imgui.PopStyleColor(2)
    Dependencies.imgui.PopStyleVar(3)
end

Dependencies.imgui.OnInitialize(function()
    local io = Dependencies.imgui.GetIO()
    io.IniFilename = nil

    local style = Dependencies.imgui.GetStyle()
    style.WindowRounding    = 14.0
    style.ChildRounding     = 10.0
    style.FrameRounding     = 8.0
    style.ScrollbarSize     = 18.0
    style.ScrollbarRounding = 8.0
    style.WindowPadding     = Dependencies.imgui.ImVec2(0, 0)
    style.ItemSpacing       = Dependencies.imgui.ImVec2(10, 10)

    syncThemePalette(true)

    local config = Dependencies.imgui.ImFontConfig()
    config.MergeMode = false

    local font_path = getWorkingDirectory() .. '/resource/fonts/trebucbd.ttf'

    UI.font_main = io.Fonts:AddFontFromFileTTF(font_path, 20.0, config, io.Fonts:GetGlyphRangesCyrillic())

    local icon_config = Dependencies.imgui.ImFontConfig()
    icon_config.MergeMode = true
    icon_config.GlyphOffset = Dependencies.imgui.ImVec2(0, 0)
    local fa_ranges = Dependencies.imgui.new.ImWchar[3](Dependencies.fa.min_range, Dependencies.fa.max_range, 0)

    UI.font_fa = io.Fonts:AddFontFromMemoryCompressedBase85TTF(Dependencies.fa.get_font_data_base85('solid'), 20.0, icon_config, fa_ranges)

    local large_icon_config = Dependencies.imgui.ImFontConfig()
    UI.font_fa_large = io.Fonts:AddFontFromMemoryCompressedBase85TTF(Dependencies.fa.get_font_data_base85('solid'), 28.0, large_icon_config, fa_ranges)
end)

function renderSourceCard(item, is_sell, index, target_table)
    local w = Dependencies.imgui.GetContentRegionAvail().x
    local h = D(92)
    local p = Dependencies.imgui.GetCursorScreenPos()
    local dl = Dependencies.imgui.GetWindowDrawList()

    local is_added = false
    local added_idx = nil
    if is_sell then
        for k, v in ipairs(target_table) do
            if v.name == item.name then
                is_added = true
                added_idx = k
                break
            end
        end
    end

    Dependencies.imgui.SetCursorScreenPos(p)
    Dependencies.imgui.InvisibleButton("##src_"..tostring(is_sell).."_"..index, Dependencies.imgui.ImVec2(w, h))
    local is_active = Dependencies.imgui.IsItemActive()

    if Dependencies.imgui.IsItemHovered() and Dependencies.imgui.IsMouseReleased(0) and not touch_state.is_dragging then
        if not is_added then
            table.insert(target_table, {
                name = item.name,
                model_id = item.model_id or item.index,
                amount = item.max_amount or 1,
                max_amount = item.max_amount,
                price = 1000,
                auto_max = is_sell
            })
            if is_sell then saveJsonFile(UI.PATH_CFG_SELL, UI.config_sell) else saveJsonFile(UI.PATH_CFG_BUY, UI.config_buy) end
        elseif added_idx and target_table[added_idx] then
            local t_item = target_table[added_idx]
            cfg_modal.active = true
            cfg_modal.item = t_item
            cfg_modal.index = added_idx
            cfg_modal.is_sell = is_sell
            cfg_modal.target_table = target_table
            cfg_modal.auto_max = t_item.auto_max or false
            Dependencies.ffi.copy(cfg_modal.buf_price, tostring(t_item.price))
            Dependencies.ffi.copy(cfg_modal.buf_amount, tostring(t_item.amount or 1))
        end
    end

    local bg_col = THEME.bg_secondary
    local border_col = THEME.border
    if is_added then
        bg_col = THEME.badge_buy_bg
        border_col = THEME.accent_success
    elseif is_active then
        bg_col = THEME.bg_tertiary
    end

    dl:AddRectFilled(p, Dependencies.imgui.ImVec2(p.x + w, p.y + h), Dependencies.imgui.ColorConvertFloat4ToU32(bg_col), D(10))
    dl:AddRect(p, Dependencies.imgui.ImVec2(p.x + w, p.y + h), Dependencies.imgui.ColorConvertFloat4ToU32(border_col), D(10), 15, D(1.5))

    local icon_sz = D(48)
    local icon_x = p.x + D(14)
    local icon_y = p.y + (h - icon_sz) / 2
    local icon_bg = is_added and THEME.accent_success or THEME.bg_tertiary
    local icon_text_col = is_added and THEME.text_on_accent or THEME.text_secondary
    dl:AddCircleFilled(Dependencies.imgui.ImVec2(icon_x + icon_sz/2, icon_y + icon_sz/2), icon_sz/2, Dependencies.imgui.ColorConvertFloat4ToU32(icon_bg))

    Dependencies.imgui.PushFont(UI.font_fa_large)
    local item_icon = is_added and Dependencies.fa('check') or (is_sell and Dependencies.fa('box') or Dependencies.fa('tag'))
    local isz = Dependencies.imgui.CalcTextSize(item_icon)
    dl:AddText(Dependencies.imgui.ImVec2(icon_x + (icon_sz - isz.x)/2, icon_y + (icon_sz - isz.y)/2), Dependencies.imgui.ColorConvertFloat4ToU32(icon_text_col), item_icon)
    Dependencies.imgui.PopFont()

    local plus_area_w = Touch(60)
    local plus_x = p.x + w - plus_area_w
    dl:AddLine(Dependencies.imgui.ImVec2(plus_x, p.y + D(10)), Dependencies.imgui.ImVec2(plus_x, p.y + h - D(10)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(1.2))

    Dependencies.imgui.PushFont(UI.font_fa)
    local plus_icon = is_added and Dependencies.fa('sliders') or Dependencies.fa('plus')
    local psz = Dependencies.imgui.CalcTextSize(plus_icon)
    local p_col = is_added and THEME.accent_success or (is_active and THEME.accent_primary or THEME.text_secondary)
    dl:AddText(Dependencies.imgui.ImVec2(plus_x + (plus_area_w - psz.x)/2, p.y + (h - psz.y)/2), Dependencies.imgui.ColorConvertFloat4ToU32(p_col), plus_icon)
    Dependencies.imgui.PopFont()

    local text_x = icon_x + icon_sz + D(14)
    Dependencies.imgui.PushFont(UI.font_main)
    local name_str = Dependencies.u8(item.name)
    local text_y = p.y + (h - Dependencies.imgui.GetFontSize()) / 2

    dl:PushClipRect(Dependencies.imgui.ImVec2(text_x, p.y), Dependencies.imgui.ImVec2(plus_x - D(12), p.y + h), true)
    if item.amount then
        dl:AddText(Dependencies.imgui.ImVec2(text_x, p.y + D(18)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), name_str)
        dl:AddText(Dependencies.imgui.ImVec2(text_x, p.y + D(46)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), Dependencies.u8("В наличии: " .. tostring(item.amount) .. " шт."))
    else
        dl:AddText(Dependencies.imgui.ImVec2(text_x, text_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), name_str)
    end
    dl:PopClipRect()
    Dependencies.imgui.PopFont()

    Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(10)))
end

function renderTargetCard(item, is_sell, index, target_table)
    local w = Dependencies.imgui.GetContentRegionAvail().x
    local h = D(100)
    local p = Dependencies.imgui.GetCursorScreenPos()
    local dl = Dependencies.imgui.GetWindowDrawList()

    Dependencies.imgui.SetCursorScreenPos(p)
    Dependencies.imgui.InvisibleButton("##tgt_"..tostring(is_sell).."_"..index, Dependencies.imgui.ImVec2(w, h))
    local is_active = Dependencies.imgui.IsItemActive()

    if Dependencies.imgui.IsItemHovered() and Dependencies.imgui.IsMouseReleased(0) and not touch_state.is_dragging then
        cfg_modal.active = true
        cfg_modal.item = item
        cfg_modal.index = index
        cfg_modal.is_sell = is_sell
        cfg_modal.target_table = target_table
        cfg_modal.auto_max = item.auto_max or false
        Dependencies.ffi.copy(cfg_modal.buf_price, tostring(item.price))
        Dependencies.ffi.copy(cfg_modal.buf_amount, tostring(item.amount or 1))
    end

    local bg_col = is_active and THEME.bg_tertiary or THEME.bg_secondary
    dl:AddRectFilled(p, Dependencies.imgui.ImVec2(p.x + w, p.y + h), Dependencies.imgui.ColorConvertFloat4ToU32(bg_col), D(10))
    dl:AddRect(p, Dependencies.imgui.ImVec2(p.x + w, p.y + h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(10), 15, D(1.5))

    local accent = is_sell and THEME.accent_success or THEME.accent_primary
    dl:AddRectFilled(p, Dependencies.imgui.ImVec2(p.x + D(6), p.y + h), Dependencies.imgui.ColorConvertFloat4ToU32(accent), D(10), 9)

    local gear_area_w = Touch(60)
    local gear_x = p.x + w - gear_area_w
    dl:AddLine(Dependencies.imgui.ImVec2(gear_x, p.y + D(10)), Dependencies.imgui.ImVec2(gear_x, p.y + h - D(10)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(1.2))

    Dependencies.imgui.PushFont(UI.font_fa_large)
    local gear_icon = Dependencies.fa('gear')
    local gsz = Dependencies.imgui.CalcTextSize(gear_icon)
    dl:AddText(Dependencies.imgui.ImVec2(gear_x + (gear_area_w - gsz.x)/2, p.y + (h - gsz.y)/2), Dependencies.imgui.ColorConvertFloat4ToU32(is_active and THEME.accent_primary or THEME.text_secondary), gear_icon)
    Dependencies.imgui.PopFont()

    local text_x = p.x + D(18)
    Dependencies.imgui.PushFont(UI.font_main)
    local name_str = Dependencies.u8(item.name)

    dl:PushClipRect(Dependencies.imgui.ImVec2(text_x, p.y), Dependencies.imgui.ImVec2(gear_x - D(12), p.y + h), true)
    dl:AddText(Dependencies.imgui.ImVec2(text_x, p.y + D(14)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), name_str)
    dl:PopClipRect()

    local money_width = drawMoney(dl, text_x, p.y + D(56), item.price, accent)
    local quantity_text = Dependencies.u8("| " .. tostring(math.floor(tonumber(item.amount) or 1)) .. " шт.")
    dl:AddText(Dependencies.imgui.ImVec2(text_x + money_width + D(6), p.y + D(56)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), quantity_text)
    Dependencies.imgui.PopFont()

    Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(10)))
end

function renderUndoSnackbar()
    if #UI.undo_stack == 0 then return end

    local now = os.clock()
    if now > UI.undo_timer then
        UI.undo_stack = {}
        return
    end

    local sw, sh = getScreenResolution()
    local last_deleted = UI.undo_stack[#UI.undo_stack]
    local name_short = last_deleted.item.name
    if #name_short > 20 then name_short = name_short:sub(1, 20) .. "..." end

    local text = Dependencies.u8"Удалено: " .. Dependencies.u8(name_short)
    local btn_text = Dependencies.u8"ВЕРНУТЬ"

    Dependencies.imgui.PushFont(UI.font_main)
    local t_sz = Dependencies.imgui.CalcTextSize(text)
    local b_sz = Dependencies.imgui.CalcTextSize(btn_text)
    Dependencies.imgui.PopFont()

    local box_w = t_sz.x + b_sz.x + D(64)
    local box_h = Touch(48)
    local box_x = (sw - box_w) / 2
    local box_y = D(24)

    local alpha = 1.0
    local time_left = UI.undo_timer - now
    if time_left < 0.5 then alpha = time_left * 2.0 end

    Dependencies.imgui.SetNextWindowPos(Dependencies.imgui.ImVec2(box_x, box_y), Dependencies.imgui.Cond.Always)
    Dependencies.imgui.SetNextWindowSize(Dependencies.imgui.ImVec2(box_w, box_h), Dependencies.imgui.Cond.Always)
    Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowRounding, D(10))
    Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.WindowPadding, Dependencies.imgui.ImVec2(0, 0))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.WindowBg, Dependencies.imgui.ImVec4(THEME.bg_secondary.x, THEME.bg_secondary.y, THEME.bg_secondary.z, 0.96 * alpha))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Border, Dependencies.imgui.ImVec4(THEME.accent_primary.x, THEME.accent_primary.y, THEME.accent_primary.z, 0.55 * alpha))
    Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowBorderSize, 2.0)

    if Dependencies.imgui.Begin("##UndoSnackbar", nil, Dependencies.imgui.WindowFlags.NoTitleBar + Dependencies.imgui.WindowFlags.NoResize + Dependencies.imgui.WindowFlags.NoMove + Dependencies.imgui.WindowFlags.NoSavedSettings) then
        local dl = Dependencies.imgui.GetWindowDrawList()

        Dependencies.imgui.PushFont(UI.font_main)
        dl:AddText(Dependencies.imgui.ImVec2(box_x + D(16), box_y + (box_h - t_sz.y)/2), Dependencies.imgui.ColorConvertFloat4ToU32(Dependencies.imgui.ImVec4(THEME.text_primary.x, THEME.text_primary.y, THEME.text_primary.z, alpha)), text)

        local btn_x = box_x + box_w - b_sz.x - D(16)

        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(btn_x - D(8), box_y))
        if Dependencies.imgui.InvisibleButton("##undo_btn", Dependencies.imgui.ImVec2(b_sz.x + D(16), box_h)) then
            local target_list = (last_deleted.list == "sell") and UI.config_sell or UI.config_buy
            local target_index = math.min(last_deleted.index, #target_list + 1)

            table.insert(target_list, target_index, last_deleted.item)
            table.remove(UI.undo_stack, #UI.undo_stack)

            if last_deleted.list == "sell" then saveJsonFile(UI.PATH_CFG_SELL, UI.config_sell) else saveJsonFile(UI.PATH_CFG_BUY, UI.config_buy) end
        end

        local btn_col = Dependencies.imgui.IsItemActive() and THEME.text_primary or THEME.accent_primary
        dl:AddText(Dependencies.imgui.ImVec2(btn_x, box_y + (box_h - b_sz.y)/2), Dependencies.imgui.ColorConvertFloat4ToU32(Dependencies.imgui.ImVec4(btn_col.x, btn_col.y, btn_col.z, alpha)), btn_text)
        Dependencies.imgui.PopFont()
    end
    Dependencies.imgui.End()
    Dependencies.imgui.PopStyleColor(2)
    Dependencies.imgui.PopStyleVar(3)
end

function DrawStyledButton(id, label, w, h, col, icon, dl, text_col, border_col)
    local p = Dependencies.imgui.GetCursorScreenPos()
    local clicked = false
    if Dependencies.imgui.InvisibleButton(id, Dependencies.imgui.ImVec2(w, h)) then clicked = true end
    local active = Dependencies.imgui.IsItemActive()
    local hovered = Dependencies.imgui.IsItemHovered()
    local mult = active and 0.86 or (hovered and 0.94 or 1.0)
    local bg = Dependencies.imgui.ImVec4(col.x * mult, col.y * mult, col.z * mult, col.w)
    dl:AddRectFilled(p, Dependencies.imgui.ImVec2(p.x + w, p.y + h), Dependencies.imgui.ColorConvertFloat4ToU32(bg), D(8))
    if border_col then
        dl:AddRect(p, Dependencies.imgui.ImVec2(p.x + w, p.y + h), Dependencies.imgui.ColorConvertFloat4ToU32(border_col), D(8), 15, D(1.3))
    end

    local resolved_txt_col = text_col or getContrastTextColor(col)
    local txt_u32 = Dependencies.imgui.ColorConvertFloat4ToU32(resolved_txt_col)

    Dependencies.imgui.PushFont(UI.font_fa)
    local i_sz = icon and Dependencies.imgui.CalcTextSize(icon) or Dependencies.imgui.ImVec2(0, 0)
    Dependencies.imgui.PopFont()
    Dependencies.imgui.PushFont(UI.font_main)
    local t_sz = (label and label ~= "") and Dependencies.imgui.CalcTextSize(label) or Dependencies.imgui.ImVec2(0, 0)
    Dependencies.imgui.PopFont()

    local c_w = t_sz.x
    if icon and label and label ~= "" then
        c_w = i_sz.x + D(8) + t_sz.x
    elseif icon then
        c_w = i_sz.x
    end
    local start_x = p.x + (w - c_w) / 2

    if icon then
        Dependencies.imgui.PushFont(UI.font_fa)
        dl:AddText(Dependencies.imgui.ImVec2(start_x, p.y + (h - i_sz.y)/2), txt_u32, icon)
        Dependencies.imgui.PopFont()
        start_x = start_x + i_sz.x + D(8)
    end
    if label and label ~= "" then
        Dependencies.imgui.PushFont(UI.font_main)
        dl:AddText(Dependencies.imgui.ImVec2(start_x, p.y + (h - t_sz.y)/2), txt_u32, label)
        Dependencies.imgui.PopFont()
    end

    return clicked
end

function renderDbRequiredModal()
    if not State.show_db_modal then return end
    local sw, sh = getScreenResolution()
    local m_w, m_h = math.min(sw - D(32), D(460)), math.min(sh - D(32), D(300))
    Dependencies.imgui.SetNextWindowPos(Dependencies.imgui.ImVec2(sw / 2, sh / 2), Dependencies.imgui.Cond.Always, Dependencies.imgui.ImVec2(0.5, 0.5))
    Dependencies.imgui.SetNextWindowSize(Dependencies.imgui.ImVec2(m_w, m_h), Dependencies.imgui.Cond.Always)

    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.WindowBg, Dependencies.imgui.ImVec4(THEME.bg_secondary.x, THEME.bg_secondary.y, THEME.bg_secondary.z, 0.99))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Border, THEME.accent_primary)
    Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowRounding, D(14))
    Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowBorderSize, 2.0)
    Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.WindowPadding, Dependencies.imgui.ImVec2(0, 0))

    local modal_flags = Dependencies.imgui.WindowFlags.NoTitleBar + Dependencies.imgui.WindowFlags.NoResize
        + Dependencies.imgui.WindowFlags.NoMove + Dependencies.imgui.WindowFlags.NoScrollbar
        + Dependencies.imgui.WindowFlags.NoScrollWithMouse
    if Dependencies.imgui.Begin("##DbRequiredModal", nil, modal_flags) then
        local p = Dependencies.imgui.GetCursorScreenPos()
        local dl = Dependencies.imgui.GetWindowDrawList()

        local icon_sz = D(56)
        local center_icon = Dependencies.imgui.ImVec2(p.x + m_w / 2, p.y + D(48))
        dl:AddCircleFilled(center_icon, icon_sz / 2, Dependencies.imgui.ColorConvertFloat4ToU32(THEME.badge_info_bg))

        Dependencies.imgui.PushFont(UI.font_fa_large)
        local icon = Dependencies.fa('cloud_arrow_down')
        local isz = Dependencies.imgui.CalcTextSize(icon)
        dl:AddText(Dependencies.imgui.ImVec2(center_icon.x - isz.x / 2, center_icon.y - isz.y / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_primary), icon)
        Dependencies.imgui.PopFont()

        Dependencies.imgui.PushFont(UI.font_main)
        local title = Dependencies.u8"Требуется база предметов"
        local t_sz = Dependencies.imgui.CalcTextSize(title)
        dl:AddText(Dependencies.imgui.ImVec2(p.x + (m_w - t_sz.x) / 2, p.y + D(92)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), title)

        local sub1 = Dependencies.u8"Для сканирования инвентаря нужна база"
        local s1_sz = Dependencies.imgui.CalcTextSize(sub1)
        dl:AddText(Dependencies.imgui.ImVec2(p.x + (m_w - s1_sz.x) / 2, p.y + D(124)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), sub1)

        local sub2 = Dependencies.u8"предметов сервера. Нажмите «Скачать»."
        local s2_sz = Dependencies.imgui.CalcTextSize(sub2)
        dl:AddText(Dependencies.imgui.ImVec2(p.x + (m_w - s2_sz.x) / 2, p.y + D(148)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), sub2)

        local btn_h = Touch(52)
        local btn_w = (m_w - D(48)) / 2
        local btn_y = p.y + m_h - btn_h - D(16)

        if State.is_downloading_db then
            local wait_txt = Dependencies.u8"Загрузка..."
            local wt_sz = Dependencies.imgui.CalcTextSize(wait_txt)
            dl:AddText(Dependencies.imgui.ImVec2(p.x + (m_w - wt_sz.x) / 2, btn_y + (btn_h - wt_sz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_hint), wait_txt)
        else
            Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(p.x + D(16), btn_y))
            if DrawStyledButton("##dl_db_confirm", Dependencies.u8"Скачать", btn_w, btn_h, THEME.accent_success, nil, dl) then
                api_CheckAndDownloadItemsDB(true)
            end

            Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(p.x + D(32) + btn_w, btn_y))
            if DrawStyledButton("##dl_db_cancel", Dependencies.u8"Отмена", btn_w, btn_h, THEME.bg_tertiary, nil, dl, THEME.text_primary, THEME.border) then
                State.show_db_modal = false
                State.pending_scan_after_db = false
            end
        end

        Dependencies.imgui.PopFont()
    end
    Dependencies.imgui.End()
    Dependencies.imgui.PopStyleColor(2)
    Dependencies.imgui.PopStyleVar(3)
end

function drawUpdateButton(id, label, icon, bx, by, bw, color, btn_h, dl)
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(bx, by))
    return DrawStyledButton(id, Dependencies.u8(label), bw, btn_h, color, icon, dl, getContrastTextColor(color), nil)
end

function drawCenteredText(text, y, color, position, width)
    for line in text:gmatch("[^\r\n]+") do
        local text_size = Dependencies.imgui.CalcTextSize(line)
        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(position.x + (width - text_size.x) / 2, y))
        Dependencies.imgui.TextColored(color, line)
        y = y + Dependencies.imgui.GetFontSize() + D(4)
    end
    return y
end

function drawModalButton(id, label, icon, button_x, button_y, button_w, color, button_h, dl)
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(button_x, button_y))
    return DrawStyledButton(id, Dependencies.u8(label), button_w, button_h, color, icon, dl, getContrastTextColor(color), nil)
end

function drawScrollZone(id, x, y, w, h, io, dl)
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(x, y))
    Dependencies.imgui.InvisibleButton(id, Dependencies.imgui.ImVec2(w, h))
    local active = Dependencies.imgui.IsItemActive()
    local bg = active and THEME.badge_info_bg or THEME.bg_secondary
    dl:AddRectFilled(Dependencies.imgui.ImVec2(x, y), Dependencies.imgui.ImVec2(x + w, y + h), Dependencies.imgui.ColorConvertFloat4ToU32(bg), D(8))
    dl:AddRect(Dependencies.imgui.ImVec2(x, y), Dependencies.imgui.ImVec2(x + w, y + h), Dependencies.imgui.ColorConvertFloat4ToU32(active and THEME.accent_primary or THEME.border), D(8), 15, D(1.5))
    Dependencies.imgui.PushFont(UI.font_fa_large)
    local icon = Dependencies.fa('arrows_up_down')
    local icon_size = Dependencies.imgui.CalcTextSize(icon)
    dl:AddText(Dependencies.imgui.ImVec2(x + (w - icon_size.x) / 2, y + (h - icon_size.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(active and THEME.accent_primary or THEME.text_secondary), icon)
    Dependencies.imgui.PopFont()
    return active and io.MouseDelta.y * 1.5 or 0
end

function CenterText(text, color, max_w)
    local text_size = Dependencies.imgui.CalcTextSize(text)
    Dependencies.imgui.SetCursorPosX((max_w - text_size.x) / 2)
    Dependencies.imgui.TextColored(color, text)
end

UI.presets330 = {
    selections = {},
    status = {},
    errors = {},
    editing = {},
    search_buf = Dependencies.ffi.new('char[128]'),
    namebuf = Dependencies.ffi.new('char[128]'),
    modal = { active = false, mode = nil, kind = nil, id = nil, name = "" }
}

function UI.presets330.clone(value)
    local ok, encoded=pcall(Dependencies.cjson.encode,value)
    if not ok or type(encoded)~='string' or #encoded>8388608 then return nil end
    local decoded_ok, result=pcall(Dependencies.cjson.decode,encoded)
    if decoded_ok then return result end
end

function UI.presets330.validItems(items)
    if type(items)~='table' or #items>10000 then return false end
    local count=0
    for k,v in pairs(items) do
        if type(k)~='number' or k%1~=0 or k<1 or k>#items or type(v)~='table' then return false end
        count=count+1
    end
    return count==#items
end

function UI.presets330.validName(name)
    if type(name)~='string' then return nil end
    name=name:match('^%s*(.-)%s*$')
    if #name==0 or #name>96 or name:find('[%c]') or name:find('##',1,true) then return nil end
    return name
end

function UI.presets330.load()
    local p=UI.presets330
    if p.data then return true end
    if p.load_attempted then return false end
    p.load_attempted=true
    local path=UI.ROOT_DIR..'config_profiles330.json'
    local f, _, errno=io.open(path,'rb')
    if not f then
        if errno==2 then p.data={version=1,next_id=1,sell={},buy={}}; return true end
        return false
    end
    local raw=f:read(8388609); f:close()
    if not raw or #raw>8388608 then return false end
    local ok,d=pcall(Dependencies.cjson.decode,raw)
    if not ok or type(d)~='table' or d.version~=1 or type(d.next_id)~='number'
        or d.next_id%1~=0 or d.next_id<1 or d.next_id>2147483647 then return false end
    local seen={}
    for _,kind in ipairs({'sell','buy'}) do
        if not p.validItems(d[kind]) or #d[kind]>200 then return false end
        for _,r in ipairs(d[kind]) do
            if type(r.name)=='string' then r.name=ensureUTF8(r.name) end
            if type(r.id)~='number' or r.id%1~=0 or r.id<1 or r.id>=d.next_id or seen[r.id]
                or not p.validName(r.name) or p.validName(r.name)~=r.name or not p.validItems(r.items) then return false end
            seen[r.id]=true
        end
    end
    p.data=d
    return true
end

function UI.presets330.write(path,data)
    local ok,raw=pcall(Dependencies.cjson.encode,data)
    if not ok or type(raw)~='string' or #raw>8388608 then return false end
    if not doesDirectoryExist(UI.ROOT_DIR) then pcall(Dependencies.lfs.mkdir,UI.ROOT_DIR) end
    local tmp=path..'.presets330.tmp'
    local f=io.open(tmp,'wb')
    if not f then return false end
    local wrote=f:write(raw)
    local closed=f:close()
    if not wrote or not closed then os.remove(tmp); return false end
    if not os.rename(tmp,path) then os.remove(tmp); return false end
    return true
end

function UI.presets330.find(data,kind,id)
    if kind~='sell' and kind~='buy' then return nil end
    for i,r in ipairs(data[kind]) do if r.id==id then return r,i end end
end

function UI.presets330.current(kind)
    if kind=='sell' then return UI.config_sell end
    if kind=='buy' then return UI.config_buy end
end

function UI.presets330.busy()
    return State.selling.active or State.buying.active or State.inventory_scan.active
        or State.cef_preview_active or State.cef_scan_active or State.shop_copy.active
end

function UI.presets330.change(kind,action,id,name,items)
    local p=UI.presets330
    if p.busy() or not p.load() or (kind~='sell' and kind~='buy') then return false end
    local d=p.clone(p.data)
    if not d then return false end
    local r,i=p.find(d,kind,id)
    if action=='create' then
        name=p.validName(name)
        if not name or #d[kind]>=200 or d.next_id>=2147483647 or not p.validItems(items) then return false end
        for _,row in ipairs(d[kind]) do if row.name==name then return false end end
        local copy=p.clone(items)
        if not copy then return false end
        id=d.next_id
        d.next_id=id+1
        table.insert(d[kind],{id=id,name=name,items=copy})
    elseif action=='rename' and r then
        name=p.validName(name)
        if not name then return false end
        for _,row in ipairs(d[kind]) do if row.name==name and row.id~=id then return false end end
        r.name=name
    elseif action=='save' and r then
        if not p.validItems(items) then return false end
        r.items=p.clone(items)
        if not r.items then return false end
    elseif action=='delete' and r then
        table.remove(d[kind],i)
    else return false end
    if not p.write(UI.ROOT_DIR..'config_profiles330.json',d) then return false end
    p.data=d
    if action=='delete' then
        p.selections[kind]=nil
        if p.editing[kind] and p.editing[kind].id==id then p.editing[kind]=nil end
    else p.selections[kind]=id end
    return true,id
end

function UI.presets330.apply(kind,id)
    local p=UI.presets330
    if p.busy() or not p.load() then return false end
    local r=p.find(p.data,kind,id)
    if not r then return false end
    local copy=p.clone(r.items)
    if not copy then return false end
    local path=kind=='sell' and UI.PATH_CFG_SELL or UI.PATH_CFG_BUY
    if not p.write(path,copy) then return false end
    if kind=='sell' then UI.config_sell=copy else UI.config_buy=copy end
    p.editing[kind]={id=id,items=copy}
    UI.undo_stack={}
    UI.undo_timer=0
    ui_cache_sell.query=nil; ui_cache_sell.index=nil
    ui_cache_buy.query=nil; ui_cache_buy.index=nil
    return true
end

function UI.presets330.importBuy(name,items)
    local p=UI.presets330
    name=p.validName(name)
    if not name or not p.load() or not p.validItems(items) or #items==0 then return false end
    local rows={}
    for _,item in ipairs(items) do
        local id=sale314Integer(item.model_id,1,2147483647)
        local amount=sale314Integer(item.amount,0,2147483647)
        local price=sale314Integer(item.price,1,2147483647)
        local canonical=id and sale314Name(id)
        if not canonical or type(item.name)~='string' or cleanTextColors(canonical)~=cleanTextColors(item.name)
            or not amount or not price then return false end
        rows[#rows+1]={model_id=id,name=cleanTextColors(canonical),price=price,amount=amount}
    end
    local base=name
    local idx=2
    while true do
        local exists=false
        for _,r in ipairs(p.data.buy) do if r.name==name then exists=true; break end end
        if not exists then break end
        name=base..' ('..idx..')'
        if not p.validName(name) or idx>201 then return false end
        idx=idx+1
    end
    return p.change('buy','create',nil,name,rows)
end

function UI.presets330.isEditing(kind,id)
    local p=UI.presets330
    local e=p.editing[kind]
    return e~=nil and e.id==id and e.items==p.current(kind)
end

function UI.presets330.defaultName(kind)
    local p=UI.presets330
    local prefix=Dependencies.u8(kind=='sell' and 'Продажа ' or 'Скупка ')
    for i=1,201 do
        local name=prefix..i
        local used=false
        for _,r in ipairs(p.data[kind]) do if r.name==name then used=true; break end end
        if not used then return name end
    end
    return ''
end

function UI.presets330.setName(name)
    local p=UI.presets330
    Dependencies.ffi.fill(p.namebuf,128)
    Dependencies.ffi.copy(p.namebuf,name,math.min(#name,127))
end

function UI.presets330.calcTotal(items)
    local total = 0
    if type(items) ~= 'table' then return 0 end
    for _, it in ipairs(items) do
        local price = tonumber(it.price) or 0
        local amt = tonumber(it.amount) or 1
        if amt < 1 then amt = 1 end
        total = total + (price * amt)
    end
    return math.floor(total)
end

function UI.presets330.openModal(mode, kind, id, initial_name)
    local p = UI.presets330
    p.modal = { active = true, mode = mode, kind = kind, id = id, name = initial_name or "" }
    if mode == "create" then
        p.setName(p.defaultName(kind))
    elseif mode == "rename" then
        p.setName(initial_name or "")
    end
end

function UI.presets330.duplicate(kind, row)
    local p = UI.presets330
    if not row or not p.load() then return false end
    local base = row.name .. Dependencies.u8(" (Копия)")
    local name = base
    local idx = 2
    while true do
        local exists = false
        for _, r in ipairs(p.data[kind]) do
            if r.name == name then exists = true break end
        end
        if not exists then break end
        name = row.name .. Dependencies.u8(" (Копия " .. idx .. ")")
        idx = idx + 1
        if idx > 200 then return false end
    end
    return p.change(kind, "create", nil, name, row.items)
end

function UI.presets330.clearWorking(kind)
    local p = UI.presets330
    if p.busy() then return false end
    if kind == "sell" then
        UI.config_sell = {}
        saveJsonFile(UI.PATH_CFG_SELL, UI.config_sell)
        ui_cache_sell.query = nil
        ui_cache_sell.index = nil
    else
        UI.config_buy = {}
        saveJsonFile(UI.PATH_CFG_BUY, UI.config_buy)
        ui_cache_buy.query = nil
        ui_cache_buy.index = nil
    end
    p.editing[kind] = nil
    UI.undo_stack = {}
    return true
end

function UI.presets330.renderModal(win_pos, win_w, win_h, dl)
    local p = UI.presets330
    local m = p.modal
    if not m or not m.active then return end
    local im = Dependencies.imgui
    local u = Dependencies.u8
    local kind = m.kind or "buy"
    local accent = kind == "sell" and THEME.accent_success or THEME.accent_primary

    dl:AddRectFilled(win_pos, im.ImVec2(win_pos.x + win_w, win_pos.y + win_h), im.ColorConvertFloat4ToU32(im.ImVec4(0.05, 0.07, 0.10, 0.65)), D(14))

    local m_w = math.min(win_w * 0.92, D(520))
    local m_h = (m.mode == "create" or m.mode == "rename") and D(320) or D(250)
    local m_x = win_pos.x + (win_w - m_w) / 2
    local m_y = win_pos.y + (win_h - m_h) / 2

    dl:AddRectFilled(im.ImVec2(m_x, m_y), im.ImVec2(m_x + m_w, m_y + m_h), im.ColorConvertFloat4ToU32(THEME.bg_secondary), D(14))
    dl:AddRect(im.ImVec2(m_x, m_y), im.ImVec2(m_x + m_w, m_y + m_h), im.ColorConvertFloat4ToU32(m.mode == "delete" or m.mode == "clear_work" and THEME.accent_danger or accent), D(14), 15, D(1.8))

    local cur_y = m_y + D(18)
    local hdr_icon = (m.mode == "delete" or m.mode == "clear_work") and Dependencies.fa('triangle_exclamation') or Dependencies.fa('sliders')
    local hdr_col = (m.mode == "delete" or m.mode == "clear_work") and THEME.accent_danger or accent
    im.PushFont(UI.font_fa_large)
    dl:AddText(im.ImVec2(m_x + D(22), cur_y), im.ColorConvertFloat4ToU32(hdr_col), hdr_icon)
    im.PopFont()

    im.PushFont(UI.font_main)
    local title_str = m.mode == "create" and "Новый конфиг"
        or (m.mode == "rename" and "Переименование"
        or (m.mode == "delete" and "Удаление конфига" or "Очистка рабочего списка"))
    dl:AddText(im.ImVec2(m_x + D(62), cur_y + D(4)), im.ColorConvertFloat4ToU32(THEME.text_primary), u(title_str))
    cur_y = cur_y + D(42)
    dl:AddLine(im.ImVec2(m_x, cur_y), im.ImVec2(m_x + m_w, cur_y), im.ColorConvertFloat4ToU32(THEME.border), D(1.2))

    local pad_x = m_x + D(22)
    local inner_w = m_w - D(44)
    local btn_h = Touch(48)

    if m.mode == "create" or m.mode == "rename" then
        cur_y = cur_y + D(16)
        dl:AddText(im.ImVec2(pad_x, cur_y), im.ColorConvertFloat4ToU32(THEME.text_secondary), u("Название профиля:"))
        cur_y = cur_y + D(28)
        im.SetCursorScreenPos(im.ImVec2(pad_x, cur_y))
        im.SetNextItemWidth(inner_w)
        im.PushStyleColor(im.Col.FrameBg, THEME.bg_tertiary)
        im.PushStyleColor(im.Col.Text, THEME.text_primary)
        im.PushStyleVarVec2(im.StyleVar.FramePadding, im.ImVec2(D(14), D(13)))
        im.PushStyleVarFloat(im.StyleVar.FrameRounding, D(8))
        im.InputTextWithHint("##preset333_modal_name", u("Введите название..."), p.namebuf, 128)
        im.PopStyleVar(2)
        im.PopStyleColor(2)

        local input_name = Dependencies.ffi.string(p.namebuf)
        local btn_y1 = m_y + m_h - btn_h * 2 - D(28)
        local btn_y2 = m_y + m_h - btn_h - D(18)

        if m.mode == "create" then
            im.SetCursorScreenPos(im.ImVec2(pad_x, btn_y1))
            if DrawStyledButton("##pm_create_cur", u("Из текущего списка (" .. #p.current(kind) .. ")"), inner_w, btn_h, accent, Dependencies.fa('check'), dl) then
                local ok = p.change(kind, "create", nil, input_name, p.current(kind))
                p.status[kind] = ok and "Конфиг создан." or "Некорректное или занятое название."
                p.errors[kind] = not ok
                if ok then m.active = false end
            end
            local half_w = (inner_w - D(10)) / 2
            im.SetCursorScreenPos(im.ImVec2(pad_x, btn_y2))
            if DrawStyledButton("##pm_create_empty", u("Пустой"), half_w, btn_h, THEME.bg_tertiary, Dependencies.fa('plus'), dl, THEME.text_primary, THEME.border) then
                local ok = p.change(kind, "create", nil, input_name, {})
                p.status[kind] = ok and "Пустой конфиг создан." or "Некорректное или занятое название."
                p.errors[kind] = not ok
                if ok then m.active = false end
            end
            im.SetCursorScreenPos(im.ImVec2(pad_x + half_w + D(10), btn_y2))
            if DrawStyledButton("##pm_cancel_1", u("Отмена"), half_w, btn_h, THEME.bg_card_alt, Dependencies.fa('xmark'), dl, THEME.text_secondary, THEME.border) then
                m.active = false
            end
        else
            im.SetCursorScreenPos(im.ImVec2(pad_x, btn_y1))
            if DrawStyledButton("##pm_rename_ok", u("Сохранить название"), inner_w, btn_h, accent, Dependencies.fa('check'), dl) then
                local ok = p.change(kind, "rename", m.id, input_name)
                p.status[kind] = ok and "Конфиг переименован." or "Некорректное или занятое название."
                p.errors[kind] = not ok
                if ok then m.active = false end
            end
            im.SetCursorScreenPos(im.ImVec2(pad_x, btn_y2))
            if DrawStyledButton("##pm_cancel_2", u("Отмена"), inner_w, btn_h, THEME.bg_card_alt, Dependencies.fa('xmark'), dl, THEME.text_secondary, THEME.border) then
                m.active = false
            end
        end
    else
        cur_y = cur_y + D(24)
        local msg = m.mode == "delete"
            and (u("Удалить сохранённый конфиг ") .. tostring(m.name or "") .. u("?\nТекущий рабочий список останется без изменений."))
            or u("Очистить текущий рабочий список (" .. tostring(#p.current(kind)) .. " поз.)?\nСохранённые профили не пострадают.")
        im.SetCursorScreenPos(im.ImVec2(pad_x, cur_y))
        im.PushTextWrapPos(pad_x + inner_w)
        im.TextColored(THEME.text_primary, msg)
        im.PopTextWrapPos()

        local half_w = (inner_w - D(10)) / 2
        local btn_y = m_y + m_h - btn_h - D(18)
        im.SetCursorScreenPos(im.ImVec2(pad_x, btn_y))
        if DrawStyledButton("##pm_confirm_act", u(m.mode == "delete" and "Удалить" or "Очистить"), half_w, btn_h, THEME.accent_danger, Dependencies.fa('trash'), dl) then
            local ok = m.mode == "delete" and p.change(kind, "delete", m.id) or p.clearWorking(kind)
            p.status[kind] = ok and (m.mode == "delete" and "Конфиг удалён." or "Рабочий список очищен.") or "Сначала завершите активную операцию."
            p.errors[kind] = not ok
            m.active = false
        end
        im.SetCursorScreenPos(im.ImVec2(pad_x + half_w + D(10), btn_y))
        if DrawStyledButton("##pm_cancel_3", u("Отмена"), half_w, btn_h, THEME.bg_tertiary, Dependencies.fa('xmark'), dl, THEME.text_primary, THEME.border) then
            m.active = false
        end
    end

    im.PopFont()
end

function UI.presets330.render(kind)
    local p = UI.presets330
    local im = Dependencies.imgui
    local u = Dependencies.u8
    local dl = im.GetWindowDrawList()
    local accent = kind == 'sell' and THEME.accent_success or THEME.accent_primary
    im.PushFont(UI.font_main)

    if not p.load() then
        im.TextColored(THEME.accent_danger, u("Ошибка чтения конфигов. Файл не изменён."))
        im.PopFont()
        return
    end

    local avail_w = im.GetContentRegionAvail().x
    local compact = avail_w < D(480)
    local cur_items = p.current(kind) or {}
    local cur_sum = p.calcTotal(cur_items)

    local active_row = nil
    for _, r in ipairs(p.data[kind]) do
        if p.isEditing(kind, r.id) then
            active_row = r
            break
        end
    end

    local top_pos = im.GetCursorScreenPos()
    local top_h = D(116)
    dl:AddRectFilled(top_pos, im.ImVec2(top_pos.x + avail_w, top_pos.y + top_h), im.ColorConvertFloat4ToU32(THEME.bg_card_alt), D(10))
    dl:AddRect(top_pos, im.ImVec2(top_pos.x + avail_w, top_pos.y + top_h), im.ColorConvertFloat4ToU32(accent), D(10), 15, D(1.6))

    local pad = D(14)
    local inner_x = top_pos.x + pad
    local inner_w = avail_w - pad * 2
    local sum_w = measureMoney(cur_sum)
    drawMoney(dl, top_pos.x + avail_w - pad - sum_w, top_pos.y + D(14), cur_sum, accent)

    local work_title = active_row and (u("Активный: ") .. active_row.name) or u("Текущий рабочий список")
    dl:PushClipRect(im.ImVec2(inner_x, top_pos.y + D(10)), im.ImVec2(top_pos.x + avail_w - pad - sum_w - D(10), top_pos.y + D(44)), true)
    dl:AddText(im.ImVec2(inner_x, top_pos.y + D(14)), im.ColorConvertFloat4ToU32(THEME.text_primary), work_title)
    dl:PopClipRect()

    dl:AddText(im.ImVec2(inner_x, top_pos.y + D(38)), im.ColorConvertFloat4ToU32(THEME.text_secondary), u("Позиций в списке: " .. tostring(#cur_items)))

    local wb_y = top_pos.y + D(66)
    local wb_h = D(38)
    local wb_gap = D(8)
    local wb_w1 = math.floor(inner_w * 0.40)
    local wb_w2 = math.floor(inner_w * 0.34)
    local wb_w3 = inner_w - wb_w1 - wb_w2 - wb_gap * 2

    im.SetCursorScreenPos(im.ImVec2(inner_x, wb_y))
    if active_row then
        if DrawStyledButton("##work_save_" .. kind, u("Сохранить"), wb_w1, wb_h, accent, Dependencies.fa('check'), dl) and not touch_state.is_dragging then
            local ok = p.change(kind, "save", active_row.id, nil, cur_items)
            p.status[kind] = ok and "Профиль обновлён." or "Сначала завершите операцию."
            p.errors[kind] = not ok
        end
    else
        if DrawStyledButton("##work_save_as_" .. kind, u(compact and "В профиль" or "Сохранить как"), wb_w1, wb_h, accent, Dependencies.fa('plus'), dl) and not touch_state.is_dragging then
            p.openModal("create", kind)
        end
    end

    im.SetCursorScreenPos(im.ImVec2(inner_x + wb_w1 + wb_gap, wb_y))
    if DrawStyledButton("##work_items_" .. kind, u("Товары"), wb_w2, wb_h, THEME.bg_secondary, Dependencies.fa('list_check'), dl, THEME.text_primary, THEME.border) and not touch_state.is_dragging then
        UI.active_sub_tab = 2
    end

    im.SetCursorScreenPos(im.ImVec2(inner_x + wb_w1 + wb_w2 + wb_gap * 2, wb_y))
    if DrawStyledButton("##work_clear_" .. kind, u("Очист."), wb_w3, wb_h, THEME.badge_sell_bg, Dependencies.fa('trash'), dl, THEME.accent_danger, THEME.accent_danger) and not touch_state.is_dragging then
        if #cur_items > 0 then
            p.openModal("clear_work", kind)
        end
    end

    im.SetCursorScreenPos(im.ImVec2(top_pos.x, top_pos.y + top_h + D(10)))

    if p.status[kind] then
        local st_pos = im.GetCursorScreenPos()
        local st_h = D(34)
        local st_col = p.errors[kind] and THEME.accent_danger or accent
        local st_bg = p.errors[kind] and THEME.badge_sell_bg or (kind == 'sell' and THEME.badge_buy_bg or THEME.badge_info_bg)
        dl:AddRectFilled(st_pos, im.ImVec2(st_pos.x + avail_w, st_pos.y + st_h), im.ColorConvertFloat4ToU32(st_bg), D(8))
        dl:AddText(im.ImVec2(st_pos.x + D(12), st_pos.y + (st_h - im.GetFontSize()) / 2), im.ColorConvertFloat4ToU32(st_col), u(p.status[kind]))
        im.Dummy(im.ImVec2(avail_w, st_h + D(8)))
    end

    local query = to_lower(Dependencies.u8:decode(Dependencies.ffi.string(p.search_buf)))
    local list = {}
    for _, r in ipairs(p.data[kind]) do
        if query == "" or to_lower(Dependencies.u8:decode(r.name)):find(query, 1, true) then
            list[#list + 1] = r
        end
    end

    if #list == 0 then
        im.Dummy(im.ImVec2(0, D(30)))
        CenterText(u(#p.data[kind] == 0 and "Нет сохранённых конфигов. Нажмите «Создать» или «Копировать»." or "Конфиги по запросу не найдены."), THEME.text_secondary, avail_w)
        im.PopFont()
        return
    end

    local card_h = D(124)
    local gap = D(10)
    for _, r in ipairs(list) do
        local cp = im.GetCursorScreenPos()
        local is_edit = p.isEditing(kind, r.id)
        local r_sum = p.calcTotal(r.items)
        local r_bg = is_edit and THEME.bg_tertiary or THEME.bg_secondary
        local r_bd = is_edit and accent or THEME.border

        dl:AddRectFilled(cp, im.ImVec2(cp.x + avail_w, cp.y + card_h), im.ColorConvertFloat4ToU32(r_bg), D(10))
        dl:AddRect(cp, im.ImVec2(cp.x + avail_w, cp.y + card_h), im.ColorConvertFloat4ToU32(r_bd), D(10), 15, is_edit and D(1.6) or D(1.1))
        dl:AddRectFilled(cp, im.ImVec2(cp.x + D(6), cp.y + card_h), im.ColorConvertFloat4ToU32(is_edit and accent or THEME.text_hint), D(10), 9)

        local cx = cp.x + D(18)
        local cw = avail_w - D(18) - pad
        local badge_w = 0
        if is_edit then
            local b_txt = u("АКТИВЕН")
            local b_sz = im.CalcTextSize(b_txt)
            badge_w = b_sz.x + D(16)
            local bx = cp.x + avail_w - pad - badge_w
            local by = cp.y + D(12)
            local b_bg = kind == 'sell' and THEME.badge_buy_bg or THEME.badge_info_bg
            dl:AddRectFilled(im.ImVec2(bx, by), im.ImVec2(bx + badge_w, by + D(24)), im.ColorConvertFloat4ToU32(b_bg), D(6))
            dl:AddText(im.ImVec2(bx + D(8), by + (D(24) - b_sz.y) / 2), im.ColorConvertFloat4ToU32(accent), b_txt)
        end

        dl:PushClipRect(im.ImVec2(cx, cp.y + D(10)), im.ImVec2(cp.x + avail_w - pad - (is_edit and (badge_w + D(8)) or 0), cp.y + D(40)), true)
        dl:AddText(im.ImVec2(cx, cp.y + D(13)), im.ColorConvertFloat4ToU32(THEME.text_primary), r.name)
        dl:PopClipRect()

        local meta_txt = tostring(#r.items) .. u(" поз.  •  ")
        local meta_w = im.CalcTextSize(meta_txt).x
        dl:AddText(im.ImVec2(cx, cp.y + D(42)), im.ColorConvertFloat4ToU32(THEME.text_secondary), meta_txt)
        drawMoney(dl, cx + meta_w, cp.y + D(42), r_sum, is_edit and accent or THEME.text_primary)

        local by = cp.y + D(74)
        local bh = D(38)
        local bgap = D(6)
        local w_load = math.floor(cw * 0.28)
        local w_save = math.floor(cw * 0.24)
        local w_dup = math.floor(cw * 0.16)
        local w_ren = math.floor(cw * 0.16)
        local w_del = cw - w_load - w_save - w_dup - w_ren - bgap * 4

        im.SetCursorScreenPos(im.ImVec2(cx, by))
        local load_lbl = is_edit and u("Открыть") or u(compact and "Загр." or "Загрузить")
        if DrawStyledButton("##pc_load_" .. r.id, load_lbl, w_load, bh, is_edit and accent or THEME.bg_card_alt, nil, dl, is_edit and THEME.text_on_accent or THEME.text_primary, is_edit and nil or THEME.border) and not touch_state.is_dragging then
            if is_edit then
                UI.active_sub_tab = 2
            else
                local ok = p.apply(kind, r.id)
                p.status[kind] = ok and "Конфиг загружен." or "Сначала завершите операцию."
                p.errors[kind] = not ok
                if ok then UI.active_sub_tab = 2 end
            end
        end

        im.SetCursorScreenPos(im.ImVec2(cx + w_load + bgap, by))
        if DrawStyledButton("##pc_save_" .. r.id, u("Сохр."), w_save, bh, THEME.bg_card_alt, nil, dl, THEME.text_primary, THEME.border) and not touch_state.is_dragging then
            local ok = p.change(kind, "save", r.id, nil, cur_items)
            p.status[kind] = ok and "Список сохранён в профиль." or "Сначала завершите операцию."
            p.errors[kind] = not ok
        end

        im.SetCursorScreenPos(im.ImVec2(cx + w_load + w_save + bgap * 2, by))
        if DrawStyledButton("##pc_dup_" .. r.id, "", w_dup, bh, THEME.bg_card_alt, Dependencies.fa('copy'), dl, THEME.text_secondary, THEME.border) and not touch_state.is_dragging then
            local ok = p.duplicate(kind, r)
            p.status[kind] = ok and "Профиль продублирован." or "Не удалось продублировать."
            p.errors[kind] = not ok
        end

        im.SetCursorScreenPos(im.ImVec2(cx + w_load + w_save + w_dup + bgap * 3, by))
        if DrawStyledButton("##pc_ren_" .. r.id, "", w_ren, bh, THEME.bg_card_alt, Dependencies.fa('pen'), dl, THEME.text_secondary, THEME.border) and not touch_state.is_dragging then
            p.openModal("rename", kind, r.id, r.name)
        end

        im.SetCursorScreenPos(im.ImVec2(cx + w_load + w_save + w_dup + w_ren + bgap * 4, by))
        if DrawStyledButton("##pc_del_" .. r.id, "", w_del, bh, THEME.badge_sell_bg, Dependencies.fa('trash'), dl, THEME.accent_danger, THEME.accent_danger) and not touch_state.is_dragging then
            p.openModal("delete", kind, r.id, r.name)
        end

        im.SetCursorScreenPos(im.ImVec2(cp.x, cp.y + card_h + gap))
    end

    im.Dummy(im.ImVec2(avail_w, D(8)))
    im.PopFont()
end

function UI.presets330.renderEditBar(kind)
    local p = UI.presets330
    local e = p.editing[kind]
    if not e or not p.data or not p.isEditing(kind, e.id) then return end
    local row = p.find(p.data, kind, e.id)
    if not row then return end
    local im = Dependencies.imgui
    local u = Dependencies.u8
    local accent = kind == 'sell' and THEME.accent_success or THEME.accent_primary
    local dl = im.GetWindowDrawList()
    local w = im.GetContentRegionAvail().x
    local h = Touch(46)
    local pos = im.GetCursorScreenPos()
    local btn_w = D(132)

    dl:AddRectFilled(pos, im.ImVec2(pos.x + w, pos.y + h), im.ColorConvertFloat4ToU32(THEME.bg_card_alt), D(8))
    dl:AddRect(pos, im.ImVec2(pos.x + w, pos.y + h), im.ColorConvertFloat4ToU32(accent), D(8), 15, D(1.3))

    im.PushFont(UI.font_main)
    dl:PushClipRect(im.ImVec2(pos.x + D(12), pos.y), im.ImVec2(pos.x + w - btn_w - D(16), pos.y + h), true)
    dl:AddText(im.ImVec2(pos.x + D(12), pos.y + (h - im.GetFontSize()) / 2), im.ColorConvertFloat4ToU32(THEME.text_primary), u("Профиль: ") .. row.name)
    dl:PopClipRect()

    im.SetCursorScreenPos(im.ImVec2(pos.x + w - btn_w - D(6), pos.y + D(4)))
    if DrawStyledButton("##preset333_editbar_" .. kind, u("Сохранить"), btn_w, h - D(8), accent, Dependencies.fa('check'), dl) then
        local ok = p.change(kind, 'save', row.id, nil, p.current(kind))
        p.status[kind] = ok and 'Конфиг сохранён.' or 'Не удалось сохранить конфиг.'
        p.errors[kind] = not ok
    end
    im.SetCursorScreenPos(im.ImVec2(pos.x, pos.y + h + D(8)))
    im.PopFont()
end

function drawInventorySegmentButton(id, label, icon, is_left, list_x, segment_y, half_w, segment_h, dl)
    local button_x = is_left and list_x or (list_x + half_w)
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(button_x, segment_y))
    if Dependencies.imgui.InvisibleButton("##seg_" .. id, Dependencies.imgui.ImVec2(half_w, segment_h)) then UI.active_sub_tab = id end
    local selected = UI.active_sub_tab == id
    local accent = UI.active_tab == 1 and THEME.accent_success or THEME.accent_primary
    if selected then
        dl:AddRectFilled(Dependencies.imgui.ImVec2(button_x + D(4), segment_y + D(4)), Dependencies.imgui.ImVec2(button_x + half_w - D(4), segment_y + segment_h - D(4)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(8))
        dl:AddRect(Dependencies.imgui.ImVec2(button_x + D(4), segment_y + D(4)), Dependencies.imgui.ImVec2(button_x + half_w - D(4), segment_y + segment_h - D(4)), Dependencies.imgui.ColorConvertFloat4ToU32(accent), D(8), 15, D(1.5))
    end
    Dependencies.imgui.PushFont(UI.font_fa)
    local icon_size = Dependencies.imgui.CalcTextSize(icon)
    Dependencies.imgui.PopFont()
    Dependencies.imgui.PushFont(UI.font_main)
    local text_size = Dependencies.imgui.CalcTextSize(Dependencies.u8(label))
    Dependencies.imgui.PopFont()
    local show_icon = (icon_size.x + D(8) + text_size.x + D(12)) <= half_w
    local content_w = show_icon and (icon_size.x + D(8) + text_size.x) or text_size.x
    local content_x = button_x + (half_w - content_w) / 2
    local color = selected and accent or THEME.text_secondary
    if show_icon then
        Dependencies.imgui.PushFont(UI.font_fa)
        dl:AddText(Dependencies.imgui.ImVec2(content_x, segment_y + (segment_h - icon_size.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(color), icon)
        Dependencies.imgui.PopFont()
        content_x = content_x + icon_size.x + D(8)
    end
    Dependencies.imgui.PushFont(UI.font_main)
    dl:PushClipRect(Dependencies.imgui.ImVec2(button_x + D(6), segment_y), Dependencies.imgui.ImVec2(button_x + half_w - D(6), segment_y + segment_h), true)
    dl:AddText(Dependencies.imgui.ImVec2(content_x, segment_y + (segment_h - text_size.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(selected and THEME.text_primary or THEME.text_secondary), Dependencies.u8(label))
    dl:PopClipRect()
    Dependencies.imgui.PopFont()
end

function drawLogStatCard(x, y, label, value, color, card_w, card_h, dl)
    dl:AddRectFilled(Dependencies.imgui.ImVec2(x, y), Dependencies.imgui.ImVec2(x + card_w, y + card_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(10))
    dl:AddRect(Dependencies.imgui.ImVec2(x, y), Dependencies.imgui.ImVec2(x + card_w, y + card_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(10), 15, D(1.5))
    dl:AddRectFilled(Dependencies.imgui.ImVec2(x, y), Dependencies.imgui.ImVec2(x + D(5), y + card_h), Dependencies.imgui.ColorConvertFloat4ToU32(color), D(10), 9)
    dl:AddText(Dependencies.imgui.ImVec2(x + D(16), y + D(14)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), Dependencies.u8(label))
    drawMoney(dl, x + D(16), y + D(46), value, color)
end

function sortMarketplaceSearchResults(a, b)
    if a.shop.vip ~= b.shop.vip then return a.shop.vip end
    return (tonumber(a.item.price) or 0) < (tonumber(b.item.price) or 0)
end

function searchMarketplaceItems(query)
    local sell_results, buy_results = {}, {}
    local search_text = to_lower(query)
    local server_id = StateMarket.server_filter_idx > 0
        and UI.RODINA_SERVERS_DATA[StateMarket.server_filter_idx].id

    for _, shop in ipairs(StateMarket.shops_list) do
        if not server_id or shop.serverId == server_id then
            for _, item in ipairs(shop.sell_list) do
                if to_lower(item.name):find(search_text, 1, true) then
                    sell_results[#sell_results + 1] = { shop = shop, item = item, is_sell = true }
                end
            end
            for _, item in ipairs(shop.buy_list) do
                if to_lower(item.name):find(search_text, 1, true) then
                    buy_results[#buy_results + 1] = { shop = shop, item = item, is_sell = false }
                end
            end
        end
    end

    table.sort(sell_results, sortMarketplaceSearchResults)
    table.sort(buy_results, sortMarketplaceSearchResults)
    return sell_results, buy_results
end

function drawMarketSearchSegmentButton(id, label, is_left, position, half_w, segment_h, dl)
    local button_x = is_left and position.x or (position.x + half_w)
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(button_x, position.y))
    if Dependencies.imgui.InvisibleButton("##mkt_seg_" .. id, Dependencies.imgui.ImVec2(half_w, segment_h)) then StateMarket.search_sub_tab = id end
    local selected = StateMarket.search_sub_tab == id
    if selected then
        dl:AddRectFilled(Dependencies.imgui.ImVec2(button_x + D(4), position.y + D(4)), Dependencies.imgui.ImVec2(button_x + half_w - D(4), position.y + segment_h - D(4)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(8))
        dl:AddRect(Dependencies.imgui.ImVec2(button_x + D(4), position.y + D(4)), Dependencies.imgui.ImVec2(button_x + half_w - D(4), position.y + segment_h - D(4)), Dependencies.imgui.ColorConvertFloat4ToU32(id == 1 and THEME.accent_danger or THEME.accent_success), D(8), 15, D(1.5))
    end
    Dependencies.imgui.PushFont(UI.font_main)
    local text_size = Dependencies.imgui.CalcTextSize(Dependencies.u8(label))
    local color = selected and THEME.text_primary or THEME.text_secondary
    dl:AddText(Dependencies.imgui.ImVec2(button_x + (half_w - text_size.x) / 2, position.y + (segment_h - text_size.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(color), Dependencies.u8(label))
    Dependencies.imgui.PopFont()
end

local function drawTextFit(dl, x, y, max_x, col_u32, txt)
    local tw = Dependencies.imgui.CalcTextSize(txt).x
    if x + tw > max_x then
        dl:PushClipRect(Dependencies.imgui.ImVec2(x, y - D(2)), Dependencies.imgui.ImVec2(max_x, y + Dependencies.imgui.GetFontSize() + D(4)), true)
        dl:AddText(Dependencies.imgui.ImVec2(x, y), col_u32, txt)
        dl:PopClipRect()
    else
        dl:AddText(Dependencies.imgui.ImVec2(x, y), col_u32, txt)
    end
end

local function ensureShopUiCache(shop)
    local ver = (shop.sell_count or 0) * 100003 + (shop.buy_count or 0)
    if shop._ui_ver == ver and shop._u8_nick then return end
    shop._ui_ver = ver
    shop._u8_nick = Dependencies.u8(shop.nickname)
    shop._u8_srv = Dependencies.u8(getServerDisplayName(shop.serverId))
    local mode_str = (shop.sell_count > 0 and shop.buy_count > 0) and "Скупка / Продажа"
        or (shop.sell_count > 0 and "Продажа" or "Скупка")
    local total_items = (shop.sell_count or 0) + (shop.buy_count or 0)
    shop._u8_meta = Dependencies.u8(string.format("Товаров: %d • %s", total_items, mode_str))
end

local function ensureMarketItemUiCache(item)
    if item._ui_name == item.name and item._u8_name then return end
    item._ui_name = item.name
    item._u8_name = Dependencies.u8(item.name)
    item._u8_price_icon = Dependencies.u8(formatMoney(item.price)) .. " " .. getCurrencyIcon()
    item._u8_qty = Dependencies.u8("• " .. tostring(math.floor(tonumber(item.amount) or 1)) .. " шт.")
end

function drawMarketSearchCard(res, idx, x, y, card_w, card_h, dl)
    ensureShopUiCache(res.shop)
    ensureMarketItemUiCache(res.item)
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(x, y))
    if Dependencies.imgui.InvisibleButton("##mkt_item_" .. tostring(res.is_sell) .. "_" .. idx, Dependencies.imgui.ImVec2(card_w, card_h)) and not touch_state.is_dragging then
        StateMarket.selected_shop = res.shop
        StateMarket.shop_items_filter = res.is_sell and 2 or 3
        StateMarket.details_tab = res.is_sell and 1 or 2
    end
    local active = Dependencies.imgui.IsItemActive() and not touch_state.is_dragging
    local is_sel_shop = StateMarket.selected_shop == res.shop
    local bg = active and THEME.bg_tertiary or THEME.bg_secondary
    local bd_col = is_sel_shop and THEME.accent_primary or THEME.border
    dl:AddRectFilled(Dependencies.imgui.ImVec2(x, y), Dependencies.imgui.ImVec2(x + card_w, y + card_h), Dependencies.imgui.ColorConvertFloat4ToU32(bg), D(10))
    dl:AddRect(Dependencies.imgui.ImVec2(x, y), Dependencies.imgui.ImVec2(x + card_w, y + card_h), Dependencies.imgui.ColorConvertFloat4ToU32(bd_col), D(10), 15, is_sel_shop and D(1.8) or D(1.1))

    local badge_bg = res.is_sell and THEME.badge_sell_bg or THEME.badge_buy_bg
    local badge_fg = res.is_sell and THEME.accent_danger or THEME.accent_success
    local badge_txt = Dependencies.u8(res.is_sell and "Продажа" or "Скупка")
    local badge_w = D(78)
    local badge_h = D(24)
    local badge_x = x + D(12)
    local badge_y = y + D(10)
    dl:AddRectFilled(Dependencies.imgui.ImVec2(badge_x, badge_y), Dependencies.imgui.ImVec2(badge_x + badge_w, badge_y + badge_h), Dependencies.imgui.ColorConvertFloat4ToU32(badge_bg), D(6))

    Dependencies.imgui.PushFont(UI.font_main)
    local b_sz = Dependencies.imgui.CalcTextSize(badge_txt)
    dl:AddText(Dependencies.imgui.ImVec2(badge_x + (badge_w - b_sz.x) / 2, badge_y + (badge_h - b_sz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(badge_fg), badge_txt)

    local max_x = x + card_w - D(12)
    drawTextFit(dl, badge_x + badge_w + D(10), y + D(11), max_x, Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), res.item._u8_name)

    local p_w = Dependencies.imgui.CalcTextSize(res.item._u8_price_icon).x
    dl:AddText(Dependencies.imgui.ImVec2(badge_x, y + D(40)), Dependencies.imgui.ColorConvertFloat4ToU32(badge_fg), res.item._u8_price_icon)
    drawTextFit(dl, badge_x + p_w + D(6), y + D(40), max_x, Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), res.item._u8_qty)

    if not res._u8_shop_line then
        res._u8_shop_line = Dependencies.u8(res.shop.nickname .. " • " .. getServerDisplayName(res.shop.serverId))
    end
    drawTextFit(dl, badge_x, y + D(66), max_x, Dependencies.imgui.ColorConvertFloat4ToU32(res.shop.vip and THEME.accent_warning or THEME.text_secondary), res._u8_shop_line)
    Dependencies.imgui.PopFont()
end

local function triggerShopGpsSearch(nickname)
    if StateMarket.gps_active then return end
    StateMarket.gps_active = true
    StateMarket.gps_target = tostring(nickname or ""):gsub(" ", "_")
    Tasks.add("gps_timeout", function()
        StateMarket.gps_active = false
        StateMarket.gps_target = nil
    end, 6000)
    sampSendChat("/id " .. StateMarket.gps_target)
    sampAddChatMessage("{F0AD4E}[RMarket] {FFFFFF}Поиск лавки игрока " .. StateMarket.gps_target .. "...", -1)
end

local function drawCenteredStateCard(child_id, x, y, w, h, icon_name, icon_col, title_txt, sub_txt, btn1_txt, btn1_col, btn1_cb, btn2_txt, btn2_col, btn2_cb)
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(x, y))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.ChildBg, THEME.bg_secondary)
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Border, THEME.border)
    if Dependencies.imgui.BeginChild(child_id, Dependencies.imgui.ImVec2(w, h), true) then
        local avail_w = Dependencies.imgui.GetContentRegionAvail().x
        local avail_h = Dependencies.imgui.GetContentRegionAvail().y
        local dl = Dependencies.imgui.GetWindowDrawList()
        Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, math.max(D(24), avail_h / 2 - D(86))))
        if UI.font_fa_large and icon_name then
            Dependencies.imgui.PushFont(UI.font_fa_large)
            local icon = Dependencies.fa(icon_name)
            local isz = Dependencies.imgui.CalcTextSize(icon)
            Dependencies.imgui.SetCursorPosX((avail_w - isz.x) / 2)
            Dependencies.imgui.TextColored(icon_col, icon)
            Dependencies.imgui.PopFont()
        end
        Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(10)))
        Dependencies.imgui.PushFont(UI.font_main)
        if title_txt and title_txt ~= "" then
            CenterText(Dependencies.u8(title_txt), THEME.text_primary, avail_w)
        end
        if sub_txt and sub_txt ~= "" then
            Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(4)))
            CenterText(Dependencies.u8(sub_txt), THEME.text_secondary, avail_w)
        end
        Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(18)))
        if btn1_txt then
            local gap = D(12)
            local bh = Touch(48)
            if btn2_txt then
                local bw = math.min(Touch(175), (avail_w - gap - D(32)) / 2)
                Dependencies.imgui.SetCursorPosX((avail_w - (bw * 2 + gap)) / 2)
                if DrawStyledButton("##" .. child_id .. "_b1", Dependencies.u8(btn1_txt), bw, bh, btn1_col, nil, dl) then btn1_cb() end
                Dependencies.imgui.SameLine(0, gap)
                if DrawStyledButton("##" .. child_id .. "_b2", Dependencies.u8(btn2_txt), bw, bh, btn2_col, nil, dl) then btn2_cb() end
            else
                local bw = math.min(Touch(230), avail_w - D(32))
                Dependencies.imgui.SetCursorPosX((avail_w - bw) / 2)
                if DrawStyledButton("##" .. child_id .. "_b1", Dependencies.u8(btn1_txt), bw, bh, btn1_col, nil, dl) then btn1_cb() end
            end
        end
        Dependencies.imgui.PopFont()
    end
    Dependencies.imgui.EndChild()
    Dependencies.imgui.PopStyleColor(2)
end

local function drawChipButton(id, label, active, x, y, h, dl)
    Dependencies.imgui.PushFont(UI.font_main)
    local t_sz = Dependencies.imgui.CalcTextSize(Dependencies.u8(label))
    Dependencies.imgui.PopFont()
    local w = t_sz.x + D(24)
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(x, y))
    local clicked = Dependencies.imgui.InvisibleButton(id, Dependencies.imgui.ImVec2(w, h))
    local bg = active and THEME.badge_info_bg or THEME.bg_secondary
    local bd = active and THEME.accent_primary or THEME.border
    local tc = active and THEME.accent_primary or THEME.text_secondary
    dl:AddRectFilled(Dependencies.imgui.ImVec2(x, y), Dependencies.imgui.ImVec2(x + w, y + h), Dependencies.imgui.ColorConvertFloat4ToU32(bg), h / 2)
    dl:AddRect(Dependencies.imgui.ImVec2(x, y), Dependencies.imgui.ImVec2(x + w, y + h), Dependencies.imgui.ColorConvertFloat4ToU32(bd), h / 2, 15, active and D(1.6) or D(1.1))
    Dependencies.imgui.PushFont(UI.font_main)
    dl:AddText(Dependencies.imgui.ImVec2(x + (w - t_sz.x) / 2, y + (h - t_sz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(tc), Dependencies.u8(label))
    Dependencies.imgui.PopFont()
    return clicked, w
end

function renderMarketTab(list_x, list_w, content_y, content_h, io, dl)
    local pad_y = D(10)
    local box_y = content_y + pad_y
    local box_h = content_h - pad_y * 2

    if not isTokenVerified() then
        local t1 = ApiState.token_state == "checking" and "Проверка ключа..."
            or (ApiState.token_state == "invalid" and "Ключ не подтверждён"
            or (ApiState.token_state == "error" and "Не удалось подтвердить ключ" or "Требуется привязка ключа"))
        local b2_lbl = isTokenPresent() and "Проверить снова" or "Открыть бота"
        drawCenteredStateCard("MarketNoKey", list_x, box_y, list_w, box_h, "key", THEME.accent_primary, t1,
            "Ключ выдается ботом @rdnMarket_bot или в ВК (vk.ru/rdnmarket).",
            "Ввести ключ", THEME.accent_primary, function() UI.active_tab = 6 end,
            b2_lbl, THEME.bg_tertiary, function()
                if isTokenPresent() then checkVipStatus(Settings.api_key, 0)
                else os.execute('explorer "https://t.me/rdnMarket_bot?start=script"') end
            end)
        return
    end

    if not UI.caches_loaded then
        drawCenteredStateCard("MarketLoadingDB", list_x, box_y, list_w, box_h, "spinner", THEME.accent_primary, "Загрузка базы предметов...", nil)
        return
    end

    if isItemDbEmpty() then
        drawCenteredStateCard("MarketNoDB", list_x, box_y, list_w, box_h, "cloud_arrow_down", THEME.accent_primary,
            State.is_downloading_db and "Скачивание базы предметов..." or "База предметов не скачана",
            "Без базы товары в лавках отображаются как Предмет_123.",
            not State.is_downloading_db and "Скачать базу предметов" or nil, THEME.accent_success,
            function() api_CheckAndDownloadItemsDB(true) end)
        return
    end

    local two_col = list_w >= D(700)
    local left_w = two_col and math.floor(list_w * 0.41) or list_w
    local right_x = list_x + left_w + D(14)
    local right_w = list_w - left_w - D(14)

    local raw_search = Dependencies.ffi.string(UI.search_buf_market)
    if StateMarket._last_raw_search ~= raw_search then
        StateMarket._last_raw_search = raw_search
        StateMarket._decoded_search = to_lower(Dependencies.u8:decode(raw_search))
    end
    local search_q = StateMarket._decoded_search or ""

    local filter_key = table.concat({
        tostring(StateMarket.last_fetch or 0),
        tostring(#StateMarket.shops_list),
        tostring(StateMarket.server_filter_idx),
        tostring(StateMarket.category_filter),
        tostring(StateMarket.loaded_snapshot_id or 0)
    }, ":")

    if StateMarket._filtered_key ~= filter_key or not StateMarket._filtered_shops then
        local list = {}
        local target_srv = StateMarket.server_filter_idx > 0 and UI.RODINA_SERVERS_DATA[StateMarket.server_filter_idx].id or nil
        local cat = StateMarket.category_filter
        for _, shop in ipairs(StateMarket.shops_list) do
            local pass_srv = (not target_srv) or (shop.serverId == target_srv)
            local pass_cat = (cat == 1)
                or (cat == 2 and (shop.sell_count or 0) > 0)
                or (cat == 3 and (shop.buy_count or 0) > 0)
                or (cat == 4 and shop.vip == true)
            if pass_srv and pass_cat then
                list[#list + 1] = shop
            end
        end
        table.sort(list, function(a, b)
            if a.vip ~= b.vip then return a.vip end
            return a.nickname < b.nickname
        end)
        StateMarket._filtered_shops = list
        StateMarket._filtered_key = filter_key
    end
    local filtered_shops = StateMarket._filtered_shops

    if two_col and not StateMarket.selected_shop and #filtered_shops > 0 and search_q == "" then
        StateMarket.selected_shop = filtered_shops[1]
    end

    local show_left = two_col or (not StateMarket.selected_shop)
    local show_right = two_col or (StateMarket.selected_shop ~= nil)

    if show_left then
        local cur_y = box_y
        local ctrl_h = Touch(44)
        local ref_btn_w = Touch(44)
        local srv_w = left_w - ref_btn_w - D(8)

        local cur_srv_name = StateMarket.server_filter_idx == 0 and "Все серверы"
            or (UI.RODINA_SERVERS_DATA[StateMarket.server_filter_idx] and UI.RODINA_SERVERS_DATA[StateMarket.server_filter_idx].name or "Все серверы")

        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(list_x, cur_y))
        if Dependencies.imgui.InvisibleButton("##mkt_srv_drop", Dependencies.imgui.ImVec2(srv_w, ctrl_h)) then
            Dependencies.imgui.OpenPopup("ServerFilterPopupHeaderMobile")
        end
        dl:AddRectFilled(Dependencies.imgui.ImVec2(list_x, cur_y), Dependencies.imgui.ImVec2(list_x + srv_w, cur_y + ctrl_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(8))
        dl:AddRect(Dependencies.imgui.ImVec2(list_x, cur_y), Dependencies.imgui.ImVec2(list_x + srv_w, cur_y + ctrl_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(8), 15, D(1.3))
        Dependencies.imgui.PushFont(UI.font_fa)
        local g_ic = Dependencies.fa('globe')
        local g_sz = Dependencies.imgui.CalcTextSize(g_ic)
        dl:AddText(Dependencies.imgui.ImVec2(list_x + D(12), cur_y + (ctrl_h - g_sz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), g_ic)
        local ch_ic = Dependencies.fa('chevron_down')
        local ch_sz = Dependencies.imgui.CalcTextSize(ch_ic)
        dl:AddText(Dependencies.imgui.ImVec2(list_x + srv_w - ch_sz.x - D(12), cur_y + (ctrl_h - ch_sz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), ch_ic)
        Dependencies.imgui.PopFont()
        Dependencies.imgui.PushFont(UI.font_main)
        drawTextFit(dl, list_x + D(38), cur_y + (ctrl_h - Dependencies.imgui.GetFontSize()) / 2, list_x + srv_w - ch_sz.x - D(16), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), Dependencies.u8("Сервер: " .. cur_srv_name))
        Dependencies.imgui.PopFont()

        local sw_s, sh_s = getScreenResolution()
        local pop_w = math.min(sw_s - D(32), D(460))
        Dependencies.imgui.SetNextWindowPos(Dependencies.imgui.ImVec2(sw_s / 2, sh_s / 2), Dependencies.imgui.Cond.Always, Dependencies.imgui.ImVec2(0.5, 0.5))
        Dependencies.imgui.SetNextWindowSize(Dependencies.imgui.ImVec2(pop_w, -1), Dependencies.imgui.Cond.Always)
        Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.WindowPadding, Dependencies.imgui.ImVec2(D(16), D(14)))
        Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowRounding, D(14))
        Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.PopupBg, THEME.bg_secondary)
        Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Border, THEME.accent_primary)
        if Dependencies.imgui.BeginPopup("ServerFilterPopupHeaderMobile") then
            local pdl = Dependencies.imgui.GetWindowDrawList()
            local avail_pw = pop_w - D(32)
            Dependencies.imgui.PushFont(UI.font_main)
            Dependencies.imgui.TextColored(THEME.text_primary, Dependencies.u8"Выберите сервер")
            Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(6)))
            local btn_h = Touch(46)
            local all_sel = StateMarket.server_filter_idx == 0
            if DrawStyledButton("##srv_pop_0", Dependencies.u8("Все серверы"), avail_pw, btn_h, all_sel and THEME.accent_primary or THEME.bg_card_alt, Dependencies.fa('globe'), pdl, all_sel and THEME.text_on_accent or THEME.text_primary, all_sel and nil or THEME.border) then
                StateMarket.server_filter_idx = 0
                StateMarket.search_cache_key = nil
                StateMarket._filtered_key = nil
                api_FetchMarketList(true)
                Dependencies.imgui.CloseCurrentPopup()
            end
            Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(6)))
            local gap_s = D(8)
            local col_w = (avail_pw - gap_s) / 2
            for idx, srv in ipairs(UI.RODINA_SERVERS_DATA) do
                local is_cur = StateMarket.server_filter_idx == idx
                if DrawStyledButton("##srv_pop_" .. idx, Dependencies.u8(srv.name), col_w, btn_h, is_cur and THEME.accent_primary or THEME.bg_card_alt, nil, pdl, is_cur and THEME.text_on_accent or THEME.text_primary, is_cur and nil or THEME.border) then
                    StateMarket.server_filter_idx = idx
                    StateMarket.search_cache_key = nil
                    StateMarket._filtered_key = nil
                    if StateMarket.selected_shop and StateMarket.selected_shop.serverId ~= srv.id then
                        StateMarket.selected_shop = nil
                    end
                    api_FetchMarketList(true)
                    Dependencies.imgui.CloseCurrentPopup()
                end
                if idx % 2 == 1 and idx < #UI.RODINA_SERVERS_DATA then
                    Dependencies.imgui.SameLine(0, gap_s)
                end
            end
            Dependencies.imgui.PopFont()
            Dependencies.imgui.EndPopup()
        end
        Dependencies.imgui.PopStyleColor(2)
        Dependencies.imgui.PopStyleVar(2)

        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(list_x + srv_w + D(8), cur_y))
        if DrawStyledButton("##mkt_refresh_top", "", ref_btn_w, ctrl_h, THEME.bg_secondary, Dependencies.fa('arrows_rotate'), dl, THEME.accent_primary, THEME.border) then
            api_FetchMarketList()
        end

        cur_y = cur_y + ctrl_h + D(8)
        local sb_h = Touch(44)
        dl:AddRectFilled(Dependencies.imgui.ImVec2(list_x, cur_y), Dependencies.imgui.ImVec2(list_x + left_w, cur_y + sb_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(8))
        dl:AddRect(Dependencies.imgui.ImVec2(list_x, cur_y), Dependencies.imgui.ImVec2(list_x + left_w, cur_y + sb_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(8), 15, D(1.3))
        Dependencies.imgui.PushFont(UI.font_fa)
        local s_ic = Dependencies.fa('magnifying_glass')
        local s_isz = Dependencies.imgui.CalcTextSize(s_ic)
        dl:AddText(Dependencies.imgui.ImVec2(list_x + D(12), cur_y + (sb_h - s_isz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), s_ic)
        Dependencies.imgui.PopFont()

        local clr_sz = Touch(36)
        local inp_w = math.max(D(60), left_w - D(42) - clr_sz)
        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(list_x + D(36), cur_y))
        Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.FrameBg, Dependencies.imgui.ImVec4(0, 0, 0, 0))
        Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Text, THEME.text_primary)
        Dependencies.imgui.PushFont(UI.font_main)
        Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.FramePadding, Dependencies.imgui.ImVec2(0, (sb_h - Dependencies.imgui.GetFontSize()) / 2))
        if UI.search_focus_requested then
            Dependencies.imgui.SetKeyboardFocusHere()
            UI.search_focus_requested = false
        end
        Dependencies.imgui.SetNextItemWidth(inp_w)
        Dependencies.imgui.InputTextWithHint("##mkt_search_left", Dependencies.u8"Поиск лавки или товара...", UI.search_buf_market, 128)
        if raw_search ~= "" then
            local cx = list_x + left_w - clr_sz - D(4)
            local cy = cur_y + (sb_h - clr_sz) / 2
            Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(cx, cy))
            if Dependencies.imgui.InvisibleButton("##mkt_clr", Dependencies.imgui.ImVec2(clr_sz, clr_sz)) then
                UI.search_buf_market[0] = 0
                StateMarket._last_raw_search = ""
                StateMarket._decoded_search = ""
                UI.search_focus_requested = true
            end
            Dependencies.imgui.PushFont(UI.font_fa)
            local xic = Dependencies.fa('xmark')
            local xsz = Dependencies.imgui.CalcTextSize(xic)
            dl:AddText(Dependencies.imgui.ImVec2(cx + (clr_sz - xsz.x) / 2, cy + (clr_sz - xsz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), xic)
            Dependencies.imgui.PopFont()
        end
        Dependencies.imgui.PopStyleVar()
        Dependencies.imgui.PopFont()
        Dependencies.imgui.PopStyleColor(2)

        cur_y = cur_y + sb_h + D(8)
        local chip_h = D(34)
        local chip_x = list_x
        local chips = {
            { id = 1, label = "Все лавки" },
            { id = 2, label = "Продажа" },
            { id = 3, label = "Скупка" },
            { id = 4, label = "VIP" }
        }
        for _, ch in ipairs(chips) do
            local clicked, cw = drawChipButton("##mkt_chip_" .. ch.id, ch.label, StateMarket.category_filter == ch.id, chip_x, cur_y, chip_h, dl)
            if clicked then StateMarket.category_filter = ch.id end
            chip_x = chip_x + cw + D(6)
        end

        cur_y = cur_y + chip_h + D(10)
        local list_area_h = math.max(D(100), (box_y + box_h) - cur_y)
        local l_scroll_w = D(40)
        local l_inner_w = left_w - l_scroll_w - D(8)
        local l_delta = drawScrollZone("##scroll_mkt_left", list_x + l_inner_w + D(8), cur_y, l_scroll_w, list_area_h, io, dl)

        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(list_x, cur_y))
        Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.ChildBg, Dependencies.imgui.ImVec4(0, 0, 0, 0))
        if Dependencies.imgui.BeginChild("MarketLeftList", Dependencies.imgui.ImVec2(l_inner_w, list_area_h), false, Dependencies.imgui.WindowFlags.NoScrollbar) then
            local c_pos = Dependencies.imgui.GetWindowPos()
            local c_size = Dependencies.imgui.GetWindowSize()
            dl:PushClipRect(c_pos, Dependencies.imgui.ImVec2(c_pos.x + c_size.x, c_pos.y + c_size.y), true)
            if l_delta ~= 0 then Dependencies.imgui.SetScrollY(Dependencies.imgui.GetScrollY() - l_delta) end
            if Dependencies.imgui.IsWindowHovered(Dependencies.imgui.HoveredFlags.ChildWindows) and Dependencies.imgui.IsMouseDragging(0, D(8)) then
                touch_state.is_dragging = true
                Dependencies.imgui.SetScrollY(Dependencies.imgui.GetScrollY() - io.MouseDelta.y)
            end
            Dependencies.imgui.PushFont(UI.font_main)

            if StateMarket.is_loading and #StateMarket.shops_list == 0 then
                Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(40)))
                CenterText(Dependencies.u8"Загрузка лавок...", THEME.accent_primary, l_inner_w)
            elseif search_q ~= "" then
                local cache_key = search_q .. ":" .. StateMarket.server_filter_idx .. ":" .. tostring(StateMarket.last_fetch or 0)
                if StateMarket.search_cache_key ~= cache_key then
                    UI.market_search_results_sell, UI.market_search_results_buy = searchMarketplaceItems(search_q)
                    StateMarket.search_cache_key = cache_key
                end
                local results_sell = UI.market_search_results_sell
                local results_buy = UI.market_search_results_buy
                if #results_sell == 0 and #results_buy == 0 then
                    Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(40)))
                    CenterText(Dependencies.u8"Товары не найдены.", THEME.text_secondary, l_inner_w)
                else
                    local start_pos = Dependencies.imgui.GetCursorScreenPos()
                    local seg_h = Touch(44)
                    dl:AddRectFilled(start_pos, Dependencies.imgui.ImVec2(start_pos.x + l_inner_w, start_pos.y + seg_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_tertiary), D(8))
                    if not StateMarket.search_sub_tab then StateMarket.search_sub_tab = 1 end
                    local half_w = l_inner_w / 2
                    drawMarketSearchSegmentButton(1, "Продажа (" .. #results_sell .. ")", true, start_pos, half_w, seg_h, dl)
                    drawMarketSearchSegmentButton(2, "Скупка (" .. #results_buy .. ")", false, start_pos, half_w, seg_h, dl)

                    local current_res = StateMarket.search_sub_tab == 1 and results_sell or results_buy
                    local item_card_h = D(96)
                    local spacing = D(10)
                    local step = item_card_h + spacing
                    local list_start_y = start_pos.y + seg_h + D(10)
                    local scroll_y = Dependencies.imgui.GetScrollY()
                    local vis_scroll = math.max(0, scroll_y - (seg_h + D(10)))
                    local first_idx = math.max(1, math.floor(vis_scroll / step) + 1)
                    local last_idx = math.min(#current_res, math.ceil((vis_scroll + list_area_h) / step) + 1)
                    for i = first_idx, last_idx do
                        local cy = list_start_y + (i - 1) * step
                        drawMarketSearchCard(current_res[i], i, start_pos.x, cy, l_inner_w, item_card_h, dl)
                    end
                    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(start_pos.x, list_start_y + #current_res * step))
                    Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(l_inner_w, D(8)))
                end
            elseif #filtered_shops == 0 then
                Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(40)))
                CenterText(Dependencies.u8"Нет подходящих лавок.", THEME.text_secondary, l_inner_w)
            else
                local card_h = D(118)
                local spacing = D(10)
                local step = card_h + spacing
                local start_pos = Dependencies.imgui.GetCursorScreenPos()
                local scroll_y = Dependencies.imgui.GetScrollY()
                local first_idx = math.max(1, math.floor(scroll_y / step) + 1)
                local last_idx = math.min(#filtered_shops, math.ceil((scroll_y + list_area_h) / step) + 1)

                for i = first_idx, last_idx do
                    local shop = filtered_shops[i]
                    ensureShopUiCache(shop)
                    local cy = start_pos.y + (i - 1) * step
                    local cx = start_pos.x
                    local is_sel = (StateMarket.selected_shop == shop)
                    local bd_col = is_sel and THEME.accent_primary or THEME.border

                    dl:AddRectFilled(Dependencies.imgui.ImVec2(cx, cy), Dependencies.imgui.ImVec2(cx + l_inner_w, cy + card_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(10))
                    dl:AddRect(Dependencies.imgui.ImVec2(cx, cy), Dependencies.imgui.ImVec2(cx + l_inner_w, cy + card_h), Dependencies.imgui.ColorConvertFloat4ToU32(bd_col), D(10), 15, is_sel and D(1.8) or D(1.1))

                    local ic_sz = D(38)
                    local ic_x = cx + D(12)
                    local ic_y = cy + D(11)
                    dl:AddRectFilled(Dependencies.imgui.ImVec2(ic_x, ic_y), Dependencies.imgui.ImVec2(ic_x + ic_sz, ic_y + ic_sz), Dependencies.imgui.ColorConvertFloat4ToU32(shop.vip and THEME.badge_info_bg or THEME.bg_tertiary), D(8))
                    Dependencies.imgui.PushFont(UI.font_fa)
                    local s_icon = shop.vip and Dependencies.fa('crown') or Dependencies.fa('store')
                    local s_isz = Dependencies.imgui.CalcTextSize(s_icon)
                    dl:AddText(Dependencies.imgui.ImVec2(ic_x + (ic_sz - s_isz.x) / 2, ic_y + (ic_sz - s_isz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(shop.vip and THEME.accent_warning or THEME.text_secondary), s_icon)
                    Dependencies.imgui.PopFont()

                    local sb_sz = Dependencies.imgui.CalcTextSize(shop._u8_srv)
                    local sb_w = sb_sz.x + D(14)
                    local sb_h = D(22)
                    local sb_x = cx + l_inner_w - D(12) - sb_w
                    local sb_y = cy + D(10)
                    dl:AddRectFilled(Dependencies.imgui.ImVec2(sb_x, sb_y), Dependencies.imgui.ImVec2(sb_x + sb_w, sb_y + sb_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_tertiary), D(6))
                    dl:AddText(Dependencies.imgui.ImVec2(sb_x + D(7), sb_y + (sb_h - sb_sz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), shop._u8_srv)

                    local tx = ic_x + ic_sz + D(12)
                    drawTextFit(dl, tx, cy + D(9), sb_x - D(8), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), shop._u8_nick)
                    drawTextFit(dl, tx, cy + D(34), cx + l_inner_w - D(12), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), shop._u8_meta)

                    local b_gap = D(8)
                    local b_w = (l_inner_w - D(24) - b_gap) / 2
                    local b_h = D(36)
                    local b_y = cy + card_h - b_h - D(10)

                    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(cx + D(12), b_y))
                    if DrawStyledButton("##mkt_find_" .. i, Dependencies.u8"Найти", b_w, b_h, THEME.bg_card_alt, Dependencies.fa('location_dot'), dl, THEME.text_primary, THEME.border) and not touch_state.is_dragging then
                        triggerShopGpsSearch(shop.nickname)
                    end

                    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(cx + D(12) + b_w + b_gap, b_y))
                    local view_lbl = is_sel and "Выбрана" or "Просмотр"
                    local view_bg = is_sel and THEME.badge_info_bg or THEME.bg_card_alt
                    local view_tc = is_sel and THEME.accent_primary or THEME.text_primary
                    local view_bd = is_sel and THEME.accent_primary or THEME.border
                    if DrawStyledButton("##mkt_view_" .. i, Dependencies.u8(view_lbl), b_w, b_h, view_bg, Dependencies.fa('eye'), dl, view_tc, view_bd) and not touch_state.is_dragging then
                        StateMarket.selected_shop = shop
                        StateMarket.shop_items_filter = 1
                    end
                end
                Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(start_pos.x, start_pos.y + #filtered_shops * step))
                Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(l_inner_w, D(8)))
            end

            Dependencies.imgui.PopFont()
            dl:PopClipRect()
        end
        Dependencies.imgui.EndChild()
        Dependencies.imgui.PopStyleColor()
    end

    if show_right then
        local rx = two_col and right_x or list_x
        local rw = two_col and right_w or list_w
        local ry = box_y
        local rh = box_h

        dl:AddRectFilled(Dependencies.imgui.ImVec2(rx, ry), Dependencies.imgui.ImVec2(rx + rw, ry + rh), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(12))
        dl:AddRect(Dependencies.imgui.ImVec2(rx, ry), Dependencies.imgui.ImVec2(rx + rw, ry + rh), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(12), 15, D(1.4))

        local shop = StateMarket.selected_shop
        if not shop then
            drawCenteredStateCard("MarketNoShopSel", rx + D(16), ry + D(16), rw - D(32), rh - D(32), "store", THEME.text_secondary,
                #StateMarket.shops_list == 0 and "Нет активных лавок" or "Выберите лавку из списка",
                #StateMarket.shops_list == 0 and "Нажмите кнопку ниже, чтобы загрузить данные." or nil,
                "Обновить список", THEME.accent_primary, function() api_FetchMarketList() end)
            return
        end

        ensureShopUiCache(shop)
        local pad = D(14)
        local inner_x = rx + pad
        local inner_w = rw - pad * 2
        local cy = ry + pad

        Dependencies.imgui.PushFont(UI.font_main)

        if not two_col then
            local bk_h = Touch(40)
            Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(inner_x, cy))
            if DrawStyledButton("##mkt_back_col", Dependencies.u8"Назад к списку лавок", inner_w, bk_h, THEME.bg_tertiary, Dependencies.fa('arrow_left'), dl, THEME.text_primary, THEME.border) then
                StateMarket.selected_shop = nil
                Dependencies.imgui.PopFont()
                return
            end
            cy = cy + bk_h + D(8)
        end

        local gps_w = D(184)
        local gps_h = D(38)
        local gps_x = rx + rw - pad - gps_w
        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(gps_x, cy))
        local gps_lbl = StateMarket.gps_active and "Поиск..." or "Найти"
        if DrawStyledButton("##mkt_find_big", Dependencies.u8(gps_lbl), gps_w, gps_h, THEME.accent_primary, Dependencies.fa('location_dot'), dl) then
            triggerShopGpsSearch(shop.nickname)
        end

        Dependencies.imgui.PushFont(UI.font_fa)
        local sh_ic = shop.vip and Dependencies.fa('crown') or Dependencies.fa('store')
        local sh_isz = Dependencies.imgui.CalcTextSize(sh_ic)
        dl:AddText(Dependencies.imgui.ImVec2(inner_x, cy + D(2)), Dependencies.imgui.ColorConvertFloat4ToU32(shop.vip and THEME.accent_warning or THEME.text_primary), sh_ic)
        Dependencies.imgui.PopFont()

        drawTextFit(dl, inner_x + sh_isz.x + D(8), cy, gps_x - D(8), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), shop._u8_nick)
        local sub_txt = getServerDisplayName(shop.serverId) .. (shop.playerId and shop.playerId >= 0 and (" • ID: " .. tostring(shop.playerId)) or "")
        drawTextFit(dl, inner_x, cy + D(23), gps_x - D(8), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), Dependencies.u8(sub_txt))

        cy = cy + D(46)
        local sort_mode = StateMarket.shop_sort_mode or 1
        local sort_labels = { "Обычная", "Цена ^", "Цена v" }
        local sort_w = D(96)
        local sort_x = rx + rw - pad - sort_w
        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(sort_x, cy))
        if DrawStyledButton("##mkt_sort_items", Dependencies.u8(sort_labels[sort_mode]), sort_w, D(28), THEME.bg_card_alt, nil, dl, THEME.text_secondary, THEME.border) then
            StateMarket.shop_sort_mode = (sort_mode % 3) + 1
        end

        local f_chips = {
            { id = 1, label = "Все" },
            { id = 2, label = "Продажа" },
            { id = 3, label = "Скупка" }
        }
        local cx_chip = inner_x
        for _, fc in ipairs(f_chips) do
            local clicked, cw = drawChipButton("##mkt_rf_" .. fc.id, fc.label, StateMarket.shop_items_filter == fc.id, cx_chip, cy, D(28), dl)
            if clicked then StateMarket.shop_items_filter = fc.id end
            cx_chip = cx_chip + cw + D(6)
        end

        cy = cy + D(36)
        local items_h = math.max(D(80), (ry + rh - pad) - cy)

        local items_key = table.concat({
            tostring(shop),
            tostring(StateMarket.shop_items_filter),
            tostring(StateMarket.shop_sort_mode or 1),
            tostring(#shop.sell_list),
            tostring(#shop.buy_list),
            tostring(UI.caches_loaded)
        }, ":")

        if StateMarket._shop_items_key ~= items_key or not StateMarket._merged_items then
            local merged = {}
            local f = StateMarket.shop_items_filter
            if f == 1 or f == 2 then
                for _, item in ipairs(shop.sell_list) do
                    ensureMarketItemUiCache(item)
                    local avg = getAveragePriceForItem(item, "sell", true)
                    local avg_u8, avg_col = nil, THEME.text_secondary
                    if avg and avg > 0 then
                        local diff = math.floor(((item.price - avg) / avg) * 100 + 0.5)
                        if diff <= -3 then
                            avg_u8 = Dependencies.u8(string.format("Рынок: %s (%d%%)", formatMoney(avg), diff))
                            avg_col = THEME.accent_success
                        elseif diff >= 5 then
                            avg_u8 = Dependencies.u8(string.format("Рынок: %s (+%d%%)", formatMoney(avg), diff))
                            avg_col = THEME.accent_danger
                        else
                            avg_u8 = Dependencies.u8("Рынок: " .. formatMoney(avg))
                        end
                    end
                    merged[#merged + 1] = { item = item, is_sell = true, avg_u8 = avg_u8, avg_col = avg_col }
                end
            end
            if f == 1 or f == 3 then
                for _, item in ipairs(shop.buy_list) do
                    ensureMarketItemUiCache(item)
                    local avg = getAveragePriceForItem(item, "buy", true)
                    local avg_u8, avg_col = nil, THEME.text_secondary
                    if avg and avg > 0 then
                        local diff = math.floor(((item.price - avg) / avg) * 100 + 0.5)
                        if diff >= 3 then
                            avg_u8 = Dependencies.u8(string.format("Рынок: %s (+%d%%)", formatMoney(avg), diff))
                            avg_col = THEME.accent_success
                        else
                            avg_u8 = Dependencies.u8("Рынок: " .. formatMoney(avg))
                        end
                    end
                    merged[#merged + 1] = { item = item, is_sell = false, avg_u8 = avg_u8, avg_col = avg_col }
                end
            end
            if sort_mode == 2 then
                table.sort(merged, function(a, b) return (a.item.price or 0) < (b.item.price or 0) end)
            elseif sort_mode == 3 then
                table.sort(merged, function(a, b) return (a.item.price or 0) > (b.item.price or 0) end)
            end
            StateMarket._merged_items = merged
            StateMarket._shop_items_key = items_key
        end
        local merged_items = StateMarket._merged_items

        local r_scroll_w = D(40)
        local r_items_w = inner_w - r_scroll_w - D(8)
        local r_delta = drawScrollZone("##scroll_mkt_right", inner_x + r_items_w + D(8), cy, r_scroll_w, items_h, io, dl)

        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(inner_x, cy))
        Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.ChildBg, Dependencies.imgui.ImVec4(0, 0, 0, 0))
        if Dependencies.imgui.BeginChild("MarketRightItems", Dependencies.imgui.ImVec2(r_items_w, items_h), false, Dependencies.imgui.WindowFlags.NoScrollbar) then
            local c_pos = Dependencies.imgui.GetWindowPos()
            local c_size = Dependencies.imgui.GetWindowSize()
            dl:PushClipRect(c_pos, Dependencies.imgui.ImVec2(c_pos.x + c_size.x, c_pos.y + c_size.y), true)
            if r_delta ~= 0 then Dependencies.imgui.SetScrollY(Dependencies.imgui.GetScrollY() - r_delta) end
            if Dependencies.imgui.IsWindowHovered(Dependencies.imgui.HoveredFlags.ChildWindows) and Dependencies.imgui.IsMouseDragging(0, D(8)) then
                touch_state.is_dragging = true
                Dependencies.imgui.SetScrollY(Dependencies.imgui.GetScrollY() - io.MouseDelta.y)
            end
            if #merged_items == 0 then
                Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(30)))
                CenterText(Dependencies.u8"В выбранной категории товаров нет.", THEME.text_secondary, r_items_w)
            else
                local row_h = D(62)
                local spacing = D(8)
                local step = row_h + spacing
                local start_pos = Dependencies.imgui.GetCursorScreenPos()
                local scroll_y = Dependencies.imgui.GetScrollY()
                local first_idx = math.max(1, math.floor(scroll_y / step) + 1)
                local last_idx = math.min(#merged_items, math.ceil((scroll_y + items_h) / step) + 1)
                local sell_lbl = Dependencies.u8"Продажа"
                local buy_lbl = Dependencies.u8"Скупка"
                local sell_bsz = Dependencies.imgui.CalcTextSize(sell_lbl)
                local buy_bsz = Dependencies.imgui.CalcTextSize(buy_lbl)

                for i = first_idx, last_idx do
                    local entry = merged_items[i]
                    local iy = start_pos.y + (i - 1) * step
                    local ix = start_pos.x
                    dl:AddRectFilled(Dependencies.imgui.ImVec2(ix, iy), Dependencies.imgui.ImVec2(ix + r_items_w, iy + row_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_card_alt), D(8))
                    dl:AddRect(Dependencies.imgui.ImVec2(ix, iy), Dependencies.imgui.ImVec2(ix + r_items_w, iy + row_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(8), 15, D(1.0))

                    local b_bg = entry.is_sell and THEME.badge_sell_bg or THEME.badge_buy_bg
                    local b_fg = entry.is_sell and THEME.accent_danger or THEME.accent_success
                    local b_lbl = entry.is_sell and sell_lbl or buy_lbl
                    local bsz = entry.is_sell and sell_bsz or buy_bsz
                    local bw = D(82)
                    local bh = D(26)
                    local bx = ix + D(10)
                    local by = iy + (row_h - bh) / 2
                    dl:AddRectFilled(Dependencies.imgui.ImVec2(bx, by), Dependencies.imgui.ImVec2(bx + bw, by + bh), Dependencies.imgui.ColorConvertFloat4ToU32(b_bg), bh / 2)
                    dl:AddText(Dependencies.imgui.ImVec2(bx + (bw - bsz.x) / 2, by + (bh - bsz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(b_fg), b_lbl)

                    local tx = bx + bw + D(12)
                    local right_edge = ix + r_items_w - D(10)
                    local avg_x = right_edge
                    if entry.avg_u8 then
                        local aw = Dependencies.imgui.CalcTextSize(entry.avg_u8).x
                        avg_x = right_edge - aw - D(8)
                        dl:AddText(Dependencies.imgui.ImVec2(right_edge - aw, iy + D(34)), Dependencies.imgui.ColorConvertFloat4ToU32(entry.avg_col), entry.avg_u8)
                    end

                    drawTextFit(dl, tx, iy + D(9), right_edge, Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), entry.item._u8_name)
                    local pw = Dependencies.imgui.CalcTextSize(entry.item._u8_price_icon).x
                    dl:AddText(Dependencies.imgui.ImVec2(tx, iy + D(34)), Dependencies.imgui.ColorConvertFloat4ToU32(b_fg), entry.item._u8_price_icon)
                    drawTextFit(dl, tx + pw + D(6), iy + D(34), avg_x, Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), entry.item._u8_qty)
                end
                Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(start_pos.x, start_pos.y + #merged_items * step))
                Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(r_items_w, D(8)))
            end
            dl:PopClipRect()
        end
        Dependencies.imgui.EndChild()
        Dependencies.imgui.PopStyleColor()

        Dependencies.imgui.PopFont()
    end
end

function renderArbitrageTab(list_x, list_w, content_y, content_h, scroll_w, current_search_str, io, dl)
    local pad_y = D(10)
    local box_y = content_y + pad_y
    local box_h = content_h - pad_y * 2

    if not isTokenVerified() then
        drawCenteredStateCard("ArbNoKey", list_x, box_y, list_w, box_h, "key", THEME.accent_primary,
            "Требуется привязка ключа", nil,
            "Ввести ключ", THEME.accent_primary, function() UI.active_tab = 6 end)
        return
    end

    if not isVerifiedVip() then
        drawCenteredStateCard("ArbNoVip", list_x, box_y, list_w, box_h, "crown", THEME.accent_warning,
            "Доступно только с VIP статусом",
            "Оформите VIP в боте @rdnMarket_bot для доступа к Арбитражу.",
            "Скопировать ссылку на бота", THEME.accent_warning, function()
                pcall(setClipboardText, "https://t.me/rdnMarket_bot")
                sampAddChatMessage("{5CB85C}[RMarket] {FFFFFF}Ссылка на бота скопирована: https://t.me/rdnMarket_bot", -1)
            end)
        return
    end

    if isItemDbEmpty() and UI.caches_loaded then
        drawCenteredStateCard("ArbNoDB", list_x, box_y, list_w, box_h, "cloud_arrow_down", THEME.accent_primary,
            "База предметов не скачана", nil,
            not State.is_downloading_db and "Скачать базу предметов" or nil, THEME.accent_success,
            function() api_CheckAndDownloadItemsDB(true) end)
        return
    end

    local filtered_arbs = {}
    for _, arb in ipairs(StateArbitrage.list) do
        if not isArbitrageBlacklisted(arb.name) then
            local match = (current_search_str == "")
                or to_lower(arb.name):find(current_search_str, 1, true)
                or to_lower(arb.seller_nick):find(current_search_str, 1, true)
                or to_lower(arb.buyer_nick):find(current_search_str, 1, true)
            if match then
                filtered_arbs[#filtered_arbs + 1] = arb
            end
        end
    end

    local seg_w = list_w
    local seg_h = Touch(50)
    local seg_y = box_y
    local half_w = seg_w / 2
    dl:AddRectFilled(Dependencies.imgui.ImVec2(list_x, seg_y), Dependencies.imgui.ImVec2(list_x + seg_w, seg_y + seg_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_tertiary), D(10))
    dl:AddRect(Dependencies.imgui.ImVec2(list_x, seg_y), Dependencies.imgui.ImVec2(list_x + seg_w, seg_y + seg_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(10), 15, D(1.2))

    local function drawArbSeg(id, label, icon, is_left)
        local bx = is_left and list_x or (list_x + half_w)
        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(bx, seg_y))
        if Dependencies.imgui.InvisibleButton("##arb_seg_" .. id, Dependencies.imgui.ImVec2(half_w, seg_h)) then
            StateArbitrage.sub_tab = id
        end
        local sel = StateArbitrage.sub_tab == id
        local accent = id == 1 and THEME.accent_success or THEME.accent_danger
        if sel then
            dl:AddRectFilled(Dependencies.imgui.ImVec2(bx + D(4), seg_y + D(4)), Dependencies.imgui.ImVec2(bx + half_w - D(4), seg_y + seg_h - D(4)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(8))
            dl:AddRect(Dependencies.imgui.ImVec2(bx + D(4), seg_y + D(4)), Dependencies.imgui.ImVec2(bx + half_w - D(4), seg_y + seg_h - D(4)), Dependencies.imgui.ColorConvertFloat4ToU32(accent), D(8), 15, D(1.5))
        end
        Dependencies.imgui.PushFont(UI.font_fa)
        local isz = Dependencies.imgui.CalcTextSize(icon)
        Dependencies.imgui.PopFont()
        Dependencies.imgui.PushFont(UI.font_main)
        local tsz = Dependencies.imgui.CalcTextSize(Dependencies.u8(label))
        Dependencies.imgui.PopFont()
        local cw = isz.x + D(8) + tsz.x
        local cx = bx + (half_w - cw) / 2
        local col = sel and THEME.text_primary or THEME.text_secondary
        Dependencies.imgui.PushFont(UI.font_fa)
        dl:AddText(Dependencies.imgui.ImVec2(cx, seg_y + (seg_h - isz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(sel and accent or col), icon)
        Dependencies.imgui.PopFont()
        Dependencies.imgui.PushFont(UI.font_main)
        dl:AddText(Dependencies.imgui.ImVec2(cx + isz.x + D(8), seg_y + (seg_h - tsz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(col), Dependencies.u8(label))
        Dependencies.imgui.PopFont()
    end

    drawArbSeg(1, "Связки (" .. #filtered_arbs .. ")", Dependencies.fa('scale_balanced'), true)
    drawArbSeg(2, "Исключения (" .. #StateArbitrage.blacklist .. ")", Dependencies.fa('ban'), false)

    local ctrl_y = seg_y + seg_h + D(10)
    local ctrl_h = Touch(44)
    local ctrl_gap = D(10)
    local ref_w = Touch(140)
    local ctrl_w = (list_w - ref_w - ctrl_gap * 2) / 2

    local sort_labels = { "Сорт: Профит", "Сорт: ROI %", "Сорт: Кол-во" }
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(list_x, ctrl_y))
    if DrawStyledButton("##arb_sort_btn", Dependencies.u8(sort_labels[StateArbitrage.sort_mode] or "Сорт: Профит"), ctrl_w, ctrl_h, THEME.bg_secondary, Dependencies.fa('arrow_down_wide_short'), dl, THEME.text_primary, THEME.border) then
        StateArbitrage.sort_mode = (StateArbitrage.sort_mode % 3) + 1
        api_FetchArbitrage(true)
    end

    local tax_steps = { 0, 1, 3, 4, 8 }
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(list_x + ctrl_w + ctrl_gap, ctrl_y))
    if DrawStyledButton("##arb_tax_btn", Dependencies.u8("Комиссия: " .. tostring(StateArbitrage.tax_pct) .. "%"), ctrl_w, ctrl_h, THEME.bg_secondary, Dependencies.fa('percent'), dl, THEME.text_primary, THEME.border) then
        local next_tax = tax_steps[1]
        for idx, val in ipairs(tax_steps) do
            if val == StateArbitrage.tax_pct then
                next_tax = tax_steps[(idx % #tax_steps) + 1]
                break
            end
        end
        StateArbitrage.tax_pct = next_tax
        api_FetchArbitrage(true)
    end

    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(list_x + ctrl_w * 2 + ctrl_gap * 2, ctrl_y))
    if DrawStyledButton("##arb_ref_btn", Dependencies.u8"Обновить", ref_w, ctrl_h, THEME.accent_primary, Dependencies.fa('arrows_rotate'), dl) then
        api_FetchArbitrage(false)
    end

    local arb_list_y = ctrl_y + ctrl_h + D(12)
    local arb_list_h = math.max(D(100), (box_y + box_h) - arb_list_y)
    local a_delta = drawScrollZone("##scroll_arb", list_x + list_w + D(10), arb_list_y, scroll_w, arb_list_h, io, dl)

    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(list_x, arb_list_y))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.ChildBg, Dependencies.imgui.ImVec4(0, 0, 0, 0))
    if Dependencies.imgui.BeginChild("ArbitrageChild", Dependencies.imgui.ImVec2(list_w, arb_list_h), false, Dependencies.imgui.WindowFlags.NoScrollbar) then
        local c_pos = Dependencies.imgui.GetWindowPos()
        local c_size = Dependencies.imgui.GetWindowSize()
        dl:PushClipRect(c_pos, Dependencies.imgui.ImVec2(c_pos.x + c_size.x, c_pos.y + c_size.y), true)
        if a_delta ~= 0 then Dependencies.imgui.SetScrollY(Dependencies.imgui.GetScrollY() - a_delta) end
        Dependencies.imgui.PushFont(UI.font_main)

        if StateArbitrage.sub_tab == 2 then
            if #StateArbitrage.blacklist == 0 then
                Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(50)))
                CenterText(Dependencies.u8"Список исключений пуст.", THEME.text_secondary, list_w)
            else
                local card_h = D(78)
                local spacing = D(10)
                local clipper = Dependencies.imgui.ImGuiListClipper(#StateArbitrage.blacklist)
                while clipper:Step() do
                    for i = clipper.DisplayStart + 1, clipper.DisplayEnd do
                        local b_name = StateArbitrage.blacklist[i]
                        local cp = Dependencies.imgui.GetCursorScreenPos()
                        dl:AddRectFilled(cp, Dependencies.imgui.ImVec2(cp.x + list_w, cp.y + card_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(10))
                        dl:AddRect(cp, Dependencies.imgui.ImVec2(cp.x + list_w, cp.y + card_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(10), 15, D(1.2))
                        dl:AddRectFilled(cp, Dependencies.imgui.ImVec2(cp.x + D(6), cp.y + card_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_danger), D(10), 9)
                        local btn_w = Touch(120)
                        local btn_h = Touch(44)
                        local bx = cp.x + list_w - btn_w - D(12)
                        local by = cp.y + (card_h - btn_h) / 2
                        dl:PushClipRect(Dependencies.imgui.ImVec2(cp.x + D(18), cp.y), Dependencies.imgui.ImVec2(bx - D(10), cp.y + card_h), true)
                        dl:AddText(Dependencies.imgui.ImVec2(cp.x + D(18), cp.y + (card_h - Dependencies.imgui.GetFontSize()) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), Dependencies.u8(b_name))
                        dl:PopClipRect()
                        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(bx, by))
                        if DrawStyledButton("##arb_restore_" .. i, Dependencies.u8"ВЕРНУТЬ", btn_w, btn_h, THEME.accent_success, nil, dl) then
                            table.remove(StateArbitrage.blacklist, i)
                            saveJsonFile(UI.PATH_ARB_BLACKLIST, StateArbitrage.blacklist)
                        end
                        Dependencies.imgui.SetCursorScreenPos(cp)
                        Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(list_w, card_h + spacing))
                    end
                end
            end
        elseif StateArbitrage.is_loading then
            Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(50)))
            CenterText(Dependencies.u8"Загрузка арбитражных связок с сервера...", THEME.accent_primary, list_w)
        elseif #filtered_arbs == 0 then
            Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(50)))
            CenterText(Dependencies.u8"Подходящих связок не найдено. Нажмите «Обновить».", THEME.text_secondary, list_w)
        else
            local card_h = D(224)
            local spacing = D(14)
            local start_p = Dependencies.imgui.GetCursorScreenPos()
            local pad = D(14)
            local compact_card = list_w < D(460)
            local clipper = Dependencies.imgui.ImGuiListClipper(#filtered_arbs)
            while clipper:Step() do
                for i = clipper.DisplayStart + 1, clipper.DisplayEnd do
                    local arb = filtered_arbs[i]
                    local cy = start_p.y + (i - 1) * (card_h + spacing)
                    local cx = start_p.x
                    local inner_x = cx + D(18)
                    local inner_w = list_w - D(18) - pad

                    dl:AddRectFilled(Dependencies.imgui.ImVec2(cx, cy), Dependencies.imgui.ImVec2(cx + list_w, cy + card_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(10))
                    dl:AddRect(Dependencies.imgui.ImVec2(cx, cy), Dependencies.imgui.ImVec2(cx + list_w, cy + card_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(10), 15, D(1.4))
                    dl:AddRectFilled(Dependencies.imgui.ImVec2(cx, cy), Dependencies.imgui.ImVec2(cx + D(6), cy + card_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_success), D(10), 9)

                    local ban_sz = D(40)
                    local ban_x = cx + list_w - ban_sz - pad
                    local ban_y = cy + D(12)
                    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(ban_x, ban_y))
                    if Dependencies.imgui.InvisibleButton("##arb_ban_" .. i, Dependencies.imgui.ImVec2(ban_sz, ban_sz)) then
                        local clean_b = cleanItemName(stripItemMetadata(arb.name or ""))
                        local exists = false
                        for _, v in ipairs(StateArbitrage.blacklist) do
                            if v == clean_b then exists = true break end
                        end
                        if not exists and clean_b ~= "" then
                            table.insert(StateArbitrage.blacklist, clean_b)
                            saveJsonFile(UI.PATH_ARB_BLACKLIST, StateArbitrage.blacklist)
                            sampAddChatMessage("{F0AD4E}[RMarket] {FFFFFF}Товар скрыт из арбитража: " .. clean_b, -1)
                        end
                    end
                    local ban_bg = Dependencies.imgui.IsItemActive() and THEME.badge_sell_bg or THEME.bg_tertiary
                    dl:AddRectFilled(Dependencies.imgui.ImVec2(ban_x, ban_y), Dependencies.imgui.ImVec2(ban_x + ban_sz, ban_y + ban_sz), Dependencies.imgui.ColorConvertFloat4ToU32(ban_bg), D(8))
                    Dependencies.imgui.PushFont(UI.font_fa)
                    local b_ic = Dependencies.fa('ban')
                    local b_isz = Dependencies.imgui.CalcTextSize(b_ic)
                    dl:AddText(Dependencies.imgui.ImVec2(ban_x + (ban_sz - b_isz.x) / 2, ban_y + (ban_sz - b_isz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_danger), b_ic)
                    Dependencies.imgui.PopFont()

                    dl:PushClipRect(Dependencies.imgui.ImVec2(inner_x, cy + D(10)), Dependencies.imgui.ImVec2(ban_x - D(10), cy + D(40)), true)
                    dl:AddText(Dependencies.imgui.ImVec2(inner_x, cy + D(14)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), Dependencies.u8(arb.name))
                    dl:PopClipRect()

                    local prof_y = cy + D(46)
                    local prof_lbl = Dependencies.u8("Чистая прибыль: +")
                    local prof_lbl_w = Dependencies.imgui.CalcTextSize(prof_lbl).x
                    local roi_txt = Dependencies.u8(string.format("+%.1f%% ROI", arb.roi))
                    local roi_sz = Dependencies.imgui.CalcTextSize(roi_txt)
                    local roi_pad_x = D(10)
                    local roi_w = roi_sz.x + roi_pad_x * 2
                    local roi_h = D(24)
                    local roi_x = ban_x - roi_w - D(10)
                    dl:AddRectFilled(Dependencies.imgui.ImVec2(roi_x, prof_y - D(2)), Dependencies.imgui.ImVec2(roi_x + roi_w, prof_y - D(2) + roi_h), Dependencies.imgui.ColorConvertFloat4ToU32(Dependencies.imgui.ImVec4(THEME.accent_warning.x, THEME.accent_warning.y, THEME.accent_warning.z, 0.16)), D(6))
                    dl:AddText(Dependencies.imgui.ImVec2(roi_x + roi_pad_x, prof_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_warning), roi_txt)

                    dl:PushClipRect(Dependencies.imgui.ImVec2(inner_x, prof_y - D(2)), Dependencies.imgui.ImVec2(roi_x - D(8), prof_y + D(26)), true)
                    dl:AddText(Dependencies.imgui.ImVec2(inner_x, prof_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_success), prof_lbl)
                    drawMoney(dl, inner_x + prof_lbl_w, prof_y, arb.total_profit, THEME.accent_success)
                    dl:PopClipRect()

                    local sub_y = cy + D(74)
                    local sub_txt = Dependencies.u8(string.format("С 1 шт: +%s   |   Лимит: %d шт.   |   Комиссия: %d%%", formatMoney(arb.profit_one), arb.max_qty, arb.tax_pct or StateArbitrage.tax_pct))
                    dl:PushClipRect(Dependencies.imgui.ImVec2(inner_x, sub_y), Dependencies.imgui.ImVec2(cx + list_w - pad, sub_y + D(24)), true)
                    dl:AddText(Dependencies.imgui.ImVec2(inner_x, sub_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), sub_txt)
                    dl:PopClipRect()

                    local row_h = D(52)
                    local gps_w = D(compact_card and 112 or 136)
                    local gps_h = D(40)
                    local badge_w = D(compact_card and 74 or 86)
                    local badge_h = D(26)

                    local r1_y = cy + D(104)
                    dl:AddRectFilled(Dependencies.imgui.ImVec2(inner_x, r1_y), Dependencies.imgui.ImVec2(inner_x + inner_w, r1_y + row_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_card_alt), D(8))
                    dl:AddRect(Dependencies.imgui.ImVec2(inner_x, r1_y), Dependencies.imgui.ImVec2(inner_x + inner_w, r1_y + row_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(8), 15, D(1.1))

                    local b1_x = inner_x + D(8)
                    local b1_y = r1_y + (row_h - badge_h) / 2
                    dl:AddRectFilled(Dependencies.imgui.ImVec2(b1_x, b1_y), Dependencies.imgui.ImVec2(b1_x + badge_w, b1_y + badge_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.badge_buy_bg), D(6))
                    local tag1 = Dependencies.u8"КУПИТЬ"
                    local tag1_sz = Dependencies.imgui.CalcTextSize(tag1)
                    dl:AddText(Dependencies.imgui.ImVec2(b1_x + (badge_w - tag1_sz.x) / 2, b1_y + (badge_h - tag1_sz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_success), tag1)

                    local gps1_x = inner_x + inner_w - gps_w - D(6)
                    local gps1_y = r1_y + (row_h - gps_h) / 2
                    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(gps1_x, gps1_y))
                    if DrawStyledButton("##arb_gps_s_" .. i, Dependencies.u8"ПРОДАВЕЦ", gps_w, gps_h, THEME.accent_success, Dependencies.fa('location_dot'), dl) then
                        triggerShopGpsSearch(arb.seller_nick)
                    end

                    local s_info_x = b1_x + badge_w + D(10)
                    local s_txt = Dependencies.u8(string.format("%s  —  %s", arb.seller_nick, formatMoney(arb.buy_from_price)))
                    dl:PushClipRect(Dependencies.imgui.ImVec2(s_info_x, r1_y), Dependencies.imgui.ImVec2(gps1_x - D(8), r1_y + row_h), true)
                    dl:AddText(Dependencies.imgui.ImVec2(s_info_x, r1_y + (row_h - Dependencies.imgui.GetFontSize()) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), s_txt)
                    dl:PopClipRect()

                    local r2_y = r1_y + row_h + D(10)
                    dl:AddRectFilled(Dependencies.imgui.ImVec2(inner_x, r2_y), Dependencies.imgui.ImVec2(inner_x + inner_w, r2_y + row_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_card_alt), D(8))
                    dl:AddRect(Dependencies.imgui.ImVec2(inner_x, r2_y), Dependencies.imgui.ImVec2(inner_x + inner_w, r2_y + row_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(8), 15, D(1.1))

                    local b2_x = inner_x + D(8)
                    local b2_y = r2_y + (row_h - badge_h) / 2
                    dl:AddRectFilled(Dependencies.imgui.ImVec2(b2_x, b2_y), Dependencies.imgui.ImVec2(b2_x + badge_w, b2_y + badge_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.badge_info_bg), D(6))
                    local tag2 = Dependencies.u8"СДАТЬ"
                    local tag2_sz = Dependencies.imgui.CalcTextSize(tag2)
                    dl:AddText(Dependencies.imgui.ImVec2(b2_x + (badge_w - tag2_sz.x) / 2, b2_y + (badge_h - tag2_sz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_primary), tag2)

                    local gps2_x = inner_x + inner_w - gps_w - D(6)
                    local gps2_y = r2_y + (row_h - gps_h) / 2
                    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(gps2_x, gps2_y))
                    if DrawStyledButton("##arb_gps_b_" .. i, Dependencies.u8"СКУПЩИК", gps_w, gps_h, THEME.accent_primary, Dependencies.fa('location_dot'), dl) then
                        triggerShopGpsSearch(arb.buyer_nick)
                    end

                    local b_info_x = b2_x + badge_w + D(10)
                    local b_txt = Dependencies.u8(string.format("%s  —  %s (на руки %s)", arb.buyer_nick, formatMoney(arb.sell_to_price), formatMoney(arb.net_received)))
                    dl:PushClipRect(Dependencies.imgui.ImVec2(b_info_x, r2_y), Dependencies.imgui.ImVec2(gps2_x - D(8), r2_y + row_h), true)
                    dl:AddText(Dependencies.imgui.ImVec2(b_info_x, r2_y + (row_h - Dependencies.imgui.GetFontSize()) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), b_txt)
                    dl:PopClipRect()
                end
            end
            Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, #filtered_arbs * (card_h + spacing) + D(12)))
        end
        Dependencies.imgui.PopFont()
        dl:PopClipRect()
    end
    Dependencies.imgui.EndChild()
    Dependencies.imgui.PopStyleColor()
end

function HttpManager.drawRegionSettings(width, dl)
    local imgui = Dependencies.imgui
    local u8 = Dependencies.u8
    imgui.TextColored(THEME.accent_primary, u8"ПОДКЛЮЧЕНИЕ К API")
    HttpManager.probeRegions(false)
    for _, region in ipairs({"nl", "ru"}) do
        local selected = Settings.api_region == region
        local pending = HttpManager._region_pending == region
        local label = region == "ru" and "Россия - Москва" or "Нидерланды"
        if selected then label = label .. " (выбран)" end
        if pending then label = label .. " (ожидание)" end
        if DrawStyledButton("##api_region_" .. region, u8(label), width, Touch(52),
            selected and THEME.accent_primary or THEME.bg_tertiary, nil, dl, nil, selected and nil or THEME.border) then
            HttpManager.selectRegion(region)
        end
        local probe = HttpManager._region_status[region]
        local srv_short = region == "ru" and "Москва" or "Нидерланды"
        local status, color = srv_short .. ": не проверен", THEME.text_secondary
        if probe.pending then status = srv_short .. ": проверка..."
        elseif probe.ok == true then status, color = srv_short .. ": доступен", THEME.accent_success
        elseif probe.ok == false then
            status, color = srv_short .. ": недоступен", THEME.accent_danger
            if probe.message and probe.message:match("^HTTP %d+$") then status = status .. " (" .. probe.message .. ")" end
        end
        imgui.TextColored(color, u8(status))
    end
    if DrawStyledButton("##api_region_probe", u8"ПРОВЕРИТЬ ОБА API", width, Touch(52),
        THEME.bg_tertiary, nil, dl, THEME.text_primary, THEME.border) then HttpManager.probeRegions(true) end
    if HttpManager._region_pending then
        imgui.TextWrapped(u8"Смена сервера после завершения текущих запросов.")
    end
    imgui.Dummy(imgui.ImVec2(0, D(24)))
end

local function renderUpdateModal(sw, sh)
    if not UI.show_update_window[0] then return end
    local m_w = math.min(sw - D(32), D(480))
    Dependencies.imgui.SetNextWindowPos(Dependencies.imgui.ImVec2(sw / 2, sh / 2), Dependencies.imgui.Cond.Always, Dependencies.imgui.ImVec2(0.5, 0.5))
    Dependencies.imgui.SetNextWindowSize(Dependencies.imgui.ImVec2(m_w, -1), Dependencies.imgui.Cond.Always)
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.WindowBg, THEME.bg_secondary)
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Border, THEME.accent_primary)
    Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowRounding, D(16))
    Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowBorderSize, 2.0)
    Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.WindowPadding, Dependencies.imgui.ImVec2(0, 0))
    local update_modal_flags = Dependencies.imgui.WindowFlags.NoTitleBar + Dependencies.imgui.WindowFlags.NoResize
        + Dependencies.imgui.WindowFlags.NoMove + Dependencies.imgui.WindowFlags.AlwaysAutoResize
        + Dependencies.imgui.WindowFlags.NoScrollbar + Dependencies.imgui.WindowFlags.NoScrollWithMouse
    if Dependencies.imgui.Begin("##UpdateModal", UI.show_update_window, update_modal_flags) then
        local p = Dependencies.imgui.GetCursorScreenPos()
        local dl = Dependencies.imgui.GetWindowDrawList()
        local cur_y = p.y + D(24)

        Dependencies.imgui.PushFont(UI.font_fa_large)
        local brand_ic = Dependencies.fa('store')
        local ic_sz = Dependencies.imgui.CalcTextSize(brand_ic)
        Dependencies.imgui.PopFont()

        Dependencies.imgui.PushFont(UI.font_main)
        local brand_txt = " RMARKET"
        local txt_sz = Dependencies.imgui.CalcTextSize(brand_txt)
        local brand_x = p.x + (m_w - (ic_sz.x + txt_sz.x)) / 2

        Dependencies.imgui.PushFont(UI.font_fa_large)
        dl:AddText(Dependencies.imgui.ImVec2(brand_x, cur_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_primary), brand_ic)
        Dependencies.imgui.PopFont()
        dl:AddText(Dependencies.imgui.ImVec2(brand_x + ic_sz.x, cur_y + (ic_sz.y - txt_sz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), brand_txt)

        cur_y = cur_y + ic_sz.y + D(16)
        dl:AddLine(Dependencies.imgui.ImVec2(p.x, cur_y), Dependencies.imgui.ImVec2(p.x + m_w, cur_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(1.5))
        cur_y = cur_y + D(18)

        local t_str = Dependencies.u8"ДОСТУПНО ОБНОВЛЕНИЕ"
        local t_sz = Dependencies.imgui.CalcTextSize(t_str)
        dl:AddText(Dependencies.imgui.ImVec2(p.x + (m_w - t_sz.x) / 2, cur_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), t_str)
        cur_y = cur_y + t_sz.y + D(8)

        local v_str = Dependencies.u8("Новая версия: " .. State.update.version)
        local v_sz = Dependencies.imgui.CalcTextSize(v_str)
        dl:AddText(Dependencies.imgui.ImVec2(p.x + (m_w - v_sz.x) / 2, cur_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_success), v_str)
        cur_y = cur_y + v_sz.y + D(24)

        Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, cur_y - p.y))
        local btn_y = Dependencies.imgui.GetCursorScreenPos().y
        local btn_w = (m_w - D(48)) / 2
        local btn_h = Touch(50)

        if drawUpdateButton("##btn_upd_later", "ПОЗЖЕ", Dependencies.fa('clock'), p.x + D(16), btn_y, btn_w, THEME.bg_tertiary, btn_h, dl) then
            UI.show_update_window[0] = false
        end
        if drawUpdateButton("##btn_upd_now", "ОБНОВИТЬ", Dependencies.fa('download'), p.x + D(32) + btn_w, btn_y, btn_w, THEME.accent_success, btn_h, dl) then
            UI.show_update_window[0] = false
            sampAddChatMessage("{F0AD4E}[RMarket] {FFFFFF}Начинаю загрузку обновления...", -1)
            downloadScriptUpdate(State.update.url, thisScript().path, function(success, reason)
                if success then
                    sampAddChatMessage("{5CB85C}[RMarket] {FFFFFF}Обновление успешно загружено! Скрипт перезапускается...", -1)
                    thisScript():reload()
                else
                    sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Ошибка при скачивании: " .. tostring(reason), -1)
                end
            end)
        end

        Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, btn_h + D(12)))
        Dependencies.imgui.PopFont()
    end
    Dependencies.imgui.End()
    Dependencies.imgui.PopStyleVar(3)
    Dependencies.imgui.PopStyleColor(2)
end

local function renderFloatingButton(sw, sh)
    local btn_w = math.min(sw - D(24), Touch(240))
    local btn_h = Touch(58)
    local padding = D(12)
    local win_w, win_h = btn_w + padding * 2, btn_h + padding * 2

    if Settings.rm_btn_x == nil then Settings.rm_btn_x = sw - win_w - 10 end
    if Settings.rm_btn_y == nil then Settings.rm_btn_y = sh / 2 - win_h / 2 end
    Settings.rm_btn_x = math.max(0, math.min(Settings.rm_btn_x, sw - win_w))
    Settings.rm_btn_y = math.max(0, math.min(Settings.rm_btn_y, sh - win_h))

    if not (Settings.show_float_btn and not (UI.hud005 and UI.hud005.ready)) then return end

    Dependencies.imgui.SetNextWindowPos(Dependencies.imgui.ImVec2(Settings.rm_btn_x, Settings.rm_btn_y), Dependencies.imgui.Cond.Always)
    Dependencies.imgui.SetNextWindowSize(Dependencies.imgui.ImVec2(win_w, win_h), Dependencies.imgui.Cond.Always)
    Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowRounding, btn_h / 2)
    Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.WindowPadding, Dependencies.imgui.ImVec2(0, 0))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.WindowBg, Dependencies.imgui.ImVec4(0, 0, 0, 0))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Border, Dependencies.imgui.ImVec4(0, 0, 0, 0))
    Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowBorderSize, 0.0)

    if Dependencies.imgui.Begin("##RMFloatingBtn", nil, Dependencies.imgui.WindowFlags.NoTitleBar + Dependencies.imgui.WindowFlags.NoResize + Dependencies.imgui.WindowFlags.NoSavedSettings + Dependencies.imgui.WindowFlags.NoBackground) then
        local dl = Dependencies.imgui.GetWindowDrawList()
        local p = Dependencies.imgui.GetWindowPos()
        local c_x_start = p.x + padding
        local c_y_start = p.y + padding

        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(c_x_start, c_y_start))
        local clicked = Dependencies.imgui.InvisibleButton("##rm_float_click", Dependencies.imgui.ImVec2(btn_w, btn_h))
        local is_active = Dependencies.imgui.IsItemActive()
        local is_hov = Dependencies.imgui.IsItemHovered()

        if is_active and Dependencies.imgui.IsMouseDragging(0, -1.0) then
            UI.float_btn_dragged = true
            local delta = Dependencies.imgui.GetMouseDragDelta(0, -1.0)
            Settings.rm_btn_x = Settings.rm_btn_x + delta.x
            Settings.rm_btn_y = Settings.rm_btn_y + delta.y
            Dependencies.imgui.ResetMouseDragDelta(0)
            saveJsonFile(UI.PATH_SETTINGS, Settings)
        end
        if clicked then
            if not UI.float_btn_dragged then UI.win_state[0] = not UI.win_state[0] end
            UI.float_btn_dragged = false
        elseif Dependencies.imgui.IsMouseReleased(0) then
            UI.float_btn_dragged = false
        end

        local r = btn_h / 2
        local scale = is_active and 0.95 or 1.0
        local dw = (btn_w - (btn_w * scale)) / 2
        local dh = (btn_h - (btn_h * scale)) / 2
        local base_p = Dependencies.imgui.ImVec2(c_x_start + dw, c_y_start + dh)
        local base_sz = Dependencies.imgui.ImVec2(c_x_start + btn_w - dw, c_y_start + btn_h - dh)

        dl:AddRectFilled(base_p, base_sz, Dependencies.imgui.ColorConvertFloat4ToU32(Dependencies.imgui.ImVec4(THEME.bg_secondary.x, THEME.bg_secondary.y, THEME.bg_secondary.z, 0.96)), r)
        dl:AddRect(base_p, base_sz, Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_primary), r, 15, D(2.0))
        if is_hov then
            dl:AddRectFilled(base_p, base_sz, Dependencies.imgui.ColorConvertFloat4ToU32(THEME.badge_info_bg), r)
        end

        Dependencies.imgui.PushFont(UI.font_fa_large)
        local icon = Dependencies.fa('store')
        local isz = Dependencies.imgui.CalcTextSize(icon)
        Dependencies.imgui.PopFont()
        Dependencies.imgui.PushFont(UI.font_main)
        local txt = Dependencies.u8"RMARKET"
        local tsz = Dependencies.imgui.CalcTextSize(txt)
        Dependencies.imgui.PopFont()

        local cx = base_p.x + (btn_w * scale - (isz.x + D(12) + tsz.x)) / 2
        Dependencies.imgui.PushFont(UI.font_fa_large)
        dl:AddText(Dependencies.imgui.ImVec2(cx, base_p.y + (btn_h * scale - isz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_primary), icon)
        Dependencies.imgui.PopFont()
        Dependencies.imgui.PushFont(UI.font_main)
        dl:AddText(Dependencies.imgui.ImVec2(cx + isz.x + D(12), base_p.y + (btn_h * scale - tsz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), txt)
        Dependencies.imgui.PopFont()
    end
    Dependencies.imgui.End()
    Dependencies.imgui.PopStyleVar(3)
    Dependencies.imgui.PopStyleColor(2)
end

local function renderOperationModal(sw, sh)
    local mod_w, mod_h = math.min(sw - D(32), D(460)), math.min(sh - D(32), D(320))
    Dependencies.imgui.SetNextWindowPos(Dependencies.imgui.ImVec2(sw / 2, sh / 2), Dependencies.imgui.Cond.Always, Dependencies.imgui.ImVec2(0.5, 0.5))
    Dependencies.imgui.SetNextWindowSize(Dependencies.imgui.ImVec2(mod_w, mod_h), Dependencies.imgui.Cond.Always)

    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.WindowBg, Dependencies.imgui.ImVec4(THEME.bg_secondary.x, THEME.bg_secondary.y, THEME.bg_secondary.z, 0.99))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Border, THEME.accent_primary)
    Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowRounding, D(16))
    Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowBorderSize, 2.0)
    Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.WindowPadding, Dependencies.imgui.ImVec2(0, 0))
    local scanning_modal_flags = Dependencies.imgui.WindowFlags.NoTitleBar + Dependencies.imgui.WindowFlags.NoResize
        + Dependencies.imgui.WindowFlags.NoMove + Dependencies.imgui.WindowFlags.NoScrollbar
        + Dependencies.imgui.WindowFlags.NoScrollWithMouse
    if Dependencies.imgui.Begin("##ScanningModal", nil, scanning_modal_flags) then
        local p = Dependencies.imgui.GetCursorScreenPos()
        local dl = Dependencies.imgui.GetWindowDrawList()
        local title, subtitle = "", ""
        local icon = Dependencies.fa('spinner')
        local is_waiting = false
        local items_count = 0
        local accent_color = THEME.accent_primary

        if State.inventory_scan.active then
            accent_color = THEME.accent_success
            icon = Dependencies.fa('box_open')
            items_count = #UI.inv_items
            if State.inventory_scan.stage == "waiting_user" then
                title = Dependencies.u8"Ожидание инвентаря"
                subtitle = Dependencies.u8"Откройте инвентарь или\nвведите /rec для точного кол-ва"
                is_waiting = true
            elseif State.inventory_scan.stage == "settings" then
                title = Dependencies.u8"Настройка инвентаря"
                subtitle = Dependencies.u8"Подготовка интерфейса CEF..."
            elseif State.inventory_scan.stage == "parsing" then
                title = Dependencies.u8"Чтение предметов"
                subtitle = Dependencies.u8"Сбор данных... Не закрывайте окно"
            end
        elseif State.selling.active then
            icon = Dependencies.fa('paper_plane')
            items_count = State.selling.total
            if State.selling.stage == 'waiting_dialog' then
                title = Dependencies.u8"Ожидание лавки"
                subtitle = Dependencies.u8"Откройте диалоговое окно лавки"
                is_waiting = true
            elseif State.selling.stage == 'waiting_cef_data' then
                title = Dependencies.u8"Загрузка инвентаря"
                subtitle = Dependencies.u8"Ожидание интерфейса лавки..."
            elseif State.selling.stage == 'waiting_input' or State.selling.stage == 'waiting_confirm' or State.selling.stage == 'running' or State.selling.stage == 'cooldown' then
                title = Dependencies.u8"Выставление товаров"
                local cur_name = State.selling.current_item and Dependencies.u8(State.selling.current_item.name) or Dependencies.u8"Товар"
                subtitle = string.format(Dependencies.u8"Товар (%d из %d):\n%s", State.selling.current_idx, State.selling.total, cur_name)
            elseif State.selling.stage == 'closing' then
                title = Dependencies.u8"Завершение"
                subtitle = Dependencies.u8"Закрываем окна..."
            end
        elseif State.buying.active then
            icon = Dependencies.fa('cart_arrow_down')
            items_count = State.buying.total
            if State.buying.stage == 'waiting_dialog' then
                title = Dependencies.u8"Ожидание лавки"
                subtitle = Dependencies.u8"Откройте диалоговое окно лавки"
                is_waiting = true
            elseif State.buying.stage == 'closing' then
                title = Dependencies.u8"Завершение"
                subtitle = Dependencies.u8"Закрываем окна..."
            else
                title = Dependencies.u8"Скупка товаров"
                local cur_name = State.buying.current_item and Dependencies.u8(State.buying.current_item.name) or Dependencies.u8"Товар"
                subtitle = string.format(Dependencies.u8"Товар (%d из %d):\n%s", State.buying.current_idx, State.buying.total, cur_name)
            end
        elseif State.shop_copy.active then
            icon = Dependencies.fa('copy')
            accent_color = State.shop_copy.kind == "sell" and THEME.accent_success or THEME.accent_primary
            local captured = 0
            for _, v in pairs(State.shop_copy.slots) do
                if type(v) == "table" then captured = captured + 1 end
            end
            items_count = captured
            if State.shop_copy.opened then
                title = Dependencies.u8"Чтение лавки"
                subtitle = Dependencies.u8"Копируем товары без пропусков..."
                is_waiting = false
            else
                title = Dependencies.u8"Ожидание чужой лавки"
                subtitle = Dependencies.u8(State.shop_copy.kind == "sell" and "Откройте чужую продажу (Купить)" or "Откройте чужую скупку (Продать)")
                is_waiting = true
            end
        end

        local icon_sz = D(56)
        local center_icon = Dependencies.imgui.ImVec2(p.x + mod_w / 2, p.y + D(48))
        dl:AddCircleFilled(center_icon, icon_sz / 2, Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_tertiary))

        if is_waiting then
            local pulse = (math.sin(os.clock() * 5) + 1) * 0.5
            local radius = (icon_sz / 2) + (pulse * 10)
            dl:AddCircle(center_icon, radius, Dependencies.imgui.ColorConvertFloat4ToU32(Dependencies.imgui.ImVec4(accent_color.x, accent_color.y, accent_color.z, 0.5 - pulse * 0.5)), 32, 2.0)
        else
            local t = os.clock() * 3
            dl:PathArcTo(center_icon, (icon_sz / 2) + 6, t, t + math.pi * 1.2, 32)
            dl:PathStroke(Dependencies.imgui.ColorConvertFloat4ToU32(accent_color), false, 4.0)
        end

        Dependencies.imgui.PushFont(UI.font_fa_large)
        local isz = Dependencies.imgui.CalcTextSize(icon)
        dl:AddText(Dependencies.imgui.ImVec2(center_icon.x - isz.x / 2, center_icon.y - isz.y / 2), Dependencies.imgui.ColorConvertFloat4ToU32(accent_color), icon)
        Dependencies.imgui.PopFont()

        Dependencies.imgui.PushFont(UI.font_main)
        local title_y = drawCenteredText(title, p.y + D(96), THEME.text_primary, p, mod_w)
        local sub_y = drawCenteredText(subtitle, title_y + D(4), THEME.text_secondary, p, mod_w)

        if items_count > 0 then
            local badge_txt = Dependencies.u8"Найдено товаров: " .. items_count
            local bsz = Dependencies.imgui.CalcTextSize(badge_txt)
            local bx = p.x + (mod_w - (bsz.x + D(24))) / 2
            local by = sub_y + D(8)
            dl:AddRectFilled(Dependencies.imgui.ImVec2(bx, by), Dependencies.imgui.ImVec2(bx + bsz.x + D(24), by + bsz.y + D(12)), Dependencies.imgui.ColorConvertFloat4ToU32(Dependencies.imgui.ImVec4(accent_color.x, accent_color.y, accent_color.z, 0.16)), D(8))
            dl:AddText(Dependencies.imgui.ImVec2(bx + D(12), by + D(6)), Dependencies.imgui.ColorConvertFloat4ToU32(accent_color), badge_txt)
        end
        Dependencies.imgui.PopFont()

        local btn_h = Touch(50)
        local btn_w = mod_w - D(32)
        local btn_y = p.y + mod_h - btn_h - D(16)
        local btn_x = p.x + D(16)
        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(btn_x, btn_y))
        if DrawStyledButton("##cancel_scan", Dependencies.u8"ОТМЕНИТЬ ОПЕРАЦИЮ", btn_w, btn_h, THEME.badge_sell_bg, Dependencies.fa('xmark'), dl, THEME.accent_danger, THEME.accent_danger) then
            UI.force_alt_sync_frames = 0
            State.inventory_scan.active = false
            State.inventory_scan.stage = ""
            State.selling.active = false
            State.selling.stage = "cancelled"
            State.selling.current_item = nil
            State.buying.active = false
            State.buying.stage = "cancelled"
            State.buying.current_item = nil
            State.shop_copy.active = false
            State.shop_copy.slots = {}
            State.shop_copy.opened = false
            UI.win_state[0] = true
        end
    end
    Dependencies.imgui.End()
    Dependencies.imgui.PopStyleVar(3)
    Dependencies.imgui.PopStyleColor(2)
end

local function renderCfgModal(p, win_w, win_h, dl)
    dl:AddRectFilled(p, Dependencies.imgui.ImVec2(p.x + win_w, p.y + win_h), Dependencies.imgui.ColorConvertFloat4ToU32(Dependencies.imgui.ImVec4(0.05, 0.07, 0.10, 0.65)), D(14))

    local m_w = math.min(win_w * 0.92, D(640))
    local m_h = math.min(win_h * 0.90, D(640))
    local m_x = p.x + (win_w - m_w) / 2
    local m_y = p.y + (win_h - m_h) / 2

    dl:AddRectFilled(Dependencies.imgui.ImVec2(m_x, m_y), Dependencies.imgui.ImVec2(m_x + m_w, m_y + m_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(14))
    dl:AddRect(Dependencies.imgui.ImVec2(m_x, m_y), Dependencies.imgui.ImVec2(m_x + m_w, m_y + m_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(14), 15, D(1.8))

    local cur_y = m_y + D(18)
    Dependencies.imgui.PushFont(UI.font_fa_large)
    dl:AddText(Dependencies.imgui.ImVec2(m_x + D(24), cur_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_primary), Dependencies.fa('sliders'))
    Dependencies.imgui.PopFont()

    Dependencies.imgui.PushFont(UI.font_main)
    dl:AddText(Dependencies.imgui.ImVec2(m_x + D(62), cur_y + D(4)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), Dependencies.u8"Настройка товара")
    cur_y = cur_y + D(40)
    dl:AddLine(Dependencies.imgui.ImVec2(m_x, cur_y), Dependencies.imgui.ImVec2(m_x + m_w, cur_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(1.2))

    cur_y = cur_y + D(14)
    local item_name = Dependencies.u8(cfg_modal.item.name)
    local n_sz = Dependencies.imgui.CalcTextSize(item_name)
    dl:AddText(Dependencies.imgui.ImVec2(m_x + (m_w - n_sz.x) / 2, cur_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_primary), item_name)

    cur_y = cur_y + D(28)
    local average_price
    if UI.average_prices then
        local clean_k = cleanItemName(cfg_modal.item.name)
        local price_info = UI.average_prices[clean_k]
        if not price_info then
            local normalized_name = to_lower(clean_k)
            for saved_name, saved_prices in pairs(UI.average_prices) do
                if to_lower(cleanItemName(saved_name)) == normalized_name then
                    price_info = saved_prices
                    break
                end
            end
        end
        if price_info then
            local p_val = cfg_modal.is_sell and price_info.sell or price_info.buy
            if p_val and p_val > 0 then average_price = p_val end
        end
    end
    local average_label = Dependencies.u8"Средняя цена: "
    if average_price then
        local label_width = Dependencies.imgui.CalcTextSize(average_label).x
        local total_width = label_width + measureMoney(average_price)
        local average_x = m_x + (m_w - total_width) / 2
        dl:AddText(Dependencies.imgui.ImVec2(average_x, cur_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), average_label)
        drawMoney(dl, average_x + label_width, cur_y, average_price, THEME.accent_success)
    else
        local average_text = average_label .. Dependencies.u8"Нет данных"
        local average_size = Dependencies.imgui.CalcTextSize(average_text)
        dl:AddText(Dependencies.imgui.ImVec2(m_x + (m_w - average_size.x) / 2, cur_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), average_text)
    end

    cur_y = cur_y + D(30)
    local input_w = m_w - D(48)
    local input_x = m_x + D(24)

    local price_label = Dependencies.u8"Цена за 1 шт."
    local price_label_width = Dependencies.imgui.CalcTextSize(price_label).x
    dl:AddText(Dependencies.imgui.ImVec2(input_x + D(4), cur_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), price_label)
    Dependencies.imgui.PushFont(UI.font_fa)
    local currency_icon = getCurrencyIcon()
    local currency_icon_size = Dependencies.imgui.CalcTextSize(currency_icon)
    dl:AddText(Dependencies.imgui.ImVec2(input_x + D(4) + price_label_width + D(6), cur_y + (Dependencies.imgui.GetFontSize() - currency_icon_size.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_success), currency_icon)
    Dependencies.imgui.PopFont()
    cur_y = cur_y + D(26)
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(input_x, cur_y))
    Dependencies.imgui.SetNextItemWidth(input_w)

    Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.FramePadding, Dependencies.imgui.ImVec2(D(14), D(14)))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.FrameBg, THEME.bg_tertiary)
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Text, THEME.text_primary)
    Dependencies.imgui.InputText("##cfg_price", cfg_modal.buf_price, 32, Dependencies.imgui.InputTextFlags.CharsDecimal)

    cur_y = cur_y + D(68)
    local amt_label = cfg_modal.is_sell and Dependencies.u8"Количество:" or Dependencies.u8"Кол-во / Цвет (если аксессуар):"
    dl:AddText(Dependencies.imgui.ImVec2(input_x + D(4), cur_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), amt_label)
    cur_y = cur_y + D(26)
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(input_x, cur_y))

    if cfg_modal.is_sell then
        local max_btn_w = Touch(92)
        local inp_w = input_w - max_btn_w - D(12)
        if cfg_modal.auto_max then
            dl:AddRectFilled(Dependencies.imgui.ImVec2(input_x, cur_y), Dependencies.imgui.ImVec2(input_x + inp_w, cur_y + Touch(52)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_tertiary), D(8))
            local txt = Dependencies.u8"Все доступные"
            local sz = Dependencies.imgui.CalcTextSize(txt)
            dl:AddText(Dependencies.imgui.ImVec2(input_x + (inp_w - sz.x) / 2, cur_y + (Touch(52) - sz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), txt)
        else
            Dependencies.imgui.SetNextItemWidth(inp_w)
            Dependencies.imgui.InputText("##cfg_amount", cfg_modal.buf_amount, 32, Dependencies.imgui.InputTextFlags.CharsDecimal)
        end

        local max_x = input_x + inp_w + D(12)
        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(max_x, cur_y))
        if DrawStyledButton("##btn_max", "MAX", max_btn_w, Touch(52), cfg_modal.auto_max and THEME.accent_success or THEME.bg_tertiary, nil, dl, nil, cfg_modal.auto_max and nil or THEME.border) then
            cfg_modal.auto_max = not cfg_modal.auto_max
        end
    else
        Dependencies.imgui.SetNextItemWidth(input_w)
        Dependencies.imgui.InputText("##cfg_amount", cfg_modal.buf_amount, 32, Dependencies.imgui.InputTextFlags.CharsDecimal)
    end

    Dependencies.imgui.PopStyleColor(2)
    Dependencies.imgui.PopStyleVar()
    Dependencies.imgui.PopFont()

    local btn_h = Touch(52)
    local btn_gap = D(10)
    local btn_y_1 = m_y + m_h - (btn_h * 2) - btn_gap - D(18)
    local btn_y_2 = m_y + m_h - btn_h - D(18)

    if drawModalButton("##m_save", "СОХРАНИТЬ", Dependencies.fa('check'), input_x, btn_y_1, input_w, THEME.accent_success, btn_h, dl) then
        local new_price = tonumber(Dependencies.ffi.string(cfg_modal.buf_price)) or 1000
        local new_amount = tonumber(Dependencies.ffi.string(cfg_modal.buf_amount)) or 1
        cfg_modal.target_table[cfg_modal.index].price = new_price
        cfg_modal.target_table[cfg_modal.index].amount = new_amount
        if cfg_modal.is_sell then cfg_modal.target_table[cfg_modal.index].auto_max = cfg_modal.auto_max end
        if cfg_modal.is_sell then saveJsonFile(UI.PATH_CFG_SELL, UI.config_sell) else saveJsonFile(UI.PATH_CFG_BUY, UI.config_buy) end
        triggerCloudSync()
        cfg_modal.active = false
    end

    local sub_w = (input_w - btn_gap) / 2
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(input_x, btn_y_2))
    if DrawStyledButton("##m_cancel", Dependencies.u8"ОТМЕНА", sub_w, btn_h, THEME.bg_tertiary, Dependencies.fa('xmark'), dl, THEME.text_primary, THEME.border) then
        cfg_modal.active = false
    end
    if drawModalButton("##m_del", "УДАЛИТЬ", Dependencies.fa('trash'), input_x + sub_w + btn_gap, btn_y_2, sub_w, THEME.accent_danger, btn_h, dl) then
        local deleted_copy = {}
        for k, v in pairs(cfg_modal.target_table[cfg_modal.index]) do deleted_copy[k] = v end
        table.insert(UI.undo_stack, { list = cfg_modal.is_sell and "sell" or "buy", index = cfg_modal.index, item = deleted_copy })
        UI.undo_timer = os.clock() + 5.0
        table.remove(cfg_modal.target_table, cfg_modal.index)
        if cfg_modal.is_sell then saveJsonFile(UI.PATH_CFG_SELL, UI.config_sell) else saveJsonFile(UI.PATH_CFG_BUY, UI.config_buy) end
        cfg_modal.active = false
    end
end

local function renderMainHeader(p, win_w, header_h, dl)
    local pad_x = D(20)
    dl:AddRectFilled(p, Dependencies.imgui.ImVec2(p.x + win_w, p.y + header_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(14), 1 + 2)
    dl:AddLine(Dependencies.imgui.ImVec2(p.x, p.y + header_h), Dependencies.imgui.ImVec2(p.x + win_w, p.y + header_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(1.2))

    local ic_box = D(36)
    local ic_x = p.x + pad_x
    local ic_y = p.y + (header_h - ic_box) / 2
    dl:AddRectFilled(Dependencies.imgui.ImVec2(ic_x, ic_y), Dependencies.imgui.ImVec2(ic_x + ic_box, ic_y + ic_box), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.badge_info_bg), D(8))
    Dependencies.imgui.PushFont(UI.font_fa)
    local st_ic = Dependencies.fa('store')
    local st_sz = Dependencies.imgui.CalcTextSize(st_ic)
    dl:AddText(Dependencies.imgui.ImVec2(ic_x + (ic_box - st_sz.x) / 2, ic_y + (ic_box - st_sz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_primary), st_ic)
    Dependencies.imgui.PopFont()

    Dependencies.imgui.PushFont(UI.font_main)
    local title_txt = Dependencies.u8"RMarket Mobile"
    local t_sz = Dependencies.imgui.CalcTextSize(title_txt)
    local tx = ic_x + ic_box + D(12)
    local ty = p.y + (header_h - t_sz.y) / 2
    dl:AddText(Dependencies.imgui.ImVec2(tx, ty), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), title_txt)

    local ver_txt = Dependencies.u8("v" .. tostring(thisScript().version))
    local ver_sz = Dependencies.imgui.CalcTextSize(ver_txt)
    local vx = tx + t_sz.x + D(10)
    local vh = D(24)
    local vy = p.y + (header_h - vh) / 2
    dl:AddRectFilled(Dependencies.imgui.ImVec2(vx, vy), Dependencies.imgui.ImVec2(vx + ver_sz.x + D(14), vy + vh), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_tertiary), D(6))
    dl:AddText(Dependencies.imgui.ImVec2(vx + D(7), vy + (vh - ver_sz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), ver_txt)

    local close_sz = Touch(40)
    local close_x = p.x + win_w - pad_x - close_sz
    local close_y = p.y + (header_h - close_sz) / 2
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(close_x, close_y))
    if Dependencies.imgui.InvisibleButton("##hdr_close", Dependencies.imgui.ImVec2(close_sz, close_sz)) then
        UI.win_state[0] = false
    end
    local c_hov = Dependencies.imgui.IsItemHovered()
    local c_act = Dependencies.imgui.IsItemActive()
    if c_hov or c_act then
        dl:AddRectFilled(Dependencies.imgui.ImVec2(close_x, close_y), Dependencies.imgui.ImVec2(close_x + close_sz, close_y + close_sz), Dependencies.imgui.ColorConvertFloat4ToU32(c_act and THEME.badge_sell_bg or THEME.bg_tertiary), D(8))
    end
    Dependencies.imgui.PushFont(UI.font_fa_large)
    local x_ic = Dependencies.fa('xmark')
    local x_sz = Dependencies.imgui.CalcTextSize(x_ic)
    dl:AddText(Dependencies.imgui.ImVec2(close_x + (close_sz - x_sz.x) / 2, close_y + (close_sz - x_sz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(c_act and THEME.accent_danger or THEME.text_secondary), x_ic)
    Dependencies.imgui.PopFont()

    local theme_ic = Dependencies.fa('circle_half_stroke')
    local theme_w = Touch(40)
    local theme_h = Touch(40)
    local theme_x = close_x - theme_w - D(10)
    local theme_y = p.y + (header_h - theme_h) / 2
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(theme_x, theme_y))
    if DrawStyledButton("##hdr_theme_toggle", "", theme_w, theme_h, THEME.bg_card_alt, theme_ic, dl, THEME.text_primary, THEME.border) then
        Settings.theme = Settings.theme == "light" and "dark" or "light"
        syncThemePalette(true)
        saveJsonFile(UI.PATH_SETTINGS, Settings)
    end
    Dependencies.imgui.PopFont()
end

local function renderTopNav(nav_x, nav_y, nav_w, nav_h, dl)
    local tabs = {
        { id = 1, label = "Продажа", icon = Dependencies.fa('arrow_up_from_bracket') },
        { id = 2, label = "Скупка", icon = Dependencies.fa('arrow_down_to_bracket') },
        { id = 4, label = "Рынок", icon = Dependencies.fa('store'), dot = true },
        { id = 7, label = "Арбитраж", icon = Dependencies.fa('scale_balanced') },
        { id = 3, label = "История", icon = Dependencies.fa('file_lines') },
        { id = 5, label = "Авто-пиар", icon = Dependencies.fa('bullhorn') },
        { id = 6, label = "Настройки", icon = Dependencies.fa('gear') }
    }
    dl:AddRectFilled(Dependencies.imgui.ImVec2(nav_x, nav_y), Dependencies.imgui.ImVec2(nav_x + nav_w, nav_y + nav_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_tertiary), D(10))
    dl:AddRect(Dependencies.imgui.ImVec2(nav_x, nav_y), Dependencies.imgui.ImVec2(nav_x + nav_w, nav_y + nav_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(10), 15, D(1.0))

    local pad = D(4)
    local seg_w = (nav_w - pad * 2) / #tabs
    local seg_h = nav_h - pad * 2
    local seg_y = nav_y + pad

    for i, tab in ipairs(tabs) do
        local sx = nav_x + pad + (i - 1) * seg_w
        local selected = UI.active_tab == tab.id
        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(sx, seg_y))
        if Dependencies.imgui.InvisibleButton("##top_tab_" .. tab.id, Dependencies.imgui.ImVec2(seg_w, seg_h)) then
            UI.active_tab = tab.id
            UI.active_sub_tab = 1
            if tab.id == 4 and #StateMarket.shops_list == 0 then api_FetchMarketList() end
            if tab.id == 7 and isTokenVerified() and isVerifiedVip() and #StateArbitrage.list == 0 then api_FetchArbitrage(true) end
        end
        local hov = Dependencies.imgui.IsItemHovered()
        if selected then
            dl:AddRectFilled(Dependencies.imgui.ImVec2(sx, seg_y), Dependencies.imgui.ImVec2(sx + seg_w, seg_y + seg_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.accent_primary), D(8))
        elseif hov then
            dl:AddRectFilled(Dependencies.imgui.ImVec2(sx, seg_y), Dependencies.imgui.ImVec2(sx + seg_w, seg_y + seg_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(8))
        end

        Dependencies.imgui.PushFont(UI.font_fa)
        local isz = Dependencies.imgui.CalcTextSize(tab.icon)
        Dependencies.imgui.PopFont()
        Dependencies.imgui.PushFont(UI.font_main)
        local t_txt = Dependencies.u8(tab.label)
        local tsz = Dependencies.imgui.CalcTextSize(t_txt)

        local dot_space = tab.dot and D(12) or 0
        local show_text = (isz.x + D(8) + tsz.x + dot_space + D(12)) <= seg_w
        local fg = selected and THEME.text_on_accent or (hov and THEME.text_primary or THEME.text_secondary)
        local fg_u32 = Dependencies.imgui.ColorConvertFloat4ToU32(fg)

        if show_text then
            local cw = isz.x + D(8) + tsz.x + dot_space
            local cx = sx + (seg_w - cw) / 2
            Dependencies.imgui.PushFont(UI.font_fa)
            dl:AddText(Dependencies.imgui.ImVec2(cx, seg_y + (seg_h - isz.y) / 2), fg_u32, tab.icon)
            Dependencies.imgui.PopFont()
            dl:AddText(Dependencies.imgui.ImVec2(cx + isz.x + D(8), seg_y + (seg_h - tsz.y) / 2), fg_u32, t_txt)
            if tab.dot then
                local dot_col = selected and THEME.text_on_accent or ((Marketplace.enabled or #StateMarket.shops_list > 0) and THEME.accent_success or THEME.text_hint)
                dl:AddCircleFilled(Dependencies.imgui.ImVec2(cx + isz.x + D(8) + tsz.x + D(7), seg_y + seg_h / 2), D(3.5), Dependencies.imgui.ColorConvertFloat4ToU32(dot_col))
            end
        else
            Dependencies.imgui.PushFont(UI.font_fa)
            dl:AddText(Dependencies.imgui.ImVec2(sx + (seg_w - isz.x) / 2, seg_y + (seg_h - isz.y) / 2), fg_u32, tab.icon)
            Dependencies.imgui.PopFont()
        end
        Dependencies.imgui.PopFont()
    end
end

local function renderSearchInputBox(id, hint, buf, x, y, w, h, dl)
    dl:AddRectFilled(Dependencies.imgui.ImVec2(x, y), Dependencies.imgui.ImVec2(x + w, y + h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(8))
    dl:AddRect(Dependencies.imgui.ImVec2(x, y), Dependencies.imgui.ImVec2(x + w, y + h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(8), 15, D(1.3))

    Dependencies.imgui.PushFont(UI.font_fa)
    local s_ic = Dependencies.fa('magnifying_glass')
    local s_isz = Dependencies.imgui.CalcTextSize(s_ic)
    dl:AddText(Dependencies.imgui.ImVec2(x + D(14), y + (h - s_isz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), s_ic)
    Dependencies.imgui.PopFont()

    local clr_sz = Touch(38)
    local inp_w = math.max(D(50), w - D(44) - clr_sz)
    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(x + D(40), y))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.FrameBg, Dependencies.imgui.ImVec4(0, 0, 0, 0))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Text, THEME.text_primary)
    Dependencies.imgui.PushFont(UI.font_main)
    Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.FramePadding, Dependencies.imgui.ImVec2(0, (h - Dependencies.imgui.GetFontSize()) / 2))
    if UI.search_focus_requested then
        Dependencies.imgui.SetKeyboardFocusHere()
        UI.search_focus_requested = false
    end
    Dependencies.imgui.SetNextItemWidth(inp_w)
    Dependencies.imgui.InputTextWithHint(id, Dependencies.u8(hint), buf, 128)
    if Dependencies.ffi.string(buf) ~= "" then
        local cx = x + w - clr_sz - D(4)
        local cy = y + (h - clr_sz) / 2
        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(cx, cy))
        if Dependencies.imgui.InvisibleButton(id .. "_clr", Dependencies.imgui.ImVec2(clr_sz, clr_sz)) then
            buf[0] = 0
            UI.search_focus_requested = true
        end
        Dependencies.imgui.PushFont(UI.font_fa)
        local x_ic = Dependencies.fa('xmark')
        local x_sz = Dependencies.imgui.CalcTextSize(x_ic)
        dl:AddText(Dependencies.imgui.ImVec2(cx + (clr_sz - x_sz.x) / 2, cy + (clr_sz - x_sz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), x_ic)
        Dependencies.imgui.PopFont()
    end
    Dependencies.imgui.PopStyleVar()
    Dependencies.imgui.PopFont()
    Dependencies.imgui.PopStyleColor(2)
end

local function renderTradeTab(list_x, list_w, content_y, content_h, io, dl)
    local is_sell = UI.active_tab == 1
    local current_buf = is_sell and UI.search_buf_sell or UI.search_buf_buy
    local current_search_str = to_lower(Dependencies.u8:decode(Dependencies.ffi.string(current_buf)))
    local accent = is_sell and THEME.accent_success or THEME.accent_primary
    local compact = list_w < D(660)

    local bar_y = content_y + D(10)
    local bar_h = Touch(46)
    local gap = D(8)
    local scan_w = compact and D(96) or D(158)
    local prices_w = compact and D(84) or D(104)
    local db_w = compact and D(84) or D(110)
    local cta_w = compact and D(126) or D(168)

    if UI.active_sub_tab ~= 3 then
        local right_total = is_sell and (scan_w + prices_w + cta_w + gap * 3) or (db_w + cta_w + gap * 2)
        local search_w = math.max(D(120), list_w - right_total)
        renderSearchInputBox("##search_trade_" .. UI.active_tab, is_sell and "Поиск в инвентаре..." or "Поиск в базе предметов...", current_buf, list_x, bar_y, search_w, bar_h, dl)

        local ux = list_x + search_w + gap
        if is_sell then
            Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(ux, bar_y))
            if DrawStyledButton("##scan_btn", Dependencies.u8(compact and "Скан" or "Сканировать"), scan_w, bar_h, THEME.bg_secondary, Dependencies.fa('box_open'), dl, THEME.accent_success, THEME.accent_success) then
                startInventoryScan()
            end
            ux = ux + scan_w + gap
            Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(ux, bar_y))
            if DrawStyledButton("##dl_prices_btn", Dependencies.u8"Цены", prices_w, bar_h, THEME.bg_secondary, Dependencies.fa('cloud_arrow_down'), dl, THEME.accent_primary, THEME.border) then
                api_DownloadAveragePrices()
            end
            ux = ux + prices_w + gap
        else
            Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(ux, bar_y))
            if DrawStyledButton("##dl_db_btn", Dependencies.u8"База", db_w, bar_h, THEME.bg_secondary, Dependencies.fa('cloud_arrow_down'), dl, THEME.accent_primary, THEME.border) then
                api_CheckAndDownloadItemsDB(true)
            end
            ux = ux + db_w + gap
        end

        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(ux, bar_y))
        local cta_lbl = is_sell and "Выставить" or (compact and "Скупка" or "Начать скупку")
        if DrawStyledButton("##trade_cta_btn", Dependencies.u8(cta_lbl), cta_w, bar_h, accent, is_sell and Dependencies.fa('paper_plane') or Dependencies.fa('shop'), dl) then
            if is_sell then
                if #UI.config_sell == 0 then sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Список на продажу пуст!", -1)
                else sale314Start() end
            else
                if #UI.config_buy == 0 then sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Список на скупку пуст!", -1)
                else buy325.start() end
            end
        end
    else
        local cfg_kind = is_sell and "sell" or "buy"
        local btn_create_w = compact and D(108) or D(136)
        local btn_copy_w = compact and D(136) or D(210)
        local cfg_search_w = math.max(D(100), list_w - btn_create_w - btn_copy_w - gap * 2)

        renderSearchInputBox("##search_cfg_" .. UI.active_tab, "Поиск конфига...", UI.presets330.search_buf, list_x, bar_y, cfg_search_w, bar_h, dl)

        local cx1 = list_x + cfg_search_w + gap
        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(cx1, bar_y))
        if DrawStyledButton("##cfg_create_top", Dependencies.u8"Создать", btn_create_w, bar_h, accent, Dependencies.fa('plus'), dl) then
            UI.presets330.openModal("create", cfg_kind)
        end

        local cx2 = cx1 + btn_create_w + gap
        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(cx2, bar_y))
        local copy_lbl = compact and "Копир. лавку" or (is_sell and "Копировать продажу" or "Копировать скупку")
        if DrawStyledButton("##cfg_copy_shop", Dependencies.u8(copy_lbl), btn_copy_w, bar_h, THEME.bg_secondary, Dependencies.fa('copy'), dl, THEME.accent_primary, THEME.accent_primary) then
            startShopCopy(cfg_kind)
        end
    end

    local seg_y = bar_y + bar_h + D(10)
    local seg_h = Touch(50)
    dl:AddRectFilled(Dependencies.imgui.ImVec2(list_x, seg_y), Dependencies.imgui.ImVec2(list_x + list_w, seg_y + seg_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_tertiary), D(10))
    dl:AddRect(Dependencies.imgui.ImVec2(list_x, seg_y), Dependencies.imgui.ImVec2(list_x + list_w, seg_y + seg_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(10), 15, D(1.0))

    local third_w = list_w / 3
    drawInventorySegmentButton(1, is_sell and "Инвентарь" or "База", Dependencies.fa('database'), true, list_x, seg_y, third_w, seg_h, dl)
    local tgt_count = #(is_sell and UI.config_sell or UI.config_buy)
    drawInventorySegmentButton(2, (is_sell and "Продажа (" or "Скупка (") .. tgt_count .. ")", Dependencies.fa('list_check'), false, list_x, seg_y, third_w, seg_h, dl)
    drawInventorySegmentButton(3, "Конфиги", Dependencies.fa('gear'), true, list_x + third_w * 2, seg_y, third_w, seg_h, dl)

    local scroll_w = Touch(compact and 40 or 54)
    local area_w = list_w - scroll_w - D(10)
    local area_y = seg_y + seg_h + D(12)
    local area_h = math.max(D(100), (content_y + content_h - D(10)) - area_y)

    local delta = drawScrollZone("##main_scroll", list_x + area_w + D(10), area_y, scroll_w, area_h, io, dl)

    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(list_x, area_y))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.ChildBg, Dependencies.imgui.ImVec4(0, 0, 0, 0))
    if Dependencies.imgui.BeginChild(UI.active_sub_tab == 3 and ("PresetList333_" .. UI.active_tab) or "MainList", Dependencies.imgui.ImVec2(area_w, area_h), false, Dependencies.imgui.WindowFlags.NoScrollbar) then
        local c_pos = Dependencies.imgui.GetWindowPos()
        local c_size = Dependencies.imgui.GetWindowSize()
        dl:PushClipRect(c_pos, Dependencies.imgui.ImVec2(c_pos.x + c_size.x, c_pos.y + c_size.y), true)
        if delta ~= 0 then Dependencies.imgui.SetScrollY(Dependencies.imgui.GetScrollY() - delta) end
        if Dependencies.imgui.IsWindowHovered(Dependencies.imgui.HoveredFlags.ChildWindows) and Dependencies.imgui.IsMouseDragging(0, D(8)) then
            touch_state.is_dragging = true
            Dependencies.imgui.SetScrollY(Dependencies.imgui.GetScrollY() - io.MouseDelta.y)
        end

        if UI.active_sub_tab == 1 then
            local source_items = is_sell and UI.inv_items or UI.db_items
            local target_config = is_sell and UI.config_sell or UI.config_buy
            local cache = is_sell and ui_cache_sell or ui_cache_buy

            if not cache.index then
                cache.index = {}
                for i, item in ipairs(source_items) do
                    local item_name
                    if is_sell then
                        item_name = UI.item_names[tostring(item.model_id)] or UI.item_names[item.model_id] or item.name
                    else
                        item_name = item.name
                    end
                    if item_name and item_name ~= "" then
                        item.name = item_name
                        cache.index[#cache.index + 1] = {
                            data = item,
                            original_index = i,
                            search_name = to_lower(item_name)
                        }
                    end
                end
            end

            if cache.query ~= current_search_str then
                local matches = {}
                local prepared_query = current_search_str ~= "" and SmartSearch.prepareQuery(current_search_str) or nil
                for _, entry in ipairs(cache.index) do
                    local score = prepared_query and SmartSearch.getMatchScore(prepared_query, entry) or 0
                    if not prepared_query or score > 0 then
                        matches[#matches + 1] = {
                            data = entry.data,
                            original_index = entry.original_index,
                            score = score
                        }
                    end
                end
                if prepared_query then
                    table.sort(matches, function(a, b) return a.score > b.score end)
                end
                cache.items = matches
                cache.query = current_search_str
            end

            if cache.items and #cache.items > 0 then
                local start_pos = Dependencies.imgui.GetCursorScreenPos()
                local card_step = D(104)
                local scroll_y = Dependencies.imgui.GetScrollY()
                local first_idx = math.max(1, math.floor(scroll_y / card_step) + 1)
                local last_idx = math.min(#cache.items, math.ceil((scroll_y + area_h) / card_step) + 1)
                for i = first_idx, last_idx do
                    local entry = cache.items[i]
                    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(start_pos.x, start_pos.y + (i - 1) * card_step))
                    renderSourceCard(entry.data, is_sell, entry.original_index, target_config)
                end
                Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(start_pos.x, start_pos.y + #cache.items * card_step))
                Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(area_w, D(4)))
            else
                Dependencies.imgui.PushFont(UI.font_main)
                Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(40)))
                local empty_text = current_search_str ~= "" and "Ничего не найдено."
                    or (is_sell and "Нет предметов из базы в инвентаре." or "База предметов пуста.")
                CenterText(Dependencies.u8(empty_text), THEME.text_secondary, area_w)
                Dependencies.imgui.PopFont()
            end
        elseif UI.active_sub_tab == 3 then
            UI.presets330.render(is_sell and 'sell' or 'buy')
        else
            UI.presets330.renderEditBar(is_sell and 'sell' or 'buy')
            local target_config = is_sell and UI.config_sell or UI.config_buy
            local filtered_cfg = {}
            for i, item in ipairs(target_config) do
                if current_search_str == "" or to_lower(item.name):find(current_search_str, 1, true) then
                    filtered_cfg[#filtered_cfg + 1] = { item = item, index = i }
                end
            end
            if #filtered_cfg == 0 then
                Dependencies.imgui.PushFont(UI.font_main)
                Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(40)))
                local empty_tgt = #target_config == 0 and "Список пуст. Перейдите в базу для добавления." or "Ничего не найдено."
                CenterText(Dependencies.u8(empty_tgt), THEME.text_secondary, area_w)
                Dependencies.imgui.PopFont()
            else
                local start_pos = Dependencies.imgui.GetCursorScreenPos()
                local card_step = D(112)
                local scroll_y = Dependencies.imgui.GetScrollY()
                local top_offset = math.max(0, start_pos.y - c_pos.y)
                local vis_scroll = math.max(0, scroll_y - top_offset)
                local first_idx = math.max(1, math.floor(vis_scroll / card_step) + 1)
                local last_idx = math.min(#filtered_cfg, math.ceil((vis_scroll + area_h) / card_step) + 1)
                for k = first_idx, last_idx do
                    local row = filtered_cfg[k]
                    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(start_pos.x, start_pos.y + (k - 1) * card_step))
                    renderTargetCard(row.item, is_sell, row.index, target_config)
                end
                Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(start_pos.x, start_pos.y + #filtered_cfg * card_step))
                Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(area_w, D(4)))
            end
        end
        dl:PopClipRect()
    end
    Dependencies.imgui.EndChild()
    Dependencies.imgui.PopStyleColor()
end

local function renderLogsTab(list_x, list_w, content_y, content_h, io, dl)
    if LogsState.logs_current_date_idx == 0 then
        refreshLogDates()
        LogsState.cached_income, LogsState.cached_expense = updateLogView()
        LogsState.logs_current_date_idx = 1
    end

    local scroll_w = Touch(list_w < D(660) and 40 or 54)
    local area_w = list_w - scroll_w - D(10)
    local box_y = content_y + D(10)
    local box_h = content_h - D(20)
    local delta = drawScrollZone("##scroll_logs", list_x + area_w + D(10), box_y, scroll_w, box_h, io, dl)

    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(list_x, box_y))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.ChildBg, Dependencies.imgui.ImVec4(0, 0, 0, 0))
    if Dependencies.imgui.BeginChild("LogsChild", Dependencies.imgui.ImVec2(area_w, box_h), false, Dependencies.imgui.WindowFlags.NoScrollbar) then
        local c_pos = Dependencies.imgui.GetWindowPos()
        local c_size = Dependencies.imgui.GetWindowSize()
        dl:PushClipRect(c_pos, Dependencies.imgui.ImVec2(c_pos.x + c_size.x, c_pos.y + c_size.y), true)
        if delta ~= 0 then Dependencies.imgui.SetScrollY(Dependencies.imgui.GetScrollY() - delta) end

        Dependencies.imgui.PushFont(UI.font_main)
        local stat_card_w = (area_w - D(24)) / 3
        local stat_card_h = D(88)
        local profit = LogsState.cached_income - LogsState.cached_expense
        local profit_col = profit >= 0 and THEME.accent_success or THEME.accent_danger

        drawLogStatCard(c_pos.x, c_pos.y, "Доход", LogsState.cached_income, THEME.accent_success, stat_card_w, stat_card_h, dl)
        drawLogStatCard(c_pos.x + stat_card_w + D(12), c_pos.y, "Расход", LogsState.cached_expense, THEME.accent_primary, stat_card_w, stat_card_h, dl)
        drawLogStatCard(c_pos.x + (stat_card_w + D(12)) * 2, c_pos.y, "Прибыль", profit, profit_col, stat_card_w, stat_card_h, dl)

        local filters_y = c_pos.y + stat_card_h + D(18)
        Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(c_pos.x, filters_y))
        if Dependencies.imgui.Checkbox(Dependencies.u8"Продажи", log_filters.show_sales) then LogsState.cached_income, LogsState.cached_expense = updateLogView() end
        Dependencies.imgui.SameLine(0, D(20))
        if Dependencies.imgui.Checkbox(Dependencies.u8"Покупки", log_filters.show_purchases) then LogsState.cached_income, LogsState.cached_expense = updateLogView() end
        Dependencies.imgui.SameLine(0, D(24))

        local ref_w = Touch(130)
        local combo_x = Dependencies.imgui.GetCursorScreenPos().x
        local combo_y = filters_y - D(6)
        local combo_h = Touch(44)
        local combo_w = math.max(D(140), math.min(D(280), c_pos.x + area_w - combo_x - ref_w - D(10)))

        if DrawStyledButton("##date_combo_btn", LogsState.logs_dates_cache[LogsState.logs_current_date_idx] or Dependencies.u8"Дата", combo_w, combo_h, THEME.bg_secondary, Dependencies.fa('calendar_days'), dl, THEME.text_primary, THEME.border) then
            Dependencies.imgui.OpenPopup("DateFilterPopupMobile")
        end
        Dependencies.imgui.SetNextWindowPos(Dependencies.imgui.ImVec2(combo_x, combo_y + combo_h + D(6)))
        Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.PopupBg, THEME.bg_secondary)
        if Dependencies.imgui.BeginPopup("DateFilterPopupMobile") then
            Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.ItemSpacing, Dependencies.imgui.ImVec2(D(12), D(16)))
            for i, date_str in ipairs(LogsState.logs_dates_cache) do
                if Dependencies.imgui.Selectable(date_str, LogsState.logs_current_date_idx == i) then
                    LogsState.logs_current_date_idx = i
                    LogsState.cached_income, LogsState.cached_expense = updateLogView()
                end
            end
            Dependencies.imgui.PopStyleVar()
            Dependencies.imgui.EndPopup()
        end
        Dependencies.imgui.PopStyleColor()

        Dependencies.imgui.SameLine(0, D(10))
        if DrawStyledButton("##logs_ref_btn", Dependencies.u8"Обновить", ref_w, combo_h, THEME.accent_primary, Dependencies.fa('arrows_rotate'), dl) then
            LogsState.cached_income, LogsState.cached_expense = updateLogView()
        end

        Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(14)))
        dl:AddLine(Dependencies.imgui.ImVec2(c_pos.x, Dependencies.imgui.GetCursorScreenPos().y), Dependencies.imgui.ImVec2(c_pos.x + area_w, Dependencies.imgui.GetCursorScreenPos().y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(1.2))
        Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(12)))

        if #LogsState.current_view_logs == 0 then
            Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(40)))
            CenterText(Dependencies.u8"Нет операций за эту дату", THEME.text_secondary, area_w)
        else
            local start_pos = Dependencies.imgui.GetCursorScreenPos()
            local item_h = D(84)
            local spacing = D(10)
            local step = item_h + spacing
            local scroll_y = Dependencies.imgui.GetScrollY()
            local top_offset = math.max(0, start_pos.y - c_pos.y)
            local vis_scroll = math.max(0, scroll_y - top_offset)
            local first_idx = math.max(1, math.floor(vis_scroll / step) + 1)
            local last_idx = math.min(#LogsState.current_view_logs, math.ceil((vis_scroll + box_h) / step) + 1)

            for i = first_idx, last_idx do
                local log = LogsState.current_view_logs[i]
                if not log._u8_item then
                    log._u8_item = Dependencies.u8(log.item)
                    log._u8_meta = Dependencies.u8(string.format("%s | %s", log.player or "Игрок", log.date:match("%d%d:%d%d:%d%d") or ""))
                    log._u8_total = Dependencies.u8(formatMoney(log.total)) .. " " .. getCurrencyIcon()
                    if (log.amount or 1) > 1 then
                        log._u8_det = Dependencies.u8(string.format("%d шт. ? %s", log.amount, formatMoney(log.price))) .. " " .. getCurrencyIcon()
                    else
                        log._u8_det = Dependencies.u8"1 шт."
                    end
                end
                local iy = start_pos.y + (i - 1) * step
                local ix = start_pos.x
                local is_sale = log.type == "sale"
                local acc_col = is_sale and THEME.accent_success or THEME.accent_primary

                dl:AddRectFilled(Dependencies.imgui.ImVec2(ix, iy), Dependencies.imgui.ImVec2(ix + area_w, iy + item_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(10))
                dl:AddRect(Dependencies.imgui.ImVec2(ix, iy), Dependencies.imgui.ImVec2(ix + area_w, iy + item_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(10), 15, D(1.2))
                dl:AddRectFilled(Dependencies.imgui.ImVec2(ix, iy), Dependencies.imgui.ImVec2(ix + D(6), iy + item_h), Dependencies.imgui.ColorConvertFloat4ToU32(acc_col), D(10), 9)

                Dependencies.imgui.PushFont(UI.font_fa_large)
                local ic = is_sale and Dependencies.fa('arrow_up_from_bracket') or Dependencies.fa('cart_shopping')
                dl:AddText(Dependencies.imgui.ImVec2(ix + D(20), iy + (item_h - D(24)) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(acc_col), ic)
                Dependencies.imgui.PopFont()

                local tw_tot = Dependencies.imgui.CalcTextSize(log._u8_total).x
                local tw_det = Dependencies.imgui.CalcTextSize(log._u8_det).x
                local right_x = ix + area_w - D(18)
                dl:AddText(Dependencies.imgui.ImVec2(right_x - tw_tot, iy + D(14)), Dependencies.imgui.ColorConvertFloat4ToU32(acc_col), log._u8_total)
                dl:AddText(Dependencies.imgui.ImVec2(right_x - tw_det, iy + D(44)), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), log._u8_det)

                local max_left_x = right_x - math.max(tw_tot, tw_det) - D(14)
                drawTextFit(dl, ix + D(64), iy + D(14), max_left_x, Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), log._u8_item)
                drawTextFit(dl, ix + D(64), iy + D(44), max_left_x, Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), log._u8_meta)
            end
            Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(start_pos.x, start_pos.y + #LogsState.current_view_logs * step))
            Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(area_w, D(8)))
        end
        Dependencies.imgui.PopFont()
        dl:PopClipRect()
    end
    Dependencies.imgui.EndChild()
    Dependencies.imgui.PopStyleColor()
end

local function formatAutoPrTimer(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    local m = math.floor(sec / 60)
    local s = sec % 60
    return string.format("%02d:%02d", m, s)
end

local function computeAutoPrQueueStatus(now_ts)
    local items = Settings.auto_pr.items or {}
    local total = #items
    local vr_cd = State.auto_pr.vr_cooldown or 301
    local vr_ready_at = (State.auto_pr.last_vr_time > 0) and (State.auto_pr.last_vr_time + vr_cd) or now_ts
    local vr_cd_left = math.max(0, vr_ready_at - now_ts)
    local active_vr = {}
    local vr_count = 0
    for i, item in ipairs(items) do
        if item.active and (item.channel or 1) == 1 then
            local decoded = trimText(Dependencies.u8:decode(item.text or ""))
            if decoded ~= "" then
                active_vr[i] = true
                vr_count = vr_count + 1
            end
        end
    end
    local positions = {}
    local next_vr_idx = nil
    if vr_count > 0 and total > 0 then
        local sim_next = {}
        for i in pairs(active_vr) do
            sim_next[i] = tonumber(items[i].next_send) or 0
        end
        local sim_time = math.max(now_ts, vr_ready_at)
        local sim_cursor = math.max(1, math.min(total, tonumber(State.auto_pr.vr_cursor) or 1))
        local found = 0
        local steps = 0
        local max_steps = math.min(vr_count * 4, 60)
        while found < vr_count and steps < max_steps do
            steps = steps + 1
            local chosen = nil
            for offset = 0, total - 1 do
                local idx = ((sim_cursor - 1 + offset) % total) + 1
                if active_vr[idx] and sim_next[idx] <= sim_time then
                    chosen = idx
                    break
                end
            end
            if not chosen then
                local min_t = nil
                for idx in pairs(active_vr) do
                    if not min_t or sim_next[idx] < min_t then
                        min_t = sim_next[idx]
                    end
                end
                if not min_t then break end
                sim_time = math.max(sim_time, min_t)
                for offset = 0, total - 1 do
                    local idx = ((sim_cursor - 1 + offset) % total) + 1
                    if active_vr[idx] and sim_next[idx] <= sim_time then
                        chosen = idx
                        break
                    end
                end
            end
            if not chosen then break end
            if not positions[chosen] then
                positions[chosen] = { order = steps, eta = math.max(0, sim_time - now_ts) }
                found = found + 1
            end
            if steps == 1 then next_vr_idx = chosen end
            local d = math.max(5, tonumber(items[chosen].delay) or 60)
            sim_next[chosen] = sim_time + d
            sim_time = sim_time + vr_cd
            sim_cursor = (chosen % total) + 1
        end
    end
    return vr_cd_left, vr_count, positions, next_vr_idx
end

local function renderAutoPrTab(list_x, list_w, content_y, content_h, io, dl)
    local scroll_w = D(42)
    local area_w = list_w - scroll_w - D(10)
    local box_y = content_y + D(10)
    local box_h = content_h - D(20)

    local bar_h = Touch(46)
    local is_pr_active = Settings.auto_pr.active
    local gap_top = D(10)
    local btn_w = (list_w - gap_top) / 2

    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(list_x, box_y))
    if DrawStyledButton("##pr_main_btn", is_pr_active and Dependencies.u8"Остановить пиар" or Dependencies.u8"Запустить пиар", btn_w, bar_h, is_pr_active and THEME.accent_danger or THEME.accent_success, is_pr_active and Dependencies.fa('stop') or Dependencies.fa('play'), dl) then
        Settings.auto_pr.active = not Settings.auto_pr.active
        if Settings.auto_pr.active then
            State.auto_pr.vr_cursor = 1
            State.auto_pr.other_cursor = 1
            State.auto_pr.pending_vr_response = false
            State.auto_pr.vr_stage = 0
            State.auto_pr.global_cooldown = os.time() + 2
            for _, item in ipairs(Settings.auto_pr.items) do item.next_send = 0 end
            sampAddChatMessage("{5CB85C}[RMarket] {FFFFFF}Авто-пиар запущен!", -1)
        else
            State.auto_pr.pending_vr_response = false
            State.auto_pr.vr_stage = 0
            Tasks.remove_by_name("auto_pr_vr_timeout")
            sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Авто-пиар остановлен!", -1)
        end
        saveJsonFile(UI.PATH_SETTINGS, Settings)
    end

    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(list_x + btn_w + gap_top, box_y))
    if DrawStyledButton("##pr_add_btn", Dependencies.u8"Добавить фразу", btn_w, bar_h, THEME.accent_primary, Dependencies.fa('plus'), dl) then
        table.insert(Settings.auto_pr.items, { text = "", channel = 1, delay = 60, active = true, next_send = 0 })
        UI.pr_buffers = {}
        UI.pr_delay_buffers = {}
        saveJsonFile(UI.PATH_SETTINGS, Settings)
    end

    local vars_y = box_y + bar_h + D(8)
    local vars_h = D(30)
    dl:AddRectFilled(Dependencies.imgui.ImVec2(list_x, vars_y), Dependencies.imgui.ImVec2(list_x + list_w, vars_y + vars_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(8))
    dl:AddRect(Dependencies.imgui.ImVec2(list_x, vars_y), Dependencies.imgui.ImVec2(list_x + list_w, vars_y + vars_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(8), 15, D(1.0))
    Dependencies.imgui.PushFont(UI.font_main)
    drawTextFit(dl, list_x + D(12), vars_y + (vars_h - Dependencies.imgui.GetFontSize()) / 2, list_x + list_w - D(12), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), Dependencies.u8("Переменные в тексте: {id}  {name}  {name_space}  {lvl}  {time}"))

    local now_ts = os.time()
    local vr_cd_left, vr_count, vr_positions, next_vr_idx = computeAutoPrQueueStatus(now_ts)
    local status_y = vars_y + vars_h + D(8)
    local status_h = D(32)
    dl:AddRectFilled(Dependencies.imgui.ImVec2(list_x, status_y), Dependencies.imgui.ImVec2(list_x + list_w, status_y + status_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(8))
    dl:AddRect(Dependencies.imgui.ImVec2(list_x, status_y), Dependencies.imgui.ImVec2(list_x + list_w, status_y + status_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(8), 15, D(1.0))
    local cd_str = vr_cd_left > 0 and ("КД /vr: " .. formatAutoPrTimer(vr_cd_left)) or "КД /vr: Готово"
    local q_str = cd_str .. "   •   В очереди /vr: " .. tostring(vr_count) .. " шт."
    if is_pr_active and next_vr_idx then
        q_str = q_str .. "   •   Следующая: Фраза #" .. tostring(next_vr_idx)
    end
    local q_col = (vr_cd_left == 0 and vr_count > 0) and THEME.accent_success or THEME.text_secondary
    drawTextFit(dl, list_x + D(12), status_y + (status_h - Dependencies.imgui.GetFontSize()) / 2, list_x + list_w - D(12), Dependencies.imgui.ColorConvertFloat4ToU32(q_col), Dependencies.u8(q_str))
    Dependencies.imgui.PopFont()

    local list_y = status_y + status_h + D(10)
    local list_h = math.max(D(100), (box_y + box_h) - list_y)
    local delta = drawScrollZone("##scroll_pr", list_x + area_w + D(10), list_y, scroll_w, list_h, io, dl)

    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(list_x, list_y))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.ChildBg, Dependencies.imgui.ImVec4(0, 0, 0, 0))
    if Dependencies.imgui.BeginChild("AutoPRChild", Dependencies.imgui.ImVec2(area_w, list_h), false, Dependencies.imgui.WindowFlags.NoScrollbar) then
        local c_pos = Dependencies.imgui.GetWindowPos()
        local c_size = Dependencies.imgui.GetWindowSize()
        dl:PushClipRect(c_pos, Dependencies.imgui.ImVec2(c_pos.x + c_size.x, c_pos.y + c_size.y), true)
        if delta ~= 0 then Dependencies.imgui.SetScrollY(Dependencies.imgui.GetScrollY() - delta) end
        if Dependencies.imgui.IsWindowHovered(Dependencies.imgui.HoveredFlags.ChildWindows) and Dependencies.imgui.IsMouseDragging(0, D(8)) then
            touch_state.is_dragging = true
            Dependencies.imgui.SetScrollY(Dependencies.imgui.GetScrollY() - io.MouseDelta.y)
        end
        Dependencies.imgui.PushFont(UI.font_main)

        if #Settings.auto_pr.items == 0 then
            Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(36)))
            CenterText(Dependencies.u8"Нет фраз для авто-пиара.", THEME.text_primary, area_w)
            Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(4)))
            CenterText(Dependencies.u8"Нажмите «Добавить фразу», чтобы создать сообщение.", THEME.text_secondary, area_w)
        else
            local ch_short = {"/vr (VIP)", "/b (OOC)", "/s (Крик)", "Обычный", "/fam (Семья)", "/al (Альянс)"}
            local ch_full = {"VIP-чат (/vr)", "ООС-чат (/b)", "Крик (/s)", "Обычный чат", "Чат семьи (/fam)", "Альянс (/al)"}

            for i, item in ipairs(Settings.auto_pr.items) do
                local p_item = Dependencies.imgui.GetCursorScreenPos()
                local item_h = D(144)
                local is_act = item.active == true
                local acc_col = is_act and THEME.accent_success or THEME.text_hint

                dl:AddRectFilled(p_item, Dependencies.imgui.ImVec2(p_item.x + area_w, p_item.y + item_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(10))
                dl:AddRect(p_item, Dependencies.imgui.ImVec2(p_item.x + area_w, p_item.y + item_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(10), 15, D(1.2))
                dl:AddRectFilled(p_item, Dependencies.imgui.ImVec2(p_item.x + D(5), p_item.y + item_h), Dependencies.imgui.ColorConvertFloat4ToU32(acc_col), D(10), 9)

                local pad_in = D(14)
                local start_x = p_item.x + D(16)
                local inner_w = area_w - D(16) - pad_in
                local row1_y = p_item.y + D(12)
                local row1_h = D(36)

                local st_w = D(96)
                Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(start_x, row1_y))
                if DrawStyledButton("##pr_act_" .. i, Dependencies.u8(is_act and "Активна" or "Пауза"), st_w, row1_h, is_act and THEME.badge_buy_bg or THEME.bg_tertiary, is_act and Dependencies.fa('check') or Dependencies.fa('pause'), dl, is_act and THEME.accent_success or THEME.text_secondary, is_act and THEME.accent_success or THEME.border) and not touch_state.is_dragging then
                    item.active = not item.active
                    if item.active and Settings.auto_pr.active then item.next_send = 0 end
                    saveJsonFile(UI.PATH_SETTINGS, Settings)
                end

                local title_x = start_x + st_w + D(12)
                local trash_w = D(36)
                local ch_w = D(156)
                local trash_x = start_x + inner_w - trash_w
                local ch_x = trash_x - ch_w - D(8)

                local phrase_hdr = "Фраза #" .. i
                local curr_ch = item.channel or 1
                if is_pr_active and is_act then
                    if curr_ch == 1 and vr_positions[i] then
                        local qi = vr_positions[i]
                        if qi.eta > 0 then
                            phrase_hdr = phrase_hdr .. " • #" .. qi.order .. " в очереди • ~" .. formatAutoPrTimer(qi.eta)
                        else
                            phrase_hdr = phrase_hdr .. " • #" .. qi.order .. " (отправка)"
                        end
                    elseif curr_ch ~= 1 and item.next_send and item.next_send > now_ts then
                        phrase_hdr = phrase_hdr .. " • через " .. tostring(item.next_send - now_ts) .. "с"
                    end
                end
                drawTextFit(dl, title_x, row1_y + (row1_h - Dependencies.imgui.GetFontSize()) / 2, ch_x - D(8), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_primary), Dependencies.u8(phrase_hdr))

                Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(ch_x, row1_y))
                if DrawStyledButton("##pr_ch_" .. i, Dependencies.u8(ch_short[curr_ch] or "/vr (VIP)"), ch_w, row1_h, THEME.badge_info_bg, Dependencies.fa('comment'), dl, THEME.accent_primary, THEME.accent_primary) and not touch_state.is_dragging then
                    Dependencies.imgui.OpenPopup("PrChannelPopup_" .. i)
                end

                Dependencies.imgui.SetNextWindowPos(Dependencies.imgui.ImVec2(ch_x, row1_y + row1_h + D(4)))
                Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.WindowPadding, Dependencies.imgui.ImVec2(D(10), D(10)))
                Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowRounding, D(10))
                Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.PopupBg, THEME.bg_secondary)
                Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Border, THEME.accent_primary)
                if Dependencies.imgui.BeginPopup("PrChannelPopup_" .. i) then
                    local pdl = Dependencies.imgui.GetWindowDrawList()
                    local pw = D(200)
                    for cid, cname in ipairs(ch_full) do
                        local csel = curr_ch == cid
                        if DrawStyledButton("##pr_ch_opt_" .. i .. "_" .. cid, Dependencies.u8(cname), pw, Touch(40), csel and THEME.accent_primary or THEME.bg_card_alt, nil, pdl, csel and THEME.text_on_accent or THEME.text_primary, csel and nil or THEME.border) then
                            item.channel = cid
                            saveJsonFile(UI.PATH_SETTINGS, Settings)
                            Dependencies.imgui.CloseCurrentPopup()
                        end
                    end
                    Dependencies.imgui.EndPopup()
                end
                Dependencies.imgui.PopStyleColor(2)
                Dependencies.imgui.PopStyleVar(2)

                Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(trash_x, row1_y))
                if DrawStyledButton("##pr_trash_" .. i, "", trash_w, row1_h, THEME.badge_sell_bg, Dependencies.fa('trash'), dl, THEME.accent_danger, THEME.accent_danger) and not touch_state.is_dragging then
                    table.remove(Settings.auto_pr.items, i)
                    local new_len = #Settings.auto_pr.items
                    if new_len == 0 then
                        State.auto_pr.vr_cursor = 1
                        State.auto_pr.other_cursor = 1
                    else
                        if i < State.auto_pr.vr_cursor then State.auto_pr.vr_cursor = State.auto_pr.vr_cursor - 1 end
                        if State.auto_pr.vr_cursor > new_len then State.auto_pr.vr_cursor = 1 end
                        if i < State.auto_pr.other_cursor then State.auto_pr.other_cursor = State.auto_pr.other_cursor - 1 end
                        if State.auto_pr.other_cursor > new_len then State.auto_pr.other_cursor = 1 end
                    end
                    if State.auto_pr.last_vr_idx == i then
                        State.auto_pr.last_vr_item = nil
                        State.auto_pr.last_vr_idx = nil
                    end
                    UI.pr_buffers = {}
                    UI.pr_delay_buffers = {}
                    saveJsonFile(UI.PATH_SETTINGS, Settings)
                    break
                end

                local lbl_y = row1_y + row1_h + D(12)
                local del_w = math.min(D(168), math.max(D(115), inner_w * 0.24))
                local txt_w = inner_w - del_w - D(10)
                local del_x = start_x + txt_w + D(10)

                dl:AddText(Dependencies.imgui.ImVec2(start_x + D(2), lbl_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), Dependencies.u8"Текст сообщения:")
                dl:AddText(Dependencies.imgui.ImVec2(del_x + D(2), lbl_y), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), Dependencies.u8"Интервал (сек.):")

                local inp_y = lbl_y + D(24)
                local inp_h = Touch(44)

                dl:AddRectFilled(Dependencies.imgui.ImVec2(start_x, inp_y), Dependencies.imgui.ImVec2(start_x + txt_w, inp_y + inp_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_card_alt), D(8))
                dl:AddRect(Dependencies.imgui.ImVec2(start_x, inp_y), Dependencies.imgui.ImVec2(start_x + txt_w, inp_y + inp_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(8), 15, D(1.1))

                dl:AddRectFilled(Dependencies.imgui.ImVec2(del_x, inp_y), Dependencies.imgui.ImVec2(del_x + del_w, inp_y + inp_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_card_alt), D(8))
                dl:AddRect(Dependencies.imgui.ImVec2(del_x, inp_y), Dependencies.imgui.ImVec2(del_x + del_w, inp_y + inp_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(8), 15, D(1.1))

                Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.FrameBg, Dependencies.imgui.ImVec4(0, 0, 0, 0))
                Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Text, THEME.text_primary)
                Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.FramePadding, Dependencies.imgui.ImVec2(D(12), (inp_h - Dependencies.imgui.GetFontSize()) / 2))

                Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(start_x, inp_y))
                Dependencies.imgui.SetNextItemWidth(txt_w)
                if Dependencies.imgui.InputTextWithHint("##pr_txt_" .. i, Dependencies.u8"Введите текст рекламы...", getPRBuffer(i, item.text), 256) then
                    item.text = Dependencies.ffi.string(getPRBuffer(i))
                    saveJsonFile(UI.PATH_SETTINGS, Settings)
                end

                local sec_txt = Dependencies.u8"сек."
                local sec_w = Dependencies.imgui.CalcTextSize(sec_txt).x
                dl:AddText(Dependencies.imgui.ImVec2(del_x + del_w - sec_w - D(10), inp_y + (inp_h - Dependencies.imgui.GetFontSize()) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_hint), sec_txt)

                Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(del_x, inp_y))
                Dependencies.imgui.SetNextItemWidth(math.max(D(50), del_w - sec_w - D(14)))
                if Dependencies.imgui.InputTextWithHint("##pr_del_" .. i, "60", getPRDelayBuffer(i, item.delay or 60), 32, Dependencies.imgui.InputTextFlags.CharsDecimal) then
                    item.delay = tonumber(Dependencies.ffi.string(getPRDelayBuffer(i))) or 60
                    saveJsonFile(UI.PATH_SETTINGS, Settings)
                end

                Dependencies.imgui.PopStyleVar()
                Dependencies.imgui.PopStyleColor(2)

                Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(p_item.x, p_item.y + item_h + D(12)))
            end
        end
        Dependencies.imgui.PopFont()
        Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(12)))
        dl:PopClipRect()
    end
    Dependencies.imgui.EndChild()
    Dependencies.imgui.PopStyleColor()
end

local function renderSettingsTab(list_x, list_w, content_y, content_h, io, dl)
    local scroll_w = Touch(list_w < D(660) and 40 or 54)
    local area_w = list_w - scroll_w - D(10)
    local box_y = content_y + D(10)
    local box_h = content_h - D(20)
    local delta = drawScrollZone("##scroll_sets", list_x + area_w + D(10), box_y, scroll_w, box_h, io, dl)

    Dependencies.imgui.SetCursorScreenPos(Dependencies.imgui.ImVec2(list_x, box_y))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.ChildBg, Dependencies.imgui.ImVec4(0, 0, 0, 0))
    if Dependencies.imgui.BeginChild("SettingsChild", Dependencies.imgui.ImVec2(area_w, box_h), false, Dependencies.imgui.WindowFlags.NoScrollbar) then
        local c_pos = Dependencies.imgui.GetWindowPos()
        local c_size = Dependencies.imgui.GetWindowSize()
        dl:PushClipRect(c_pos, Dependencies.imgui.ImVec2(c_pos.x + c_size.x, c_pos.y + c_size.y), true)
        if delta ~= 0 then Dependencies.imgui.SetScrollY(Dependencies.imgui.GetScrollY() - delta) end

        Dependencies.imgui.PushFont(UI.font_main)
        Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.FramePadding, Dependencies.imgui.ImVec2(D(14), D(14)))
        Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.ItemSpacing, Dependencies.imgui.ImVec2(D(10), D(16)))

        HttpManager.drawRegionSettings(area_w, dl)
        Dependencies.imgui.TextColored(THEME.accent_primary, Dependencies.u8"АВТОМАТИЗАЦИЯ ЛАВКИ")

        local t_p = Dependencies.imgui.GetCursorScreenPos()
        if Dependencies.imgui.InvisibleButton("##cb_auto_name", Dependencies.imgui.ImVec2(Touch(48), Touch(48))) then
            UI.b_auto_name[0] = not UI.b_auto_name[0]
            Settings.auto_name = UI.b_auto_name[0]
            saveJsonFile(UI.PATH_SETTINGS, Settings)
        end
        local cb_bg = UI.b_auto_name[0] and THEME.accent_success or THEME.bg_tertiary
        dl:AddRectFilled(t_p, Dependencies.imgui.ImVec2(t_p.x + Touch(48), t_p.y + Touch(48)), Dependencies.imgui.ColorConvertFloat4ToU32(cb_bg), D(8))
        if UI.b_auto_name[0] then
            Dependencies.imgui.PushFont(UI.font_fa)
            local isz = Dependencies.imgui.CalcTextSize(Dependencies.fa('check'))
            dl:AddText(Dependencies.imgui.ImVec2(t_p.x + (Touch(48) - isz.x) / 2, t_p.y + (Touch(48) - isz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_on_accent), Dependencies.fa('check'))
            Dependencies.imgui.PopFont()
        end
        Dependencies.imgui.SameLine(nil, D(14))
        Dependencies.imgui.SetCursorPosY(Dependencies.imgui.GetCursorPosY() + D(12))
        Dependencies.imgui.Text(Dependencies.u8"Автоматически вводить название")

        Dependencies.imgui.TextColored(THEME.text_secondary, Dependencies.u8"Желаемое название лавки:")
        Dependencies.imgui.PushItemWidth(area_w)
        Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.FrameBg, THEME.bg_secondary)
        Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Text, THEME.text_primary)
        if Dependencies.imgui.InputText("##shopname", UI.buf_shop_name, 64) then
            Settings.shop_name = Dependencies.ffi.string(UI.buf_shop_name)
            saveJsonFile(UI.PATH_SETTINGS, Settings)
        end
        Dependencies.imgui.PopStyleColor(2)
        Dependencies.imgui.PopItemWidth()

        Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(16)))
        Dependencies.imgui.TextColored(THEME.accent_primary, Dependencies.u8"УВЕДОМЛЕНИЯ ТЕЛЕГРАМ / ВК")
        Dependencies.imgui.TextColored(THEME.text_secondary, Dependencies.u8"Секретный ключ (из бота RMarket):")
        Dependencies.imgui.PushItemWidth(area_w)
        Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.FrameBg, THEME.bg_secondary)
        Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Text, THEME.text_primary)
        if Dependencies.imgui.InputText("##apikey", UI.buf_api_key, 128, Dependencies.imgui.InputTextFlags.Password) then
            local next_token = normalizeApiToken(Dependencies.ffi.string(UI.buf_api_key))
            if next_token ~= Settings.api_key then
                Settings.api_key = next_token
                ApiState.checking = false
                ApiState.checking_started_at = 0
                ApiState.key_valid = false
                ApiState.key_checked = false
                ApiState.is_vip = false
                ApiState.server_vip_verified = false
                ApiState.vip_checking_in_progress = false
                ApiState.vip_check_started_at = 0
                ApiState.authenticated_loads_started = false
                ApiState.pending_manual_price_download = false
                ApiState.cloud_pulled = false
                ApiState.auto_bind_tried_token = nil
                ApiState.last_error_msg = nil
                ApiState.token_state = (#next_token >= 16) and "checking" or "missing"
                State.pending_test_tg = nil
                Tasks.remove_by_name("tg_stats_wait")
                Tasks.remove_by_name("key_verify_retry")
                Tasks.remove_by_name("saved_token_verify_retry")
                Tasks.remove_by_name("auto_verify_input_key")
                saveJsonFile(UI.PATH_SETTINGS, Settings)
                if #next_token >= 16 then
                    Tasks.add("auto_verify_input_key", function()
                        if normalizeApiToken(Settings.api_key) == next_token and not ApiState.key_valid then
                            checkApiKey(next_token, nil, { silent = true })
                        end
                    end, 600)
                end
            end
        end
        Dependencies.imgui.PopStyleColor(2)
        Dependencies.imgui.PopItemWidth()

        local key_status_txt = "Ключ не указан"
        local key_status_col = THEME.text_secondary
        if ApiState.token_state == "valid" and ApiState.key_valid then
            key_status_txt = isVerifiedVip() and "Ключ подтверждён • VIP активен" or "Ключ подтверждён"
            key_status_col = THEME.accent_success
        elseif ApiState.token_state == "checking" or ApiState.checking or ApiState.vip_checking_in_progress then
            key_status_txt = "Проверка ключа..."
            key_status_col = THEME.accent_primary
        elseif ApiState.token_state == "invalid" then
            key_status_txt = ApiState.last_error_msg or "Ключ недействителен"
            key_status_col = THEME.accent_danger
        elseif ApiState.token_state == "error" then
            key_status_txt = ApiState.last_error_msg or "Ошибка проверки (повтор автоматически)"
            key_status_col = THEME.accent_warning
        end
        Dependencies.imgui.TextColored(key_status_col, Dependencies.u8(key_status_txt))

        if DrawStyledButton("##test_tg", Dependencies.u8"ПРОВЕРИТЬ КЛЮЧ", area_w, Touch(50), THEME.accent_primary, Dependencies.fa('paper_plane'), dl) then
            if isTokenPresent() then api_TestTelegramToken()
            else sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Введите корректный ключ перед проверкой!", -1) end
        end

        Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(16)))
        Dependencies.imgui.TextColored(THEME.accent_primary, Dependencies.u8"ЗАДЕРЖКА ВЫСТАВЛЕНИЯ")
        Dependencies.imgui.PushItemWidth(area_w)
        Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.FrameBg, THEME.bg_secondary)
        Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.SliderGrab, THEME.accent_primary)
        Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.SliderGrabActive, THEME.accent_success)
        Dependencies.imgui.TextColored(THEME.text_secondary, Dependencies.u8"Доп. пауза продажи (мс):")
        if Dependencies.imgui.SliderInt("##trade_delay_slider", UI.sl_delay, 0, 3000, "%d ms") then
            Settings.trade_delay = UI.sl_delay[0]
            saveJsonFile(UI.PATH_SETTINGS, Settings)
        end
        Dependencies.imgui.TextColored(THEME.text_secondary, Dependencies.u8"Доп. пауза скупки (мс):")
        if Dependencies.imgui.SliderInt("##buy_trade_delay_slider", UI.sl_buy_delay, 0, 3000, "%d ms") then
            Settings.buy_trade_delay = UI.sl_buy_delay[0]
            saveJsonFile(UI.PATH_SETTINGS, Settings)
        end

        Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(16)))
        Dependencies.imgui.TextColored(THEME.accent_primary, Dependencies.u8"РАЗМЕР ОКНА И МАСШТАБ")
        Dependencies.imgui.TextColored(THEME.text_secondary, Dependencies.u8"Ширина окна:")
        if Dependencies.imgui.SliderInt("##win_w_slider", UI.sl_win_w, 50, 100, "%d%%") then
            Settings.win_w_percent = UI.sl_win_w[0] / 100.0
            saveJsonFile(UI.PATH_SETTINGS, Settings)
        end
        Dependencies.imgui.TextColored(THEME.text_secondary, Dependencies.u8"Высота окна:")
        if Dependencies.imgui.SliderInt("##win_h_slider", UI.sl_win_h, 50, 100, "%d%%") then
            Settings.win_h_percent = UI.sl_win_h[0] / 100.0
            saveJsonFile(UI.PATH_SETTINGS, Settings)
        end
        Dependencies.imgui.TextColored(THEME.text_secondary, Dependencies.u8"Масштаб интерфейса (шрифт и элементы):")
        if Dependencies.imgui.SliderInt("##ui_scale_slider", UI.sl_ui_scale, 55, 180, "%d%%") then
            Settings.ui_scale = UI.sl_ui_scale[0] / 100.0
            saveJsonFile(UI.PATH_SETTINGS, Settings)
        end
        Dependencies.imgui.PopStyleColor(3)
        Dependencies.imgui.PopItemWidth()

        Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(16)))
        Dependencies.imgui.TextColored(THEME.accent_primary, Dependencies.u8"ИНТЕРФЕЙС")

        local hud_p = Dependencies.imgui.GetCursorScreenPos()
        if Dependencies.imgui.InvisibleButton("##cb_show_hud", Dependencies.imgui.ImVec2(Touch(48), Touch(48))) then
            UI.b_show_hud[0] = not UI.b_show_hud[0]
            Settings.show_live_hud = UI.b_show_hud[0]
            saveJsonFile(UI.PATH_SETTINGS, Settings)
        end
        dl:AddRectFilled(hud_p, Dependencies.imgui.ImVec2(hud_p.x + Touch(48), hud_p.y + Touch(48)), Dependencies.imgui.ColorConvertFloat4ToU32(UI.b_show_hud[0] and THEME.accent_success or THEME.bg_tertiary), D(8))
        if UI.b_show_hud[0] then
            Dependencies.imgui.PushFont(UI.font_fa)
            local isz = Dependencies.imgui.CalcTextSize(Dependencies.fa('check'))
            dl:AddText(Dependencies.imgui.ImVec2(hud_p.x + (Touch(48) - isz.x) / 2, hud_p.y + (Touch(48) - isz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_on_accent), Dependencies.fa('check'))
            Dependencies.imgui.PopFont()
        end
        Dependencies.imgui.SameLine(nil, D(14))
        Dependencies.imgui.SetCursorPosY(Dependencies.imgui.GetCursorPosY() + D(12))
        Dependencies.imgui.BeginGroup()
        Dependencies.imgui.Text(Dependencies.u8"RMarket Live (HUD Прибыли)")
        Dependencies.imgui.TextColored(THEME.text_secondary, Dependencies.u8"Виджет дохода на экране")
        Dependencies.imgui.EndGroup()

        local float_p = Dependencies.imgui.GetCursorScreenPos()
        if Dependencies.imgui.InvisibleButton("##cb_show_float", Dependencies.imgui.ImVec2(Touch(48), Touch(48))) then
            UI.b_show_float[0] = not UI.b_show_float[0]
            Settings.show_float_btn = UI.b_show_float[0]
            saveJsonFile(UI.PATH_SETTINGS, Settings)
        end
        dl:AddRectFilled(float_p, Dependencies.imgui.ImVec2(float_p.x + Touch(48), float_p.y + Touch(48)), Dependencies.imgui.ColorConvertFloat4ToU32(UI.b_show_float[0] and THEME.accent_success or THEME.bg_tertiary), D(8))
        if UI.b_show_float[0] then
            Dependencies.imgui.PushFont(UI.font_fa)
            local isz = Dependencies.imgui.CalcTextSize(Dependencies.fa('check'))
            dl:AddText(Dependencies.imgui.ImVec2(float_p.x + (Touch(48) - isz.x) / 2, float_p.y + (Touch(48) - isz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_on_accent), Dependencies.fa('check'))
            Dependencies.imgui.PopFont()
        end
        Dependencies.imgui.SameLine(nil, D(14))
        Dependencies.imgui.SetCursorPosY(Dependencies.imgui.GetCursorPosY() + D(10))
        Dependencies.imgui.BeginGroup()
        Dependencies.imgui.Text(Dependencies.u8"Плавающая кнопка")
        Dependencies.imgui.TextColored(THEME.text_secondary, Dependencies.u8"Кнопка быстрого доступа на экране")
        Dependencies.imgui.EndGroup()

        Dependencies.imgui.Dummy(Dependencies.imgui.ImVec2(0, D(16)))
        Dependencies.imgui.PopStyleVar(2)
        Dependencies.imgui.PopFont()
        dl:PopClipRect()
    end
    Dependencies.imgui.EndChild()
    Dependencies.imgui.PopStyleColor()
end

local function renderStatusBar(p, win_w, win_h, status_h, dl)
    local sy = p.y + win_h - status_h
    dl:AddRectFilled(Dependencies.imgui.ImVec2(p.x, sy), Dependencies.imgui.ImVec2(p.x + win_w, p.y + win_h), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.bg_secondary), D(14), 4 + 8)
    dl:AddLine(Dependencies.imgui.ImVec2(p.x, sy), Dependencies.imgui.ImVec2(p.x + win_w, sy), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.border), D(1.0))

    local status_str = "Готов к работе"
    local dot_col = THEME.accent_success
    if StateMarket.is_loading or StateArbitrage.is_loading or State.is_downloading_db or State.is_downloading_prices then
        status_str = "Загрузка данных..."
        dot_col = THEME.accent_primary
    elseif CloudSync.is_syncing then
        status_str = "Синхронизация..."
        dot_col = THEME.accent_warning
    end

    local elapsed = math.max(0, os.time() - (UI.session_start or os.time()))
    local mm = math.floor(elapsed / 60)
    local ss = elapsed % 60
    local left_txt = Dependencies.u8(string.format("%s  •  Сессия: %02d:%02d  •  /rmenu", status_str, mm, ss))

    dl:AddCircleFilled(Dependencies.imgui.ImVec2(p.x + D(24), sy + status_h / 2), D(4.5), Dependencies.imgui.ColorConvertFloat4ToU32(dot_col))
    Dependencies.imgui.PushFont(UI.font_main)
    local lsz = Dependencies.imgui.CalcTextSize(left_txt)
    dl:AddText(Dependencies.imgui.ImVec2(p.x + D(36), sy + (status_h - lsz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_secondary), left_txt)

    if win_w >= D(600) then
        local nick_txt = Dependencies.u8(getSafeLocalNickname())
        local nsz = Dependencies.imgui.CalcTextSize(nick_txt)
        dl:AddText(Dependencies.imgui.ImVec2(p.x + win_w - nsz.x - D(20), sy + (status_h - nsz.y) / 2), Dependencies.imgui.ColorConvertFloat4ToU32(THEME.text_hint), nick_txt)
    end
    Dependencies.imgui.PopFont()
end

function onMenuOpened()
    if isTokenPresent() then
        Settings.api_key = normalizeApiToken(Settings.api_key)
        if UI.buf_api_key and Dependencies.ffi.string(UI.buf_api_key) ~= Settings.api_key then
            Dependencies.ffi.fill(UI.buf_api_key, 128)
            Dependencies.ffi.copy(UI.buf_api_key, Settings.api_key, math.min(#Settings.api_key, 127))
        end
        if not ApiState.key_valid then
            ensureKeyVerified(true)
        end
    end
    if UI.active_tab == 4 and isTokenVerified() and #StateMarket.shops_list == 0 and not StateMarket.is_loading then
        api_FetchMarketList(true)
    end
end

function Interface()
    if not Dependencies.imgui.IsMouseDown(0) and not Dependencies.imgui.IsMouseReleased(0) then
        touch_state.is_dragging = false
    end
    local is_menu_open = UI.win_state[0] == true
    if is_menu_open and not UI.was_win_open then
        UI.was_win_open = true
        onMenuOpened()
    elseif not is_menu_open and UI.was_win_open then
        UI.was_win_open = false
    end
    updateResponsiveUi()
    pcall(renderLiveProfitHUD)
    pcall(renderUndoSnackbar)

    local io = Dependencies.imgui.GetIO()
    local sw, sh = getScreenResolution()

    renderUpdateModal(sw, sh)
    renderFloatingButton(sw, sh)

    if not (UI.win_state[0] or State.show_db_modal or State.inventory_scan.active or State.selling.active or State.buying.active or State.shop_copy.active) then
        return
    end

    if State.show_db_modal then
        renderDbRequiredModal()
    end

    if State.inventory_scan.active or State.selling.active or State.buying.active or State.shop_copy.active then
        renderOperationModal(sw, sh)
        if not UI.win_state[0] then return end
    end

    local win_w = sw * Settings.win_w_percent
    local win_h = sh * Settings.win_h_percent

    Dependencies.imgui.SetNextWindowPos(Dependencies.imgui.ImVec2(sw / 2, sh / 2), Dependencies.imgui.Cond.Always, Dependencies.imgui.ImVec2(0.5, 0.5))
    Dependencies.imgui.SetNextWindowSize(Dependencies.imgui.ImVec2(win_w, win_h), Dependencies.imgui.Cond.Always)
    Dependencies.imgui.PushStyleVarVec2(Dependencies.imgui.StyleVar.WindowPadding, Dependencies.imgui.ImVec2(0, 0))
    Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowRounding, D(14))
    Dependencies.imgui.PushStyleVarFloat(Dependencies.imgui.StyleVar.WindowBorderSize, D(1.5))
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.WindowBg, THEME.bg_main)
    Dependencies.imgui.PushStyleColor(Dependencies.imgui.Col.Border, THEME.border)

    local flags = Dependencies.imgui.WindowFlags.NoTitleBar + Dependencies.imgui.WindowFlags.NoResize
        + Dependencies.imgui.WindowFlags.NoMove + Dependencies.imgui.WindowFlags.NoCollapse
        + Dependencies.imgui.WindowFlags.NoScrollbar + Dependencies.imgui.WindowFlags.NoScrollWithMouse

    if Dependencies.imgui.Begin("RMarketMobile", UI.win_state, flags) then
        local p = Dependencies.imgui.GetWindowPos()
        local dl = Dependencies.imgui.GetWindowDrawList()

        if cfg_modal.active then
            renderCfgModal(p, win_w, win_h, dl)
        elseif UI.presets330.modal.active then
            UI.presets330.renderModal(p, win_w, win_h, dl)
        else
            local pad_x = D(18)
            local header_h = D(62)
            local nav_h = Touch(48)
            local status_h = D(38)
            local nav_y = p.y + header_h + D(12)
            local body_x = p.x + pad_x
            local body_w = win_w - pad_x * 2
            local content_y = nav_y + nav_h + D(6)
            local content_h = math.max(D(160), (p.y + win_h - status_h) - content_y)

            renderMainHeader(p, win_w, header_h, dl)
            renderTopNav(body_x, nav_y, body_w, nav_h, dl)

            if UI.active_tab == 1 or UI.active_tab == 2 then
                renderTradeTab(body_x, body_w, content_y, content_h, io, dl)
            elseif UI.active_tab == 3 then
                renderLogsTab(body_x, body_w, content_y, content_h, io, dl)
            elseif UI.active_tab == 4 then
                renderMarketTab(body_x, body_w, content_y, content_h, io, dl)
            elseif UI.active_tab == 5 then
                renderAutoPrTab(body_x, body_w, content_y, content_h, io, dl)
            elseif UI.active_tab == 6 then
                renderSettingsTab(body_x, body_w, content_y, content_h, io, dl)
            elseif UI.active_tab == 7 then
                if isTokenVerified() and isVerifiedVip() and not (isItemDbEmpty() and UI.caches_loaded) then
                    local sb_y = content_y + D(10)
                    local sb_h = Touch(44)
                    renderSearchInputBox("##search_arb_top", "Поиск в арбитраже...", StateArbitrage.search_buf, body_x, sb_y, body_w, sb_h, dl)
                    local arb_scroll_w = Touch(body_w < D(660) and 40 or 54)
                    local arb_list_w = body_w - arb_scroll_w - D(10)
                    local arb_search = to_lower(Dependencies.u8:decode(Dependencies.ffi.string(StateArbitrage.search_buf)))
                    renderArbitrageTab(body_x, arb_list_w, sb_y + sb_h, content_h - (sb_h + D(10)), arb_scroll_w, arb_search, io, dl)
                else
                    renderArbitrageTab(body_x, body_w, content_y, content_h, 0, "", io, dl)
                end
            end

            renderStatusBar(p, win_w, win_h, status_h, dl)
        end
    end
    Dependencies.imgui.End()
    Dependencies.imgui.PopStyleColor(2)
    Dependencies.imgui.PopStyleVar(3)
end

Dependencies.imgui.OnFrame(function() return true end, function() Interface() end)

function HttpManager.probeRegions(force)
    for _, region in ipairs({"nl", "ru"}) do
        local state = HttpManager._region_status[region]
        if not state.pending and (force or os.time() - (state.checked_at or 0) >= 60) then
            state.pending = true
            local index = region == "ru" and 2 or 1
            local path = index == 2 and "/readyz" or "/api/season/config"
            local function finish(ok, message)
                state.pending = false
                state.ok = ok
                state.message = message
                state.checked_at = os.time()
                if ok then
                    HttpManager._fail_streak[index] = 0
                    HttpManager._cooldown_until[index] = 0
                else
                    HttpManager._fail_streak[index] = (HttpManager._fail_streak[index] or 0) + 1
                    HttpManager._cooldown_until[index] = os.time() + 120
                end
                HttpManager.evaluateAutoRegion()
                print("[RMarketAPI] probe region=" .. region .. " ok=" .. tostring(ok) .. " " .. message)
            end
            HttpManager.request("GET", path, {timeout = 8, hard_timeout = 12, region_probe = true,
                headers = {["Cache-Control"] = "no-cache"}}, function(res)
                local code = tonumber(res.status_code) or 0
                if code ~= 200 then finish(false, "HTTP " .. code); return end
                local data = apiDecodeJson(res.text)
                local valid = type(data) == "table" and (
                    (index == 2 and data.ok == true and data.region == "ru" and data.upstream == 200)
                    or (index == 1 and data.protocol == 1))
                finish(valid == true, valid and "OK" or "INVALID_RESPONSE")
            end, function() finish(false, "CONNECTION_FAILED") end, true, index)
        end
    end
end

function HttpManager.regionBusy()
    for _, req in ipairs(HttpManager._queue) do
        if not req.external and not req.region_probe then return true end
    end
    for _, entry in pairs(HttpManager._threads) do
        local req = entry.req
        if req and not req.external and not req.region_probe then return true end
    end
    return false
end

function HttpManager.selectRegion(region)
    if region ~= "nl" and region ~= "ru" then return end
    local idx = region == "ru" and 2 or 1
    HttpManager._fail_streak[idx] = 0
    HttpManager._cooldown_until[idx] = 0
    if region == Settings.api_region then HttpManager._region_pending = nil; return end
    if State.selling.active or State.buying.active or State.inventory_scan.active or State.cef_preview_active or State.cef_trade_assist then
        sampAddChatMessage("[RMarket] Завершите текущую торговую операцию или сканирование.", -1)
        return
    end
    HttpManager._region_pending = region
end

function HttpManager.processRegionSwitch()
    local region = HttpManager._region_pending
    if not region or HttpManager.regionBusy() then return end
    if State.selling.active or State.buying.active or State.inventory_scan.active or State.cef_preview_active or State.cef_trade_assist then return end
    local previous = Settings.api_region
    local cfg = {}
    for k,v in pairs(Settings) do cfg[k] = v end
    cfg.api_region = region
    if not doesDirectoryExist(UI.ROOT_DIR) then pcall(function() Dependencies.lfs.mkdir(UI.ROOT_DIR) end) end
    local temp = UI.PATH_SETTINGS .. ".region.download"
    local ok, encoded = pcall(Dependencies.cjson.encode, cfg)
    local file = ok and io.open(temp, "wb")
    local saved = false
    if file then
        local written = file:write(encoded)
        local closed = file:close()
        if written and closed then saved = replaceDownloadedFile(temp, UI.PATH_SETTINGS) end
    end
    HttpManager._region_pending = nil
    if not saved then
        pcall(os.remove, temp)
        sampAddChatMessage("[RMarket] Не удалось сохранить выбранный API-сервер.", -1)
        return
    end
    local idx = region == "ru" and 2 or 1
    HttpManager._fail_streak[idx] = 0
    HttpManager._cooldown_until[idx] = 0
    Settings.api_region = region
    for _, name in ipairs({"tg_stats_wait", "key_verify_retry", "saved_token_verify_retry"}) do
        for _, task in ipairs(Tasks.list) do if task.name == name then task.dead = true end end
    end
    State.pending_test_tg = nil
    ApiState.checking = false
    ApiState.key_valid = false
    ApiState.key_checked = false
    ApiState.vip_checking_in_progress = false
    ApiState.is_vip = false
    ApiState.server_vip_verified = false
    ApiState.vip_validated_at = 0
    ApiState.authenticated_loads_started = false
    ApiState.token_state = isTokenPresent() and "checking" or "missing"
    StateMarket.last_fetch = 0
    StateMarket.last_error = nil
    StateMarket.next_auto_refresh_at = 0
    StateMarket.refresh_failures = 0
    StateArbitrage.last_fetch = 0
    Marketplace.last_sync = 0
    Marketplace.last_ping = 0
    print("[RMarketAPI] route=" .. previous .. " -> " .. region)
    sampAddChatMessage("[RMarket] API: " .. (region == "ru" and "Москва" or "Нидерланды"), -1)
    if isTokenPresent() then checkVipStatus(Settings.api_key, 0) end
end

function api_TestTelegramToken()
    if not isTokenPresent() then
        sampAddChatMessage("{D9534F}[RMarket] {FFFFFF}Введите ключ перед проверкой!", -1)
        return
    end
    sampAddChatMessage("{F0AD4E}[RMarket] {FFFFFF}Проверка и привязка ключа...", -1)
    checkApiKey(Settings.api_key, nil, {})
end

UI.hud005 = {ready = false, session = nil, seq = 0, lastGate = 0, frame = 0}

function UI.hud005Log(status)
    local h = UI.hud005
    if h.status ~= status then
        h.status = status
        if UI.debug333() then print('[RMarketHUD005] ' .. status) end
    end
end

function UI.hud005Stop()
    local h = UI.hud005
    if h.session then
        os.remove(getWorkingDirectory() .. '/logs/rmarket_hud005_gate.txt')
    end
    h.session = nil
    h.ready = false
    h.seq = 0
    h.lastGate = 0
end

function UI.hud005Tick()
    local h = UI.hud005
    h.frame = h.frame + 1
    if h.frame < 4 then return end
    h.frame = 0
    if State.is_terminating or not isSampAvailable() or not sampIsLocalPlayerSpawned() then
        UI.hud005Stop()
        UI.hud005Log('WAIT PLAYER')
        return
    end

    local now = os.time()
    local dir = getWorkingDirectory() .. '/logs/'
    if not h.session then
        h.session = tostring(now) .. '_' .. tostring({}):gsub('[^%w]', '')
        h.seq = 0
        h.lastGate = 0
        local gsOK, gs = pcall(sampGetGamestate)
        if UI.debug333() then print('[RMarketHUD005] LUA SESSION START gamestate=' .. (gsOK and tostring(gs) or 'unavailable')) end
    end

    if now ~= h.lastGate then
        if not doesDirectoryExist(dir) then pcall(function() Dependencies.lfs.mkdir(dir) end) end
        local tmp = dir .. 'rmarket_hud005_gate.lua.tmp'
        local f, err = io.open(tmp, 'wb')
        if not f then
            h.ready = false
            UI.hud005Log('GATE OPEN FAILED: ' .. tostring(err))
            return
        end
        local ok, err = f:write(string.format('%s %d\n', h.session, now))
        local closed, closeErr = f:close()
        if not ok or not closed then
            os.remove(tmp)
            h.ready = false
            UI.hud005Log('GATE WRITE FAILED: ' .. tostring(err or closeErr))
            return
        end
        local renamed, renameErr = os.rename(tmp, dir .. 'rmarket_hud005_gate.txt')
        if not renamed then
            os.remove(tmp)
            h.ready = false
            UI.hud005Log('GATE RENAME FAILED: ' .. tostring(renameErr))
            return
        end
        if h.lastGate == 0 then if UI.debug333() then print('[RMarketHUD005] GATE READY') end end
        h.lastGate = now
    end

    local session, stamp, sequence
    local f = io.open(dir .. 'rmarket_hud005_signal.txt', 'rb')
    if f then
        local data = f:read(161)
        f:close()
        if data and #data <= 160 then
            session, stamp, sequence = data:match('^([%w_]+) (%d+) (%d+)%s*$')
        end
    end
    stamp, sequence = tonumber(stamp), tonumber(sequence)
    local valid = session == h.session and stamp and sequence and sequence <= 2147483647
        and math.abs(now - stamp) <= 3 and math.abs(now - h.lastGate) <= 3
        and sequence >= h.seq
    if valid and not h.ready then
        UI.float_btn_dragged = false
        UI.hud005Log('LINK READY')
    elseif not valid then
        if h.ready then if UI.debug333() then print('[RMarketHUD005] LINK LOST') end end
        if not f then
            UI.hud005Log('WAIT JAVA SIGNAL')
        elseif session ~= h.session then
            UI.hud005Log('WAIT CURRENT SESSION')
        else
            UI.hud005Log('WAIT FRESH SIGNAL')
        end
    end
    h.ready = not not valid

    if h.ready and sequence > h.seq then
        h.seq = sequence
        if State.selling.active or State.buying.active or State.inventory_scan.active
            or State.cef_scan_active or sampIsDialogActive() then
            if UI.debug333() then print('[RMarketHUD005] OPEN IGNORED: BUSY') end
        else
            State.cef_trade_assist = nil
            UI.win_state[0] = true
            if UI.debug333() then print('[RMarketHUD005] MENU OPEN seq=' .. tostring(sequence)) end
        end
    end
end

function UI.hud005SafeTick()
    local ok, err = pcall(UI.hud005Tick)
    if not ok then
        UI.hud005.ready = false
        UI.hud005Log('LUA TICK ERROR: ' .. tostring(err))
    end
end

function main()
    while not isSampAvailable() do wait(100) end
    collectgarbage("setpause", 250)
    collectgarbage("setstepmul", 200)
    startStartupCacheLoad()
    loadSessionToken()
    loadLiveShopState()

    sampRegisterChatCommand('rapi', function()
        UI.active_tab = 6
        UI.active_sub_tab = 1
        UI.win_state[0] = true
        HttpManager.probeRegions(true)
    end)
    sampRegisterChatCommand('rmenu', function()
        State.cef_trade_assist = nil
        UI.win_state[0] = not UI.win_state[0]
    end)

    checkForUpdates()
    HttpManager.probeRegions(true)

    if isTokenPresent() then
        ensureKeyVerified(true)
    end

    while not sampIsLocalPlayerSpawned() do
        wait(50)
        UI.hud005SafeTick()
        Tasks.process()
        HttpManager.processRegionSwitch()
    end

    local ip, port = sampGetCurrentServerAddress()
    local my_srv_id = normalizeServerId(ip .. ":" .. port)
    for i, srv in ipairs(UI.RODINA_SERVERS_DATA) do
        if srv.id == my_srv_id then
            StateMarket.server_filter_idx = i
            break
        end
    end

    if isTokenPresent() then
        local spawned_nick = getSafeLocalNickname()
        if not ApiState.key_valid or (spawned_nick ~= "Unknown Player" and ApiState.vip_verified_nick ~= spawned_nick) then
            ensureKeyVerified(true)
        end
    end

    lua_thread.create(function()
        while true do
            local s = State.selling
            if s.active and (s.stage == 'running' or s.stage == 'waiting_confirm' or s.stage == 'waiting_input') then
                wait(0)
            else
                wait(100)
            end
            if State.selling.active then
                local ok = pcall(sale314Tick)
                if not ok then sale314Log('TICK_ERROR'); sale314Stop('Ошибка автоматики продажи') end
            end
            if State.buying.active then
                local ok = pcall(buy325.tick)
                if not ok then buy325.stop('Ошибка автоматики скупки') end
            end
        end
    end)

    sampAddChatMessage("{5CB85C}[RMarket Mobile] {FFFFFF}Скрипт успешно запущен. Введите {5CB85C}/rmenu", -1)

    if not isTokenPresent() then
        sampAddChatMessage("{F0AD4E}[RMarket Mobile] {FFFFFF}Привяжите ключ из @rdnMarket_bot (вкладка Настройки) для доступа к Маркету.", -1)
    end

    local last_action_check = 0
    while true do
        wait(0)
        UI.hud005SafeTick()
        if State.cef_trade_assist and os.time() > State.cef_trade_assist.expires then State.cef_trade_assist = nil end

        if StateMarket.is_loading and StateMarket.request_started_at > 0 and os.time() - StateMarket.request_started_at >= 90 then
            StateMarket.request_id = StateMarket.request_id + 1
            StateMarket.request_started_at = 0
            StateMarket.is_loading = false
            StateMarket.last_error = true
            StateMarket.refresh_failures = StateMarket.refresh_failures + 1
            StateMarket.next_auto_refresh_at = os.time() + math.min(60 * (2 ^ math.min(StateMarket.refresh_failures - 1, 4)), 600)
        end

        if not HttpManager._region_pending and UI.active_tab == 4 and isTokenVerified() and StateMarket.last_fetch == 0 and not StateMarket.last_error and not StateMarket.is_loading and os.time() >= (StateMarket.next_auto_refresh_at or 0) then
            api_FetchMarketList(true)
        end

        local current_gamestate = sampGetGamestate()
        if State.last_gamestate == 3 and current_gamestate ~= 3 then
            if not State.is_currently_disconnected then
                State.is_currently_disconnected = true
                sendDisconnectNotification("Потеря соединения (Кик / Рестарт сервера / Таймаут)")
            end
        elseif current_gamestate == 3 then
            State.is_currently_disconnected = false
        end
        State.last_gamestate = current_gamestate

        if Settings.auto_pr and Settings.auto_pr.active
            and sampIsLocalPlayerSpawned() and not sampIsDialogActive()
            and not State.selling.active and not State.buying.active
            and not State.inventory_scan.active and not State.cef_preview_active
            and not State.shop_copy.active then
            local now = os.time()
            local items = Settings.auto_pr.items or {}
            local total_items = #items
            if total_items > 0 and now >= State.auto_pr.global_cooldown and not State.auto_pr.pending_vr_response then
                local vr_ready = (State.auto_pr.last_vr_time == 0) or ((now - State.auto_pr.last_vr_time) >= State.auto_pr.vr_cooldown)
                local best_item, best_idx, best_text
                if vr_ready then
                    local start_vr = math.max(1, math.min(total_items, tonumber(State.auto_pr.vr_cursor) or 1))
                    for offset = 0, total_items - 1 do
                        local idx = ((start_vr - 1 + offset) % total_items) + 1
                        local item = items[idx]
                        if item and item.active and (item.channel or 1) == 1 then
                            local decoded = trimText(Dependencies.u8:decode(item.text or ""))
                            if decoded ~= "" and now >= (tonumber(item.next_send) or 0) then
                                best_item = item
                                best_idx = idx
                                best_text = decoded
                                break
                            end
                        end
                    end
                end
                if not best_item then
                    local start_other = math.max(1, math.min(total_items, tonumber(State.auto_pr.other_cursor) or 1))
                    for offset = 0, total_items - 1 do
                        local idx = ((start_other - 1 + offset) % total_items) + 1
                        local item = items[idx]
                        if item and item.active and (item.channel or 1) ~= 1 then
                            local decoded = trimText(Dependencies.u8:decode(item.text or ""))
                            if decoded ~= "" and now >= (tonumber(item.next_send) or 0) then
                                best_item = item
                                best_idx = idx
                                best_text = decoded
                                break
                            end
                        end
                    end
                end
                if best_item then
                    local final_text = processPRVariables(best_text)
                    local ch = best_item.channel or 1
                    local delay_sec = math.max(5, tonumber(best_item.delay) or 60)
                    if ch == 1 then
                        State.auto_pr.last_vr_idx = best_idx
                        State.auto_pr.last_vr_item = best_item
                        State.auto_pr.last_vr_prev_next_send = tonumber(best_item.next_send) or 0
                        State.auto_pr.last_vr_prev_cursor = State.auto_pr.vr_cursor
                        State.auto_pr.last_vr_attempt_time = now
                        State.auto_pr.vr_cursor = (best_idx % total_items) + 1
                        State.auto_pr.pending_vr_response = true
                        State.auto_pr.vr_stage = 1
                        State.auto_pr.last_vr_time = now
                        Settings.auto_pr.last_vr_time = now
                        saveJsonFile(UI.PATH_SETTINGS, Settings)
                        Tasks.add("auto_pr_vr_timeout", function()
                            State.auto_pr.pending_vr_response = false
                            State.auto_pr.vr_stage = 0
                        end, 5000)
                        sampSendChat("/vr " .. final_text)
                    else
                        State.auto_pr.other_cursor = (best_idx % total_items) + 1
                        if ch == 2 then sampSendChat("/b " .. final_text)
                        elseif ch == 3 then sampSendChat("/s " .. final_text)
                        elseif ch == 4 then sampSendChat(final_text)
                        elseif ch == 5 then sampSendChat("/fam " .. final_text)
                        elseif ch == 6 then sampSendChat("/al " .. final_text)
                        end
                    end
                    best_item.next_send = now + delay_sec
                    State.auto_pr.global_cooldown = now + 2
                end
            end
        end

        if not HttpManager._region_pending and CloudSync.needs_push and not CloudSync.is_syncing then
            if os.clock() - CloudSync.last_push > 3.0 then
                api_SyncConfigsToMiniApp()
                CloudSync.needs_push = false
                CloudSync.last_push = os.clock()
            end
        end

        if not HttpManager._region_pending and os.clock() - last_action_check > 8.0 then
            checkRemoteActions()
            last_action_check = os.clock()
        end

        Tasks.process()
        shopCopyTick()
        if isSampAvailable() and sampIsLocalPlayerSpawned() then
            HttpManager.probeRegions(false)
        end
        HttpManager.processRegionSwitch()
        if not HttpManager._region_pending then
            processNotifyQueue()
            processMarketplaceSync()
            processMarketplacePing()
        end
    end
end

function updateMobileMarketplaceFromTransaction(transaction)
    if not Marketplace.enabled or (transaction.type ~= "sale" and transaction.type ~= "purchase") then return end
    local target = transaction.type == "sale" and Marketplace.sell or Marketplace.buy
    local target_name = to_lower(cleanItemName(stripItemMetadata(transaction.item or "")))
    local target_mid = (tonumber(transaction.model_id) and tonumber(transaction.model_id) > 0) and tonumber(transaction.model_id) or findRealIndexByName(transaction.item)
    local remaining = math.max(1, tonumber(transaction.amount) or 1)
    local slots = {}
    for slot in pairs(target) do slots[#slots + 1] = tonumber(slot) or slot end
    table.sort(slots, function(a, b) return a < b end)

    local best_slot = nil
    for _, slot in ipairs(slots) do
        local item = target[slot] or target[tostring(slot)]
        if type(item) == "table" then
            local same_model = target_mid and target_mid > 0 and tonumber(item.model_id) == target_mid
            local same_name = to_lower(cleanItemName(stripItemMetadata(item.name or ""))) == target_name
            if same_model or same_name then
                local unit_p = tonumber(transaction.price) or 0
                if unit_p > 0 and tonumber(item.price) == unit_p then
                    best_slot = slot
                    break
                elseif not best_slot then
                    best_slot = slot
                end
            end
        end
    end

    local updated = false
    if best_slot then
        local item = target[best_slot] or target[tostring(best_slot)]
        if type(item) == "table" then
            if item.quality and not transaction.quality then transaction.quality = item.quality end
            if item.enchant and not transaction.enchant then transaction.enchant = item.enchant end
            local available = tonumber(item.amount) or 1
            local deducted = math.min(available, remaining)
            item.amount = available - deducted
            if item.amount <= 0 then target[best_slot] = nil end
            updated = true
        end
    end

    if updated then
        saveLiveShopState()
        local my_nick_clean = to_lower(getSafeLocalNickname():gsub(" ", "_"))
        for _, shop in ipairs(StateMarket.shops_list) do
            if to_lower((shop.nickname or ""):gsub(" ", "_")) == my_nick_clean then
                local target_list = (transaction.type == "sale") and shop.sell_list or shop.buy_list
                if target_list then
                    for s_idx = #target_list, 1, -1 do
                        local s_item = target_list[s_idx]
                        local s_clean = to_lower(cleanItemName(stripItemMetadata(s_item.name or "")))
                        local s_mid_match = target_mid and target_mid > 0 and tonumber(s_item.model_id) == target_mid
                        if s_clean == target_name or s_mid_match then
                            s_item.amount = (tonumber(s_item.amount) or 1) - remaining
                            if s_item.amount <= 0 then table.remove(target_list, s_idx) end
                            break
                        end
                    end
                    if transaction.type == "sale" then
                        shop.sell_count = #shop.sell_list
                    else
                        shop.buy_count = #shop.buy_list
                    end
                end
                break
            end
        end
        StateMarket.search_cache_key = nil
        queueMarketplaceSync(true)
        processMarketplaceSync(true)
    end
end