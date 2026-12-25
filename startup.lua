print("NEXUS REACTOR - Initialisation")
print("Attente de l'API Mekanism...")

local reactor = nil

while not reactor do
    reactor = peripheral.find("fissionReactorLogicAdapter")
    if not reactor then
        sleep(2)
    end
end

print("API Mekanism detectee.")

shell.run("/nexus_reactor.lua")