-- ============================================================
-- MULTIinventory :: YOUR OWN ITEMS
-- This file is yours: keep it when you update MULTIinventory (copy it back over the new version).
-- Never paste another framework's whole item list into MULTIcore/shared/items.lua: put only the
-- items you need here.
--
-- Same format as an RSG items.lua (RSGShared.Items), both styles work:
--     my_item = { name = 'my_item', label = 'My Item', ... },
--     ['my_item'] = { name = 'my_item', label = 'My Item', ... },
-- Fields: name, label, weight (grams), type ('item' / 'weapon'), image, unique, useable,
--         shouldClose, description, category (and decay, delete, ammotype, info like RSG).
-- What you leave out gets: label = the name, weight = 100, type = 'item', unique = false,
-- useable = false, shouldClose = true, description = '', category = 'general',
-- image = '<name>.png'.
--
-- What happens on start (the server console says it):
--   - a name MULTIcore does not have yet is added as a new item;
--   - a name MULTIcore already has keeps MULTIcore's item: only your label and description are
--     used (to translate it). The console prints one line for each of these;
--   - an RSG v3 name MULTIcore has under another name (config/aliases_rsg3.lua, e.g.
--     bottle_colachry = bottle_cola_cherry) is skipped: scripts using it get MULTIcore's item;
--   - pictures: put <image>.png in MULTIimages/images/ (png, not webp). Without one the
--     inventory shows its placeholder picture until you add it.
-- After editing: restart MULTIinventory (or the server).
-- ============================================================

return {

    -- Examples (remove the -- in front of a line to use it):
    -- my_lantern_oil = { name = 'my_lantern_oil', label = 'Lantern Oil', weight = 250, type = 'item', image = 'my_lantern_oil.png', unique = false, useable = true, shouldClose = true, description = 'Keeps a lantern burning.', category = 'tools' },
    -- ['my_letter'] = { name = 'my_letter', label = 'Sealed Letter', weight = 10, unique = true, description = 'Do not open.' },
    -- bread = { label = 'Brot', description = 'Frisch gebacken.' },   -- MULTIcore item: only label and description are used

}
