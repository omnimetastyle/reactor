
-- NEXUS REACTOR STARTUP
-- Attend la disponibilite complete de l'API Mekanism.

local peripheralName = "fissionReactorLogicAdapter"

local requiredMethods = {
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
    "isForceDisabled"
}

print("[NEXUS] Demarrage...")
print("[NEXUS] Attente de l'API Mekanism.")

local reactor = nil

while not reactor do
    local candidate = peripheral.find(peripheralName)

    if candidate then
        local valid = true

        for _, method in ipairs(requiredMethods) do
            if type(candidate[method]) ~= "function" then
                valid = false
                break
            end
        end

        if valid then
            reactor = candidate
        end
    end

    if not reactor then
        sleep(2)
    end
end

print("[NEXUS] API Mekanism detectee.")
print("[NEXUS] Lancement du controleur.")

if multishell then
    multishell.launch({}, "/nexus_reactor.lua")
else
    shell.run("/nexus_reactor.lua")
end
