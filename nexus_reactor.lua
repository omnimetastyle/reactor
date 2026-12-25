-- NEXUS REACTOR CTRL
-- CC:Tweaked + Mekanism Fission Reactor Logic Adapter
-- Automatic recovery is permitted ONLY after a SCRAM issued by this controller.
-- Manual/external stops while running are locked until `nexus_reactor arm`.
-- Target burn rate is capped at 55 mB/t.

local CONFIG = {
    targetBurnRate = 55,
    pollSeconds = 2,
    recoveryStableSeconds = 60,

    -- Running safety limits
    minCoolant = 30,             -- percent
    maxHeatedCoolant = 90,      -- percent
    maxWaste = 90,              -- percent
    scramTemperature = 1100,    -- Kelvin
    maxDamagePercent = 0.1,     -- Mekanism returns damage on a 0..100 scale

    -- Stricter restart conditions
    restartTemperature = 850,   -- Kelvin
    restartMinCoolant = 50,     -- percent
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

local function readState()
    if not fs.exists(STATE_FILE) then
        return nil
    end

    local file = fs.open(STATE_FILE, "r")
    if not file then
        return nil
    end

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
    if not file then
        error("Impossible d'ecrire " .. STATE_FILE)
    end

    file.write(textutils.serialize({
        mode = mode,
        reason = reason or "",
        updatedAt = os.epoch("utc"),
    }))
    file.close()
end

local function findReactor()
    while true do
        local reactor = peripheral.find("fissionReactorLogicAdapter")
        if reactor then
            local ready = true
            for _, method in ipairs(REQUIRED) do
                if type(reactor[method]) ~= "function" then
                    ready = false
                    break
                end
            end
            if ready then
                return reactor
            end
        end
        print("[NEXUS] Attente de l'API Mekanism...")
        sleep(2)
    end
end

local function numberCall(reactor, method)
    local ok, value = pcall(reactor[method])
    if not ok then
        error(method .. " : " .. tostring(value), 0)
    end
    if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
        error("Valeur numerique invalide : " .. method, 0)
    end
    return value
end

local function booleanCall(reactor, method)
    local ok, value = pcall(reactor[method])
    if not ok then
        error(method .. " : " .. tostring(value), 0)
    end
    if type(value) ~= "boolean" then
        error("Valeur booleenne invalide : " .. method, 0)
    end
    return value
end

-- Mekanism tank percentages are fractions (0..1). Damage is already 0..100.
local function tankPercent(value)
    if value < 0 or value > 100 then
        error("Pourcentage de reservoir hors limites")
    end
    if value <= 1 then
        return value * 100
    end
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
        forceDisabled = booleanCall(reactor, "isForceDisabled"),
    }
end

local function safetyFault(data)
    if data.temperature >= CONFIG.scramTemperature then
        return string.format("Temperature critique : %.1f K", data.temperature)
    elseif data.damage >= CONFIG.maxDamagePercent then
        return string.format("Degats trop eleves : %.3f%%", data.damage)
    elseif data.coolant <= CONFIG.minCoolant then
        return string.format("Refroidissant insuffisant : %.1f%%", data.coolant)
    elseif data.heated >= CONFIG.maxHeatedCoolant then
        return string.format("Sortie de refroidissant presque pleine : %.1f%%", data.heated)
    elseif data.waste >= CONFIG.maxWaste then
        return string.format("Dechets presque pleins : %.1f%%", data.waste)
    end
    return nil
end

local function safeToRestart(data)
    if data.forceDisabled then
        return false, "Mekanism maintient le reacteur force-desactive"
    elseif data.temperature > CONFIG.restartTemperature then
        return false, "Temperature encore trop elevee"
    elseif data.damage > CONFIG.maxDamagePercent then
        return false, "Degats encore trop eleves"
    elseif data.coolant < CONFIG.restartMinCoolant then
        return false, "Niveau de refroidissant insuffisant"
    elseif data.heated > CONFIG.restartMaxHeatedCoolant then
        return false, "Reservoir de refroidissant chauffe trop plein"
    elseif data.waste > CONFIG.restartMaxWaste then
        return false, "Reservoir de dechets trop plein"
    elseif data.fuel < CONFIG.restartMinFuel then
        return false, "Reserve de combustible insuffisante"
    end
    return true, "Tous les controles sont bons"
end

local function showData(data)
    print(string.format(
        "Etat:%s | T:%.1f K | Coolant:%.1f%% | Chauffe:%.1f%%",
        data.active and "ON" or "OFF",
        data.temperature,
        data.coolant,
        data.heated
    ))
    print(string.format(
        "Dechets:%.1f%% | Fuel:%.1f%% | Degats:%.3f%% | Burn:%.2f/%.2f",
        data.waste,
        data.fuel,
        data.damage,
        data.actualBurn,
        data.burn
    ))
end

local args = {...}
local command = args[1]

if command == "lock" then
    writeState("manual_lock", "Verrouillage manuel demande")
    local reactor = peripheral.find("fissionReactorLogicAdapter")
    if reactor and type(reactor.scram) == "function" and type(reactor.getStatus) == "function" then
        local ok, active = pcall(reactor.getStatus)
        if ok and active then
            pcall(reactor.scram)
        end
    end
    print("[NEXUS] Verrouillage manuel active. Aucun redemarrage automatique.")
    return
elseif command == "arm" then
    writeState("auto_recovery", "Rearmement manuel autorise")
    print("[NEXUS] Surveillance de reprise armee. Le reacteur ne demarrera qu'apres 60 s de controles valides.")
    return
elseif command == "status" then
    local state = readState()
    print("[NEXUS] Mode : " .. (state and state.mode or "non initialise"))
    if state and state.reason ~= "" then
        print("[NEXUS] Raison : " .. state.reason)
    end
    return
