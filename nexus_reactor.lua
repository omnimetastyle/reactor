
-- NEXUS REACTOR CTRL
-- Mekanism Fission Reactor Logic Adapter
-- Target: 55 mB/t maximum

local CONFIG = {
    targetBurnRate = 55,
    pollSeconds = 2,
    recoveryStableSeconds = 60,

    minCoolant = 30,
    maxHeatedCoolant = 90,
    maxWaste = 90,
    scramTemperature = 1250,
    maxDamagePercent = 0.1,

    restartTemperature = 1160,
    restartMinCoolant = 50,
    restartMaxHeatedCoolant = 50,
    restartMaxWaste = 50,
    restartMinFuel = 10,
}

local STATE_FILE = "/nexus_reactor_state"

local REQUIRED = {
    "getStatus",
    "getTemperature",
    "getDamagePercent",
    "getCoolantFilledPercentage",
    "getHeatedCoolantFilledPercentage",
    "getWasteFilledPercentage",
    "getFuelFilledPercentage",
    "getBurnRate",
    "getActualBurnRate",
    "getMaxBurnRate",
    "setBurnRate",
    "activate",
    "scram",
    "isForceDisabled",
}

local function log(message)
    print("[NEXUS] " .. tostring(message))
end

local function readState()
    if not fs.exists(STATE_FILE) then
        return nil
    end

    local file = fs.open(STATE_FILE, "r")
    if not file then return nil end

    local raw = file.readAll()
    file.close()

    local ok, state = pcall(textutils.unserialize, raw)

    if ok and type(state) == "table" and type(state.mode) == "string" then
        return state
    end

    return nil
end

local function writeState(mode, reason)
    local file = fs.open(STATE_FILE, "w")
    if not file then error("Impossible d'ecrire l'etat") end

    file.write(textutils.serialize({
        mode = mode,
        reason = reason or "",
        updatedAt = os.epoch("utc")
    }))

    file.close()
end

local function findReactor()
    while true do
        local reactor = peripheral.find("fissionReactorLogicAdapter")

        if reactor then
            local valid = true

            for _, method in ipairs(REQUIRED) do
                if type(reactor[method]) ~= "function" then
                    valid = false
                    break
                end
            end

            if valid then return reactor end
        end

        log("Attente de l'API Mekanism...")
        sleep(2)
    end
end

local function numberCall(reactor, method)
    local ok, value = pcall(reactor[method])

    if not ok then error(method .. " : " .. tostring(value)) end

    if type(value) ~= "number" or value ~= value
        or value == math.huge or value == -math.huge then
        error("Valeur invalide : " .. method)
    end

    return value
end

local function booleanCall(reactor, method)
    local ok, value = pcall(reactor[method])

    if not ok then error(method .. " : " .. tostring(value)) end

    if type(value) ~= "boolean" then
        error("Valeur invalide : " .. method)
    end

    return value
end

local function tankPercent(value)
    if value < 0 or value > 100 then
        error("Pourcentage de reservoir invalide")
    end

    if value <= 1 then return value * 100 end
    return value
end

local function readData(reactor)
    return {
        active = booleanCall(reactor, "getStatus"),
        temperature = numberCall(reactor, "getTemperature"),
        damage = numberCall(reactor, "getDamagePercent"),
        coolant = tankPercent(numberCall(reactor, "getCoolantFilledPercentage")),
        heated = tankPercent(numberCall(reactor, "getHeatedCoolantFilledPercentage")),
        waste = tankPercent(numberCall(reactor, "getWasteFilledPercentage")),
        fuel = tankPercent(numberCall(reactor, "getFuelFilledPercentage")),
        burn = numberCall(reactor, "getBurnRate"),
        actualBurn = numberCall(reactor, "getActualBurnRate"),
        maxBurn = numberCall(reactor, "getMaxBurnRate"),
        forceDisabled = booleanCall(reactor, "isForceDisabled")
    }
end

local function safetyFault(data)
    if data.temperature >= CONFIG.scramTemperature then
        return "Temperature critique"
    elseif data.damage >= CONFIG.maxDamagePercent then
        return "Degats trop eleves"
    elseif data.coolant <= CONFIG.minCoolant then
        return "Refroidissant insuffisant"
    elseif data.heated >= CONFIG.maxHeatedCoolant then
        return "Refroidissant chauffe presque plein"
    elseif data.waste >= CONFIG.maxWaste then
        return "Dechets presque pleins"
    end

    return nil
end

local function safeToRestart(data)
    if data.forceDisabled then
        return false, "Desactivation forcee Mekanism"
    elseif data.temperature > CONFIG.restartTemperature then
        return false, "Temperature trop elevee"
    elseif data.damage > CONFIG.maxDamagePercent then
        return false, "Degats trop eleves"
    elseif data.coolant < CONFIG.restartMinCoolant then
        return false, "Refroidissant insuffisant"
    elseif data.heated > CONFIG.restartMaxHeatedCoolant then
        return false, "Reservoir chauffe trop plein"
    elseif data.waste > CONFIG.restartMaxWaste then
        return false, "Dechets trop pleins"
    elseif data.fuel < CONFIG.restartMinFuel then
        return false, "Combustible insuffisant"
    end

    return true, "Controles valides"
