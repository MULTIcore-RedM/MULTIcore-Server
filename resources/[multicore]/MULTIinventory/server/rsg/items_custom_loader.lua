-- ============================================================
-- MULTIinventory :: server/rsg/items_custom_loader.lua
--
-- The server owner's own items (items_custom.lua in this resource's folder) and the RSG v3
-- item names (config/aliases_rsg3.lua), added without touching MULTIcore's own items.
--
--   1. Config.ItemAliasesRsg3 goes into Config.ItemAliases (names the owner set there win;
--      false turns one off). Registry.resolve (server/core/registry.lua) uses that list for
--      every add / remove / count / has / use, so a v3 name lands on MULTIcore's item.
--   2. items_custom.lua is read in the rsg item-file sandbox (RsgItems.parse,
--      server/rsg/items_reader.lua):
--        - a name MULTIcore does not have          -> added, missing fields filled in;
--        - a name MULTIcore has                    -> MULTIcore's item kept, only label /
--                                                     description taken; one warning line each;
--        - a v3 name that is an alias of a MULTIcore item -> skipped (warning line);
--        - a name this loader added on an earlier start -> updated (restart MULTIinventory).
--      Everything goes to MULTIcore in one go: AddItems + UpdateItem are flushed by MULTIcore on
--      the next tick as ONE client update and ONE RSGCore:Server:UpdateObject (rsg_api.lua then
--      re-reads the items once). RsgInv.syncOne also puts them in the registry right away, so they
--      exist before boot.lua attaches the online players.
--   3. Pictures: `image` loses its extension; a picture missing from MULTIimages/images/<base>.png
--      is listed in one summary line (the inventory shows Config.Images.fallback for it).
-- Runs again when MULTIcore restarts (its item list starts over then).
-- ============================================================

local RES = GetCurrentResourceName()
local FILE = 'items_custom.lua'
local MARK = 'items_custom'   -- addedBy on the items this loader added (tells them apart on a restart)
local IMAGES = 'MULTIimages'

local DEFAULTS = {
    type = 'item', weight = 100, unique = false, useable = false, shouldClose = true,
    description = '', category = 'general',
}

local function log(fmt, ...) print(('[%s] items_custom: ' .. fmt):format(RES, ...)) end
local function warn(fmt, ...) print(('^3[%s] items_custom: ' .. fmt .. '^7'):format(RES, ...)) end

-- ------------------------------------------------------------
-- 1. RSG v3 item names -> MULTIcore items
-- ------------------------------------------------------------
local function mergeAliases()
    Config.ItemAliases = Config.ItemAliases or {}
    local own, n = Config.ItemAliases, 0
    for from, to in pairs(Config.ItemAliasesRsg3 or {}) do
        if own[from] == nil then own[from] = to; n = n + 1 end
    end
    return n
end
mergeAliases()

---the MULTIcore item a name stands for (alias list), or nil
local function aliasOf(name, items)
    local a = (Config.ItemAliases or {})[name]
    if type(a) == 'string' and a ~= name and items[a] then return a end
    return nil
end

