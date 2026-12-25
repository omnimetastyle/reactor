
-- NEXUS REACTOR STARTUP
print("[NEXUS] Demarrage...")
print("[NEXUS] Attente de l'API Mekanism.")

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

local reactor = nil

while not reactor do
    local candidate = peripheral.find(peripheralName)

    if candidate then
        local valid = true

        for _, method in ipairs(requiredMethods) do
            if type(candidate[method]) ~= "function" then
                print("[NEXUS] Methode absente : " .. method)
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
print("[NEXUS] Lancement du controleur...")

local success, result = pcall(shell.run, "/nexus_reactor.lua")

if not success then
    print("[NEXUS] ERREUR : " .. tostring(result))
elseif result == false then
    print("[NEXUS] Le lancement du controleur a echoue.")
end

print("[NEXUS] Le controleur s'est termine.")
