-- NEXUS REACTOR CTRL
-- Programme autonome, independant de NEXUS CORE.
-- Mekanism Fission Reactor Logic Adapter + CC:Tweaked.
-- Consigne maximale : 55 mB/t. Aucun demarrage automatique.

local CONFIG = {
    targetBurnRate = 55,       -- mB/t : sweet spot defini par l'utilisateur
    pollSeconds = 2,

    -- Seuils de securite initiaux a valider avec le circuit reel.
    minCoolant = 0.30,         -- SCRAM si le reservoir de refroidissant passe sous 30 %
    maxHeatedCoolant = 0.90,   -- SCRAM si le reservoir de sortie depasse 90 %
    maxWaste = 0.90,           -- SCRAM si le reservoir de dechets depasse 90 %
    warningTemperature = 950,  -- Kelvin
    scramTemperature = 1100,   -- Kelvin, seuil conservateur configurable
    maxDamagePercent = 0.1,    -- pourcentage de degats (0.1 = 0,1 %)
}

local REQUIRED = {
    "getStatus", "getTemperature", "getDamagePercent",
    "getCoolantFilledPercentage", "getHeatedCoolantFilledPercentage",
    "getWasteFilledPercentage", "getBurnRate", "getActualBurnRate",
    "getMaxBurnRate", "setBurnRate", "scram"
}

local function findReadyReactor()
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
            if ready then return reactor end
        end
        print("[NEXUS] En attente de l'API Mekanism du reacteur...")
        sleep(2)
    end
end

local function call(reactor, method)
    local ok, value = pcall(reactor[method])
    if not ok then error(method .. " : " .. tostring(value), 0) end
    if type(value) ~= "number" and type(value) ~= "boolean" then
        error("Valeur invalide renvoyee par " .. method, 0)
    end
    return value
end

local function percent(value)
    -- Les API Mekanism renvoient normalement une fraction entre 0 et 1.
    -- Si une version renvoie 0..100, on normalise aussi ce format.
    if value > 1 then return value end
    return value * 100
end

local function scram(reactor, reason)
    print("\n!!! SCRAM NEXUS !!!")
    print(reason)
    local ok, err = pcall(reactor.scram)
    if not ok then print("Echec de la commande SCRAM : " .. tostring(err)) end
    print("Aucun redemarrage automatique ne sera effectue.")
end

print("====================================")
print("         NEXUS REACTOR CTRL")
print("====================================")
print("Consigne plafonnee a " .. CONFIG.targetBurnRate .. " mB/t")
print("Demarrage automatique : DESACTIVE")

local reactor = findReadyReactor()
print("API Mekanism detectee : OK")

while true do
    local ok, data = pcall(function()
        return {
            active = call(reactor, "getStatus"),
            temperature = call(reactor, "getTemperature"),
            damage = percent(call(reactor, "getDamagePercent")),
            coolant = percent(call(reactor, "getCoolantFilledPercentage")),
            heated = percent(call(reactor, "getHeatedCoolantFilledPercentage")),
            waste = percent(call(reactor, "getWasteFilledPercentage")),
            actualBurn = call(reactor, "getActualBurnRate"),
            setBurn = call(reactor, "getBurnRate"),
            maxBurn = call(reactor, "getMaxBurnRate"),
        }
    end)

    if not ok then
        scram(reactor, "Lecture API impossible : " .. tostring(data))
        return
    end

    print("\n--- ETAT DU REACTEUR ---")
    print("Etat : " .. (data.active and "ACTIF" or "ARRETE"))
    print(string.format("Temperature : %.1f K", data.temperature))
    print(string.format("Refroidissant : %.1f%%", data.coolant))
    print(string.format("Refroidissant chauffe : %.1f%%", data.heated))
    print(string.format("Dechets : %.1f%%", data.waste))
    print(string.format("Degats : %.4f%%", data.damage))
    print(string.format("Burn rate reel : %.2f mB/t", data.actualBurn))
    print(string.format("Consigne actuelle : %.2f mB/t", data.setBurn))
    print(string.format("Maximum structurel : %.2f mB/t", data.maxBurn))

    local fault
    if data.temperature >= CONFIG.scramTemperature then
        fault = string.format("Temperature critique : %.1f K", data.temperature)
    elseif data.damage >= CONFIG.maxDamagePercent then
        fault = string.format("Degats detectes : %.4f%%", data.damage)
    elseif data.coolant <= CONFIG.minCoolant * 100 then
        fault = string.format("Refroidissant trop bas : %.1f%%", data.coolant)
    elseif data.heated >= CONFIG.maxHeatedCoolant * 100 then
        fault = string.format("Sortie de refroidissant chauffe presque pleine : %.1f%%", data.heated)
    elseif data.waste >= CONFIG.maxWaste * 100 then
        fault = string.format("Reservoir de dechets presque plein : %.1f%%", data.waste)
    end

    if fault then
        if data.active then scram(reactor, fault) else print("ALERTE : " .. fault) end
        return
    end

    if data.temperature >= CONFIG.warningTemperature then
        print("ATTENTION : temperature elevee.")
    end

    -- Plafond strict a 55 mB/t, ou moins si le maximum du reacteur est inferieur.
    local target = math.min(CONFIG.targetBurnRate, data.maxBurn)
    if math.abs(data.setBurn - target) > 0.001 then
        local setOk, setErr = pcall(reactor.setBurnRate, target)
        if not setOk then
            if data.active then scram(reactor, "Impossible de regler le burn rate : " .. tostring(setErr)) end
            print("ERREUR de reglage : " .. tostring(setErr))
            return
        end
        print(string.format("Consigne appliquee : %.2f mB/t", target))
    end

    if not data.active then
        print("Reacteur arrete : consigne preparee, demarrage manuel requis.")
    end

    sleep(CONFIG.pollSeconds)
end
