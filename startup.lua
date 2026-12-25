
-- NEXUS REACTOR STARTUP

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

term.clear()
term.setCursorPos(1, 1)

print("================================")
print("       NEXUS REACTOR")
print("       SYSTEM STARTUP")
print("================================")
print("")
print("[1/3] Recherche du reacteur...")

local reactor = nil

while not reactor do
    local candidate = peripheral.find(peripheralName)

    if candidate then
        local valid = true

        for _, method in ipairs(requiredMethods) do
            if type(candidate[method]) ~= "function" then
                print("[ERREUR] API incomplete : " .. method)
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

print("[OK] API Mekanism detectee.")
print("[2/3] Verification du controleur...")

if not fs.exists("/nexus_reactor.lua") then
    print("[ERREUR] nexus_reactor.lua introuvable.")
    return
end

print("[OK] Fichier controleur trouve.")
print("[3/3] Lancement...")
sleep(1)

local ok, err = pcall(function()
    shell.run("/nexus_reactor.lua")
end)

if not ok then
    print("")
    print("[ERREUR FATALE]")
    print(tostring(err))
end

print("")
print("[NEXUS] Le controleur est termine.")
print("[NEXUS] Redemarrage de l'ordinateur pour relancer.")
