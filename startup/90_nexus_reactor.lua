-- NEXUS REACTOR STARTUP
-- Ce fichier est dans /startup/ pour ne pas ecraser un startup.lua existant.
-- Il attend que le peripheral Mekanism soit present ET que son API soit prete.

local required = {
    "getStatus",
    "getTemperature",
    "getBurnRate",
    "getMaxBurnRate",
    "setBurnRate",
    "scram"
}

print("[NEXUS] Demarrage du controleur reacteur...")

local reactor
while not reactor do
    local candidate = peripheral.find("fissionReactorLogicAdapter")
    if candidate then
        local ready = true
        for _, method in ipairs(required) do
            if type(candidate[method]) ~= "function" then
                ready = false
                break
            end
        end
        if ready then reactor = candidate end
    end

    if not reactor then
        print("[NEXUS] API Mekanism indisponible ou reacteur non forme. Nouvel essai dans 2 s...")
        sleep(2)
    end
end

print("[NEXUS] API Mekanism prete. Lancement du controleur.")
if multishell then
    local tab = multishell.launch({}, "/nexus_reactor.lua")
    multishell.setTitle(tab, "NEXUS REACTOR")
    print("[NEXUS] Controleur lance dans l'onglet " .. tostring(tab) .. ".")
else
    print("[NEXUS] Multishell indisponible : lancement au premier plan.")
    local ok = shell.run("/nexus_reactor.lua")
    if not ok then
        print("[NEXUS] Le controleur s'est termine avec une erreur.")
    end
end