-- ------------------------------------------------------------
-- 2. items_custom.lua
-- ------------------------------------------------------------
---names written more than once in the file (Lua keeps only the last one, silently)
local function writtenTwice(text, items)
    text = text:gsub('%-%-%[(=*)%[.-%]%1%]', ''):gsub('%-%-[^\n]*', '')
    local seen, twice = {}, {}   -- [name] = times written / names written twice or more
    local function count(k)
        if k and items[k] then
            seen[k] = (seen[k] or 0) + 1
            if seen[k] == 2 then twice[#twice + 1] = k end
        end
    end
    for line in text:gmatch('[^\n]+') do
        count(line:match('^%s*%[?%s*[\'"]?([%w_]+)[\'"]?%s*%]?%s*=%s*{'))
        count(line:match('Items%s*%[%s*[\'"]([%w_]+)[\'"]%s*%]%s*=%s*{'))
    end
    table.sort(twice)
    return twice
end

local function bool(v, default)
    if v == nil then return default end
    if type(v) == 'boolean' then return v end
    return Util.tbool(v)
end

local PICTURE_EXT = { png = true, webp = true, jpg = true, jpeg = true, gif = true }

---picture name without its extension; nil for no picture or a URL / path (left as written)
local function imageBase(img)
    if type(img) ~= 'string' or img == '' or img:find('[/:]') then return nil end
    local base, ext = img:match('^(.+)%.(%w+)$')
    if base and PICTURE_EXT[ext:lower()] then return base end
    return img
end

---owner row -> rsg item definition with every field filled in, picture name to check (nil = a URL)
local function complete(name, raw)
    local d = {}
    for k, v in pairs(raw) do d[k] = v end
    d.name = name
    d.label = (type(raw.label) == 'string' and raw.label ~= '') and raw.label or name
    d.type = (type(raw.type) == 'string' and raw.type ~= '') and raw.type or DEFAULTS.type
    local w = tonumber(raw.weight)
    d.weight = (w and w >= 0) and w or DEFAULTS.weight
    d.unique = bool(raw.unique, DEFAULTS.unique)
    d.useable = bool(raw.useable == nil and raw.usable or raw.useable, DEFAULTS.useable)
    d.usable = nil
    d.shouldClose = bool(raw.shouldClose, DEFAULTS.shouldClose)
    d.description = type(raw.description) == 'string' and raw.description or DEFAULTS.description
    d.category = (type(raw.category) == 'string' and raw.category ~= '') and raw.category or DEFAULTS.category
    local base = imageBase(raw.image)
    if type(raw.image) == 'string' and raw.image ~= '' and not base then
        d.image = raw.image                      -- a URL / path: used as written, not checked
    else
        base = base or name
        d.image = base .. '.png'
    end
    d.addedBy = MARK
    return d, base
end

local function hasPicture(base)
    return LoadResourceFile(IMAGES, 'images/' .. base .. '.png') ~= nil
end
local function hasWebp(base)
    return LoadResourceFile(IMAGES, 'images/' .. base .. '.webp') ~= nil
end

local function listOf(names, max)
    max = max or 15
    local out = {}
    for i = 1, math.min(#names, max) do out[i] = names[i] end
    local s = table.concat(out, ', ')
    if #names > max then s = s .. (', ... (+%d)'):format(#names - max) end
    return s
end

local running = false

local function loadCustom()
    if running then return end
    if not (RsgInv and RsgInv.isRsg and RsgInv.isRsg()) then return end
    local text = LoadResourceFile(RES, FILE)
    if not text or text:match('^%s*$') then return end
    running = true

    local defs, err = RsgItems.parse(text, FILE)
    if not defs then
        running = false
        if err == 'no items table found' then return end   -- the file holds no items (yet)
        print(('^1[%s] items_custom: %s could not be read: %s - no own items loaded^7'):format(RES, FILE, tostring(err)))
        return
    end

    local okCore, core = pcall(function() return exports['rsg-core']:GetCoreObject() end)
    local items = okCore and type(core) == 'table' and core.Shared and core.Shared.Items
    if type(items) ~= 'table' then
        running = false
        print(('^1[%s] items_custom: MULTIcore item list not available - no own items loaded^7'):format(RES))
        return
    end

    -- the owner's rows by item name (key = name; a list row uses its name field)
    local rows, order = {}, {}
    for key, raw in pairs(defs) do
        local name = type(key) == 'string' and key or (type(raw) == 'table' and raw.name)
        if type(raw) ~= 'table' or type(name) ~= 'string' or name == '' then
            warn('entry %s is not an item ({ name = ..., label = ... }), skipped', tostring(key))
        else
            local low = name:lower()
            if low ~= name then warn("'%s' written as lower case '%s' (item names are lower case)", name, low) end
            if rows[low] then
                warn("'%s' is in %s twice (different capitals), the last one read is used", low, FILE)
            else
                order[#order + 1] = low
            end
            rows[low] = raw
        end
    end
    table.sort(order)

    local twice = writtenTwice(text, defs)
    if #twice > 0 then
        warn('%d name(s) are written more than once in %s, only the LAST copy counts (check its fields): %s',
            #twice, FILE, listOf(twice))
    end

    local add, update, picNone, picWebp = {}, {}, {}, {}
    local nAdd, nOwn, nDup, nAlias = 0, 0, 0, 0
    local imagesThere = GetResourceState(IMAGES) ~= 'missing'

    for _, name in ipairs(order) do
        local raw = rows[name]
        local cur = items[name]
        local target = not cur and aliasOf(name, items)
        if cur and cur.addedBy ~= MARK then
            -- MULTIcore's own item: keep it, take label / description only
            nDup = nDup + 1
            warn("'%s' is already a MULTIcore item, kept MULTIcore's (label/description only)", name)
            local label = type(raw.label) == 'string' and raw.label ~= '' and raw.label or nil
            local desc = type(raw.description) == 'string' and raw.description or nil
            if (label and label ~= cur.label) or (desc and desc ~= cur.description) then
                local d = {}
                for k, v in pairs(cur) do d[k] = v end
                d.label = label or cur.label
                d.description = desc or cur.description
                update[name] = d
            end
        elseif target then
            nAlias = nAlias + 1
            warn("'%s' is MULTIcore's '%s' under another name (config/aliases_rsg3.lua), skipped: scripts using '%s' get '%s'",
                name, target, name, target)
        else
            local d, base = complete(name, raw)
            if cur then update[name] = d; nOwn = nOwn + 1 else add[name] = d; nAdd = nAdd + 1 end
            if base and imagesThere and not hasPicture(base) then
                if hasWebp(base) then picWebp[#picWebp + 1] = base else picNone[#picNone + 1] = base end
            end
        end
    end

    -- one go: MULTIcore sends the clients ONE update for all of these on the next tick
    local added = 0
    if next(add) then
        local ok, res = pcall(function() return exports['rsg-core']:AddItems(add) end)
        if ok and res then
            added = nAdd
        else
            -- someone added one of these names in between: go item by item
            for name, d in pairs(add) do
                local okOne, done, why = pcall(function() return exports['rsg-core']:AddItem(name, d) end)
                if okOne and done then
                    added = added + 1
                elseif okOne and why == 'item_exists' then
                    -- AddItems may have stored it without telling the clients: UpdateItem does
                    pcall(function() exports['rsg-core']:UpdateItem(name, d) end)
                    added = added + 1
                else
                    warn("'%s' could not be added (%s)", name, tostring(why or done))
                end
            end
        end
    end
    for name, d in pairs(update) do
        local okUp, done, why = pcall(function() return exports['rsg-core']:UpdateItem(name, d) end)
        if not (okUp and done) then warn("'%s' could not be updated (%s)", name, tostring(why or done)) end
    end

    -- into the registry now (before players are attached); the UpdateObject resync follows
    if RsgInv.syncOne then
        for name, d in pairs(add) do RsgInv.syncOne(name, d) end
        for name, d in pairs(update) do RsgInv.syncOne(name, d) end
    end

    if nDup > 0 or nAlias > 0 or nAdd > 0 or nOwn > 0 then
        log('%d new item(s) added, %d of your earlier ones updated, %d already MULTIcore items (label/description only), %d RSG v3 name(s) of MULTIcore items skipped',
            added, nOwn, nDup, nAlias)
    end
    if nDup > 0 then
        warn('do not paste another framework\'s whole item list: put only the items MULTIcore does not have in %s', FILE)
    end
    if not imagesThere then
        warn('%s is not installed: pictures not checked', IMAGES)
    end
    if #picNone > 0 then
        table.sort(picNone)
        warn('%d picture(s) missing in %s/images/ (the inventory shows its placeholder until you add <name>.png): %s',
            #picNone, IMAGES, listOf(picNone))
    end
    if #picWebp > 0 then
        table.sort(picWebp)
        warn('%d picture(s) are .webp only in %s/images/, the inventory shows .png: convert them to .png: %s',
            #picWebp, IMAGES, listOf(picWebp))
    end
    running = false
end

CreateThread(function()
    if not (RsgInv and RsgInv.isRsg and RsgInv.isRsg()) then return end
    MBridge.WaitForFramework()
    local ok, e = pcall(loadCustom)
    if not ok then running = false; print(('^1[%s] items_custom: %s^7'):format(RES, tostring(e))) end
end)

-- MULTIcore restarted: its item list is back to its own file, add ours again
AddEventHandler('onResourceStart', function(res)
    if res ~= 'MULTIcore' and res ~= 'rsg-core' then return end
    SetTimeout(1000, function()
        local ok, e = pcall(loadCustom)
        if not ok then running = false; print(('^1[%s] items_custom: %s^7'):format(RES, tostring(e))) end
    end)
end)
