-- ============================================================
-- MULTIinventory :: item names of RSG v3 scripts -> the same item on MULTIcore
-- RSG v3 spells some items differently from MULTIcore (bottle_colachry, MULTIcore bottle_cola_cherry).
-- A v3 script that gives, takes, counts or uses such a name gets MULTIcore's item, so players do not
-- end up with two different items for one thing. Only names that are not an item themselves are
-- changed (an item of that name in items_custom.lua is skipped: see the README, "Your own items").
-- Your own list in config/aliases.lua (Config.ItemAliases) wins over this one; to turn one of these
-- off, put it there with false:  ['bottle_beer'] = false,
-- This file comes with MULTIinventory and is replaced on updates: put your own names in
-- config/aliases.lua.
-- ============================================================

-- RSG v3 item name = MULTIcore item name
Config.ItemAliasesRsg3 = {
    -- drinks
    bottle_beer                 = 'beer',
    bottle_colachry             = 'bottle_cola_cherry',
    bottle_sasparil             = 'bottle_sarsaparilla',
    bottle_sodaorg              = 'bottle_soda_orange',
    glass_lemonrasp             = 'lemonade_raspberry',
    glass_mintjulip             = 'mint_julip',
    herbal_tea_mint             = 'tea_mint',
    herbal_tea_sage             = 'tea_sage',
    moonshine_plumb             = 'moonshine_plum',
    moonshine_wildcider         = 'moonshine_wild_cider',
    -- food and sweets
    candy_chocolates            = 'chocolate',
    candy_lemondrops            = 'lemondrops',
    candy_licorice_blk          = 'licorice_black',
    candy_licorice_red          = 'licorice_red',
    candy_peanuts               = 'peanuts_roasted',
    canned_salmon               = 'can_salmon',
    fish_n_chips                = 'fishnchips',
    teabag                      = 'tea_bag',
    -- tobacco
    chewingtobacco              = 'chewing_tobacco',
    pipetobacco                 = 'pipe_tobacco',
    rolling_papers              = 'rollingpaper',
    -- gold panning, lumber
    resource_gold_claim_license = 'goldclaimlicense',
    resource_paydirt            = 'paydirt',
    tool_goldrocker             = 'goldrocker',
    resource_wood               = 'wood',
    -- legendary pelts
    legendary_alligator_skin    = 'resource_skin_alligator_legendary',
    legendary_bison_pelt        = 'resource_skin_buffalo_legendary',
    legendary_boar_pelt         = 'resource_skin_boar_legendary',
}