end

local function showData(data, state)
    term.clear()
    term.setCursorPos(1, 1)

    print("================================")
    print("       NEXUS REACTOR CTRL")
    print("================================")

    print("MODE : " .. state.mode)
    print("REACTEUR : " .. (data.active and "ACTIF" or "ARRETE"))
    print("--------------------------------")
    print(string.format("Temperature : %.1f K", data.temperature))
    print(string.format("Refroidissant : %.1f%%", data.coolant))
    print(string.format("Refroidissant chauffe : %.1f%%", data.heated))
    print(string.format("Dechets : %.1f%%", data.waste))
    print(string.format("Combustible : %.1f%%", data.fuel))
    print(string.format("Degats : %.3f%%", data.damage))
    print("--------------------------------")
    print(string.format("Burn rate : %.2f / %.2f mB/t", data.actualBurn, data.burn))
    print("Consigne maximale : 55 mB/t")
    print("--------------------------------")
    print("SCRAM auto : reprise conditionnelle")
    print("Commandes : arm / lock / status")
    print("--------------------------------")
    print("Motif : " .. (state.reason or "Aucun"))
end

local args = {...}
local command = args[1]

if command == "lock" then
    writeState("manual_lock", "Verrouillage manuel")

    local reactor = peripheral.find("fissionReactorLogicAdapter")
    if reactor and type(reactor.scram) == "function" then
        pcall(reactor.scram)
    end

    log("Verrouillage manuel active.")
    return
elseif command == "arm" then
    writeState("auto_recovery", "Rearmement manuel autorise")
    log("Reprise autorisee apres controles et stabilite.")
    return
elseif command == "status" then
    local state = readState()
    log("Mode : " .. (state and state.mode or "inconnu"))
    log("Raison : " .. (state and state.reason or "Aucune"))
    return
end

local reactor = findReactor()
log("API Mekanism detectee.")

local state = readState()

if not state then
    local ok, data = pcall(readData, reactor)

    if ok and data.active then
        writeState("running", "Initialisation")
    else
        writeState("manual_lock", "Etat initial inconnu ou reacteur arrete")
    end
end

local stableSince = nil
local startingSince = nil
local apiFailure = false

while true do
    state = readState() or {
        mode = "manual_lock",
        reason = "Etat illisible"
    }

    local ok, data = pcall(readData, reactor)

    if not ok then
        stableSince = nil
        log("ERREUR API : " .. tostring(data))

        if state.mode == "running" then
            writeState("auto_recovery", "API indisponible")
            pcall(reactor.scram)
        end

        apiFailure = true
        sleep(CONFIG.pollSeconds)

    else
        if apiFailure then
            log("API retablie. Verification complete.")
            apiFailure = false
        end

        showData(data, state)

        if state.mode == "manual_lock" then
            stableSince = nil

            if data.active then
                pcall(reactor.scram)
            end

        elseif state.mode == "running" then
            local fault = safetyFault(data)

            if fault then
                writeState("auto_recovery", fault)
                stableSince = nil
                pcall(reactor.scram)
            elseif not data.active then
                writeState("manual_lock", "Arret externe detecte")
                stableSince = nil
            else
                stableSince = nil

                local target = math.min(CONFIG.targetBurnRate, data.maxBurn)

                if data.burn > target + 0.001 then
                    pcall(reactor.setBurnRate, target)
                elseif math.abs(data.burn - target) > 0.001 then
                    pcall(reactor.setBurnRate, target)
                end
            end

        elseif state.mode == "auto_recovery" then
            if data.active then
                local fault = safetyFault(data)

                if fault then
                    pcall(reactor.scram)
                else
                    writeState("running", "Activation confirmee")
                    stableSince = nil
                end
            else
                local safe, reason = safeToRestart(data)

                if not safe then
                    stableSince = nil
                    state.reason = reason
                else
                    if not stableSince then
                        stableSince = os.clock()
                    end

                    if os.clock() - stableSince >= CONFIG.recoveryStableSeconds then
                        local target = math.min(CONFIG.targetBurnRate, data.maxBurn)
                        local setOk = pcall(reactor.setBurnRate, target)

                        if setOk then
                            writeState("starting", "Activation demandee")
                            startingSince = os.clock()
                            pcall(reactor.activate)
                        else
                            writeState("manual_lock", "Erreur de reglage")
                        end

                        stableSince = nil
                    end
                end
            end

        elseif state.mode == "starting" then
            if data.active then
                writeState("running", "Redemarrage confirme")
                startingSince = nil
            elseif startingSince and os.clock() - startingSince > 30 then
                writeState("auto_recovery", "Activation non confirmee apres 30 secondes")
                startingSince = nil
            end

        else
            writeState("manual_lock", "Mode inconnu")
            stableSince = nil
        end

        sleep(CONFIG.pollSeconds)
    end
end
