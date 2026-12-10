MiniGame = {}
MiniGame.session = 0

MiniGame.start = function(minigame, config, callback)
    config = config or {}
    MiniGame.session = MiniGame.session + 1
    MiniGame.callback = callback
    MiniGame.config = config
    MiniGame.game = minigame

    SendNUIMessage({
        action = 'start',
        game = minigame,
        config = config,
        session = MiniGame.session
    })

    if config.focus ~= nil or config.cursor ~= nil then
        local cursor = false
        local focus = true

        if config.cursor then
            cursor = true
        end

        if config.focus == false then
            focus = false
        end
        SetNuiFocus(focus, cursor)
    end
end

MiniGame.trigger = function(minigame, config)
    SendNUIMessage({
        action = 'trigger',
        game = minigame,
        config = config or {},
        session = MiniGame.session
    })
end

MiniGame.stop = function()
    MiniGame.session = MiniGame.session + 1
    MiniGame.callback = nil
    MiniGame.config = nil
    MiniGame.game = nil
    SetNuiFocus(false, false)

    SendNUIMessage({
        action = 'stop',
        session = MiniGame.session
    })
end


RegisterNUICallback('result', function(data, cb)
    cb('ok')

    if data.__session ~= MiniGame.session then
        return
    end

    data.__session = nil

    local isTerminalResult = MiniGame.game ~= 'diceroller' or data.type == 'rollComplete'
    if isTerminalResult and MiniGame.config ~= nil and (MiniGame.config.focus ~= nil or MiniGame.config.cursor ~= nil) then
        SetNuiFocus(false, false)
    end

    if MiniGame.callback then
        local callback = MiniGame.callback

        if MiniGame.game ~= 'diceroller' then
            MiniGame.callback = nil
            MiniGame.config = nil
            MiniGame.game = nil
        end

        callback(data)
    end
end)