end

print("======================================")
print("          NEXUS REACTOR CTRL")
print("======================================")
print("Consigne maximale : " .. CONFIG.targetBurnRate .. " mB/t")
print("Stabilite requise avant reprise : " .. CONFIG.recoveryStableSeconds .. " s")
print("Commandes : nexus_reactor lock | arm | status")

local reactor = findReactor()
print("[NEXUS] API Mekanism detectee.")

local state = readState()
if not state then
    local ok, initial = pcall(readData, reactor)
    if ok and initial.active then
        writeState("running", "Initialisation pendant que le reacteur etait actif")
    else
        writeState("manual_lock", "Etat initial inconnu ou reacteur deja arrete")
    end
end

local stableSince = nil
local lastMode = nil

while true do
    -- Reload persistent state each cycle so `nexus_reactor lock/arm` works
    -- while this controller is running in another multishell tab.
    state = readState() or { mode = "manual_lock", reason = "Etat illisible" }

    local ok, data = pcall(readData, reactor)

    if not ok then
        stableSince = nil
        print("[NEXUS] ERREUR API : " .. tostring(data))
        if state.mode == "running" then
            writeState("auto_recovery", "Lecture API impossible : " .. tostring(data))
            pcall(reactor.scram)
            print("[NEXUS] SCRAM de securite demande. Attente du retour de l'API.")
        end
        sleep(CONFIG.pollSeconds)
    else
        if state.mode ~= lastMode then
            print("[NEXUS] Mode : " .. state.mode)
            lastMode = state.mode
        end

        showData(data)

        if state.mode == "manual_lock" then
            stableSince = nil
            if data.active then
                print("[NEXUS] Verrouillage manuel : SCRAM.")
                pcall(reactor.scram)
            else
                print("[NEXUS] Arret verrouille. Utiliser `nexus_reactor arm` pour autoriser une reprise.")
            end

        elseif state.mode == "running" then
            local fault = safetyFault(data)
            if fault then
                stableSince = nil
                writeState("auto_recovery", fault)
                print("[NEXUS] SCRAM AUTOMATIQUE : " .. fault)
                local scramOk, scramErr = pcall(reactor.scram)
                if not scramOk then
                    print("[NEXUS] Echec commande SCRAM : " .. tostring(scramErr))
                end
            elseif not data.active then
                -- The controller did not request this stop: treat it as manual/external.
                writeState("manual_lock", "Arret externe detecte pendant le mode actif")
                stableSince = nil
                print("[NEXUS] Arret externe/manuellement demande detecte. Reprise verrouillee.")
            else
                stableSince = nil
                local target = math.min(CONFIG.targetBurnRate, data.maxBurn)
                if math.abs(data.burn - target) > 0.001 then
                    local setOk, setErr = pcall(reactor.setBurnRate, target)
                    if not setOk then
                        writeState("auto_recovery", "Impossible de regler le burn rate : " .. tostring(setErr))
                        pcall(reactor.scram)
                        print("[NEXUS] SCRAM : impossible de regler la consigne.")
                    else
                        print(string.format("[NEXUS] Consigne appliquee : %.2f mB/t", target))
                    end
                end
            end

        elseif state.mode == "auto_recovery" then
            local fault = safetyFault(data)

            if data.active then
                if fault then
                    print("[NEXUS] Anomalie pendant la reprise : " .. fault)
                    pcall(reactor.scram)
                    stableSince = nil
                else
                    writeState("running", "Reacteur actif apres reprise")
                    stableSince = nil
                    print("[NEXUS] Reacteur actif. Retour en surveillance normale.")
                end
            else
                local safe, reason = safeToRestart(data)
                if not safe then
                    stableSince = nil
                    print("[NEXUS] Reprise interdite : " .. reason)
                else
                    if not stableSince then
                        stableSince = os.clock()
                        print("[NEXUS] Tous les controles sont bons. Debut de la periode de stabilite.")
                    end

                    local elapsed = os.clock() - stableSince
                    if elapsed >= CONFIG.recoveryStableSeconds then
                        local target = math.min(CONFIG.targetBurnRate, data.maxBurn)
                        local setOk, setErr = pcall(reactor.setBurnRate, target)

                        if not setOk then
                            writeState("manual_lock", "Echec reglage burn rate : " .. tostring(setErr))
                            print("[NEXUS] Reprise verrouillee : " .. tostring(setErr))
                        else
                            writeState("starting", "Controles valides pendant 60 secondes")
                            print(string.format("[NEXUS] Activation demandee a %.2f mB/t.", target))
                            local activateOk, activateErr = pcall(reactor.activate)
                            if not activateOk then
                                writeState("auto_recovery", "Activation refusee : " .. tostring(activateErr))
                                print("[NEXUS] Activation refusee : " .. tostring(activateErr))
                            else
                                print("[NEXUS] Commande d'activation envoyee. Verification en cours...")
                            end
                        end
                        stableSince = nil
                    else
                        print(string.format(
                            "[NEXUS] Stabilite : %.0f/%d s",
                            elapsed,
                            CONFIG.recoveryStableSeconds
                        ))
                    end
                end
            end

        elseif state.mode == "starting" then
            if data.active then
                writeState("running", "Activation confirmee")
                print("[NEXUS] Redemarrage confirme.")
            else
                writeState("auto_recovery", "Activation non confirmee, nouvelle evaluation requise")
                stableSince = nil
                print("[NEXUS] Activation non confirmee. Retour en mode reprise securisee.")
            end
        else
            writeState("manual_lock", "Mode d'etat inconnu")
            stableSince = nil
            print("[NEXUS] Mode inconnu : verrouillage de securite.")
        end

        sleep(CONFIG.pollSeconds)
    end
end
